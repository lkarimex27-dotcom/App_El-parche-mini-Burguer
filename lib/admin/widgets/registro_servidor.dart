import 'package:flutter/material.dart';

import '../../services/admin_acciones.dart';
import '../../services/api.dart';
import '../../state/app_scope.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_text_styles.dart';
import '../data/admin_repository.dart';
import '../data/sincronizar_panel.dart';
import '../models/permisos.dart';

/// Lo que el usuario puede hacer con un registro real, según su rol y lo que
/// permite el módulo (lo mismo que en el panel web).
class PermisosRegistro {
  final bool editar;
  final bool anular;
  final bool reactivar;
  final bool eliminar;
  const PermisosRegistro({this.editar = false, this.anular = false, this.reactivar = false, this.eliminar = false});

  static PermisosRegistro de(BuildContext context, ModuloAdmin modulo, AdminRegistro r) {
    final a = accionesPorModulo[modulo];
    final m = moduloBackend[modulo];
    if (a == null || m == null || r.idBackend == null) return const PermisosRegistro();
    final usuario = AppScope.usuarioSinEscuchar(context);
    final edita = usuario.puede(m, 'EDITAR');
    return PermisosRegistro(
      editar: edita && a.editable,
      anular: edita && sePuedeAnular(r, a),
      reactivar: edita && sePuedeReactivar(r, a),
      // Los proveedores se desactivan (su DELETE no borra): no hay «eliminar» aparte
      eliminar: a.eliminar && usuario.puede(m, 'ELIMINAR'),
    );
  }
}

/// La fila de botones de cada registro: ojo (siempre), editar, anular o
/// reactivar y eliminar, solo los que aplican.
class AccionesRegistroBar extends StatelessWidget {
  final ModuloAdmin modulo;
  final AdminRegistro registro;
  const AccionesRegistroBar({super.key, required this.modulo, required this.registro});

  @override
  Widget build(BuildContext context) {
    final p = PermisosRegistro.de(context, modulo, registro);
    Widget boton(IconData icono, String texto, Color color, VoidCallback onTap) => Tooltip(
          message: texto,
          child: Material(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(icono, size: 17, color: color),
                  const SizedBox(width: 5),
                  Text(texto, style: AppTextStyles.body(size: 11.5, weight: FontWeight.w600, color: color)),
                ]),
              ),
            ),
          ),
        );
    return Wrap(spacing: 8, runSpacing: 8, children: [
      boton(Icons.visibility_outlined, 'Ver', AppColors.carbon, () => verDetalleServidor(context, modulo, registro)),
      if (p.editar)
        boton(Icons.edit_outlined, 'Editar', AppColors.mostaza, () => editarRegistroServidor(context, modulo, registro)),
      if (p.anular)
        boton(Icons.block_rounded, 'Anular', AppColors.tomate, () => anularRegistroServidor(context, modulo, registro)),
      if (p.reactivar)
        boton(Icons.restart_alt_rounded, 'Reactivar', AppColors.verde,
            () => reactivarRegistroServidor(context, modulo, registro)),
      if (p.eliminar)
        boton(Icons.delete_outline_rounded, 'Eliminar', AppColors.tomate,
            () => eliminarRegistroServidor(context, modulo, registro)),
    ]);
  }
}

void _aviso(ScaffoldMessengerState m, String texto, {bool error = false}) => m
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(
    behavior: SnackBarBehavior.floating,
    backgroundColor: error ? AppColors.tomate : AppColors.verde,
    content: Text(texto, style: AppTextStyles.body(size: 12.5, color: Colors.white)),
  ));

/// Hace la acción en el backend y vuelve a traer los datos. El backend aplica
/// las reglas (un producto con ventas no se borra, el superadministrador no
/// se desactiva…) y su mensaje se muestra tal cual.
Future<bool> _ejecutar(BuildContext context, Future<void> Function() accion, String hecho) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await accion();
    if (context.mounted) await sincronizarPanel(context);
    _aviso(messenger, hecho);
    return true;
  } on ApiError catch (e) {
    _aviso(messenger, e.mensaje, error: true);
    return false;
  }
}

/// El ojo: todo lo que tiene el registro, con nombres claros.
Future<void> verDetalleServidor(BuildContext context, ModuloAdmin modulo, AdminRegistro r) {
  final filas = detalleDe(modulo, r);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheet) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      maxChildSize: 0.95,
      builder: (_, scroll) => Container(
        decoration: BoxDecoration(
          color: AppColors.superficie(context),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        ),
        child: ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(20, 10, 20, 28), children: [
          Center(
            child: Container(
              width: 44,
              height: 4,
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(color: AppColors.borde, borderRadius: BorderRadius.circular(100)),
            ),
          ),
          Row(children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppColors.mostaza.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(modulo.icono, color: AppColors.mostaza),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(r.titulo, style: AppTextStyles.heading(size: 17, color: AppColors.texto(context))),
                Text(modulo.label, style: AppTextStyles.body(size: 12, color: AppColors.textoSuave(context))),
              ]),
            ),
            _EstadoChip(texto: r.estado),
          ]),
          const SizedBox(height: 18),
          for (final (etiqueta, valor) in filas)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.fondo(context),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.linea(context)),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(etiqueta.toUpperCase(),
                    style: AppTextStyles.body(size: 10, weight: FontWeight.w600, color: AppColors.textoSuave(context))),
                const SizedBox(height: 3),
                SelectableText(valor, style: AppTextStyles.body(size: 13.5, color: AppColors.texto(context))),
              ]),
            ),
          if (filas.isEmpty)
            Text(r.detalle, style: AppTextStyles.body(size: 13, color: AppColors.texto(context))),
          const SizedBox(height: 10),
          Builder(builder: (c) {
            final p = PermisosRegistro.de(c, modulo, r);
            if (!p.editar && !p.anular && !p.reactivar && !p.eliminar) return const SizedBox.shrink();
            return AccionesSinVer(modulo: modulo, registro: r, alTerminar: () => Navigator.of(sheet).pop());
          }),
        ]),
      ),
    ),
  );
}

/// Las acciones dentro del detalle (sin el ojo, que ya está abierto).
class AccionesSinVer extends StatelessWidget {
  final ModuloAdmin modulo;
  final AdminRegistro registro;
  final VoidCallback alTerminar;
  const AccionesSinVer({super.key, required this.modulo, required this.registro, required this.alTerminar});

  @override
  Widget build(BuildContext context) {
    final p = PermisosRegistro.de(context, modulo, registro);
    Widget boton(String texto, IconData icono, Color color, Future<void> Function(BuildContext, ModuloAdmin, AdminRegistro) f) =>
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () {
              alTerminar();
              f(context, modulo, registro);
            },
            icon: Icon(icono, size: 18, color: color),
            label: Text(texto, style: AppTextStyles.heading(size: 12, color: color)),
            style: OutlinedButton.styleFrom(
              side: BorderSide(color: color),
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
        );
    return Row(children: [
      if (p.editar) boton('Editar', Icons.edit_outlined, AppColors.mostaza, editarRegistroServidor),
      if (p.editar && (p.anular || p.reactivar || p.eliminar)) const SizedBox(width: 8),
      if (p.anular) boton('Anular', Icons.block_rounded, AppColors.tomate, anularRegistroServidor),
      if (p.reactivar) boton('Reactivar', Icons.restart_alt_rounded, AppColors.verde, reactivarRegistroServidor),
      if ((p.anular || p.reactivar) && p.eliminar) const SizedBox(width: 8),
      if (p.eliminar) boton('Eliminar', Icons.delete_outline_rounded, AppColors.tomate, eliminarRegistroServidor),
    ]);
  }
}

/// Formulario con los campos que se pueden editar en ese módulo.
Future<void> editarRegistroServidor(BuildContext context, ModuloAdmin modulo, AdminRegistro r) async {
  final a = accionesPorModulo[modulo]!;
  final controles = {for (final c in a.campos) c.clave: TextEditingController(text: valorActual(r, c))};
  final guardar = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheet) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sheet).bottom),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.superficie(context),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Editar ${modulo.label.toLowerCase()}', style: AppTextStyles.heading(size: 17, color: AppColors.texto(context))),
            Text(r.titulo, style: AppTextStyles.body(size: 12.5, color: AppColors.textoSuave(context))),
            const SizedBox(height: 16),
            for (final c in a.campos) ...[
              TextField(
                controller: controles[c.clave],
                keyboardType: switch (c.tipo) {
                  TipoCampo.entero => TextInputType.number,
                  TipoCampo.decimal => const TextInputType.numberWithOptions(decimal: true),
                  TipoCampo.telefono => TextInputType.phone,
                  TipoCampo.correo => TextInputType.emailAddress,
                  _ => TextInputType.text,
                },
                minLines: 1,
                maxLines: c.tipo == TipoCampo.largo ? 4 : 1,
                style: AppTextStyles.body(size: 14, color: AppColors.texto(context)),
                decoration: InputDecoration(
                  labelText: c.obligatorio ? '${c.etiqueta} *' : c.etiqueta,
                  filled: true,
                  fillColor: AppColors.fondo(context),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
              const SizedBox(height: 12),
            ],
            const SizedBox(height: 4),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.of(sheet).pop(false),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: const Text('Cancelar'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: () {
                    final falta = a.campos.where((c) => c.obligatorio && controles[c.clave]!.text.trim().isEmpty);
                    if (falta.isNotEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Escribe ${falta.first.etiqueta.toLowerCase()}.')));
                      return;
                    }
                    Navigator.of(sheet).pop(true);
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.mostaza,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: const Text('Guardar cambios'),
                ),
              ),
            ]),
          ]),
        ),
      ),
    ),
  );
  final valores = {for (final e in controles.entries) e.key: e.value.text};
  for (final c in controles.values) {
    c.dispose();
  }
  if (guardar != true || !context.mounted) return;
  await _ejecutar(context, () => guardarEdicion(a, r, valores), 'Cambios guardados.');
}

/// Anular: lo que pide motivo (compras, ventas, devoluciones) lo pide con al
/// menos 5 letras, como en la web; lo demás solo se confirma.
Future<void> anularRegistroServidor(BuildContext context, ModuloAdmin modulo, AdminRegistro r) async {
  final a = accionesPorModulo[modulo]!;
  final conMotivo = a.anular == ModoAnular.compraConMotivo || a.anular == ModoAnular.filaConMotivo;
  final motivo = TextEditingController();
  final seguro = await showDialog<bool>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, set) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        icon: const Icon(Icons.block_rounded, color: AppColors.tomate, size: 30),
        title: Text('¿Anular ${r.titulo}?', textAlign: TextAlign.center, style: AppTextStyles.heading(size: 16)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(
            conMotivo
                ? 'Queda anulado y no se puede reactivar.'
                : modulo == ModuloAdmin.proveedores
                    ? 'El proveedor queda inactivo; sus compras se conservan.'
                    : 'Queda inactivo. Lo puedes reactivar cuando quieras.',
            textAlign: TextAlign.center,
            style: AppTextStyles.body(size: 13),
          ),
          if (conMotivo) ...[
            const SizedBox(height: 12),
            TextField(
              controller: motivo,
              autofocus: true,
              maxLines: 2,
              onChanged: (_) => set(() {}),
              decoration: InputDecoration(
                labelText: 'Motivo (mínimo 5 letras)',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ],
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.of(d).pop(false), child: const Text('Cancelar')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.tomate),
            onPressed: conMotivo && motivo.text.trim().length < 5 ? null : () => Navigator.of(d).pop(true),
            child: const Text('Anular'),
          ),
        ],
      ),
    ),
  );
  final texto = motivo.text;
  motivo.dispose();
  if (seguro != true || !context.mounted) return;
  await _ejecutar(context, () => cambiarEstado(a, r, activar: false, motivo: texto), '${r.titulo} quedó anulado.');
}

Future<void> reactivarRegistroServidor(BuildContext context, ModuloAdmin modulo, AdminRegistro r) =>
    _ejecutar(context, () => cambiarEstado(accionesPorModulo[modulo]!, r, activar: true), '${r.titulo} quedó activo.');

Future<void> eliminarRegistroServidor(BuildContext context, ModuloAdmin modulo, AdminRegistro r) async {
  final seguro = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      icon: const Icon(Icons.delete_outline_rounded, color: AppColors.tomate, size: 30),
      title: Text('¿Eliminar ${r.titulo}?', textAlign: TextAlign.center, style: AppTextStyles.heading(size: 16)),
      content: Text(
        'Se borra para siempre. Si tiene movimientos (ventas, compras, pedidos), el sistema no deja borrarlo: anúlalo en su lugar.',
        textAlign: TextAlign.center,
        style: AppTextStyles.body(size: 13),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(d).pop(false), child: const Text('Cancelar')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.tomate),
          onPressed: () => Navigator.of(d).pop(true),
          child: const Text('Eliminar'),
        ),
      ],
    ),
  );
  if (seguro != true || !context.mounted) return;
  await _ejecutar(context, () => eliminarRegistro(accionesPorModulo[modulo]!, r), '${r.titulo} se eliminó.');
}

class _EstadoChip extends StatelessWidget {
  final String texto;
  const _EstadoChip({required this.texto});

  @override
  Widget build(BuildContext context) {
    final t = texto.toLowerCase();
    final color = t.startsWith('anulad') || t.startsWith('inactiv') || t.contains('agotad')
        ? AppColors.tomate
        : t.contains('bajo') || t.contains('parte')
            ? AppColors.mostaza
            : AppColors.verde;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(100)),
      child: Text(texto, style: AppTextStyles.heading(size: 11, color: color)),
    );
  }
}
