import 'package:flutter/material.dart';

import '../../services/admin_acciones.dart';
import '../../services/comprobante_pdf.dart';
import '../../models/precio.dart';
import '../../services/devolucion.dart';
import '../../services/api.dart';
import '../../state/app_scope.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_text_styles.dart';
import '../data/admin_repository.dart';
import '../data/sincronizar_panel.dart';
import '../models/permisos.dart';
import 'detalle_servidor.dart';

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
      if (modulo == ModuloAdmin.produccion && siguienteDeOrden(registro) != null && puedeMoverOrden(context, registro))
        boton(Icons.arrow_forward_rounded, 'Pasar a ${siguienteDeOrden(registro)}', AppColors.verde,
            () => avanzarOrdenServidor(context, registro)),
      if (p.editar)
        boton(Icons.edit_outlined, 'Editar', AppColors.mostaza, () => editarRegistroServidor(context, modulo, registro)),
      if (p.anular)
        boton(Icons.block_rounded, verboAnular(accionesPorModulo[modulo]), AppColors.tomate,
            () => anularRegistroServidor(context, modulo, registro)),
      if (p.reactivar)
        boton(Icons.restart_alt_rounded, 'Activar', AppColors.verde,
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

/// El ojo: todo lo que tiene el registro, con nombres claros. Lo corto va
/// en una hoja; lo largo (una ficha técnica, muchas líneas) en su propia
/// página: los modales son para información breve.
Future<void> verDetalleServidor(BuildContext context, ModuloAdmin modulo, AdminRegistro r) {
  // La ficha técnica pone el costo de cada insumo con lo que hay en Inventario
  final detalle = detalleRegistro(modulo, r, insumos: AppScope.admin(context).registros(ModuloAdmin.inventario));

  List<Widget> contenido(BuildContext c, VoidCallback cerrar) => [
        DetalleServidorVista(
          modulo: modulo,
          titulo: r.titulo,
          estado: r.estado,
          detalle: detalle,
          rutaVersiones: detalle.ficha != null && r.idBackend != null
              ? '${modulo == ModuloAdmin.inventario ? '/insumos' : '/productos'}/${r.idBackend}/ficha/versiones'
              : null,
        ),
        if (detalle.campos.isEmpty && detalle.lineas.isEmpty && detalle.ficha == null)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Text(r.detalle, style: AppTextStyles.body(size: 13, color: AppColors.texto(c))),
          ),
        const SizedBox(height: 10),
        Builder(builder: (b) {
          final p = PermisosRegistro.de(b, modulo, r);
          if (!p.editar && !p.anular && !p.reactivar && !p.eliminar) return const SizedBox.shrink();
          return AccionesSinVer(modulo: modulo, registro: r, alTerminar: cerrar, contexto: context);
        }),
        if (modulo == ModuloAdmin.ventas && r.estado != 'Anulada')
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: OutlinedButton.icon(
              onPressed: () async {
                try {
                  await compartirComprobante(r);
                } catch (_) {
                  if (c.mounted) {
                    ScaffoldMessenger.of(c).showSnackBar(const SnackBar(content: Text('No se pudo generar el comprobante')));
                  }
                }
              },
              icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
              label: const Text('Comprobante de pago (PDF)'),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ),
        if (modulo == ModuloAdmin.produccion && siguienteDeOrden(r) != null && puedeMoverOrden(context, r))
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: FilledButton.icon(
              onPressed: () {
                cerrar();
                if (context.mounted) avanzarOrdenServidor(context, r);
              },
              icon: const Icon(Icons.arrow_forward_rounded, size: 18),
              label: Text('Pasar a «${siguienteDeOrden(r)}»'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.verde,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ),
      ];

  if (esDetalleLargo(detalle)) {
    return Navigator.of(context).push<void>(MaterialPageRoute(
      builder: (pagina) => Scaffold(
        backgroundColor: AppColors.superficie(pagina),
        appBar: AppBar(
          backgroundColor: AppColors.superficie(pagina),
          elevation: 0,
          scrolledUnderElevation: 0.5,
          iconTheme: IconThemeData(color: AppColors.texto(pagina)),
          title: Text(
              switch (modulo) {
                ModuloAdmin.fichasTecnicas => 'Ficha técnica',
                ModuloAdmin.inventario => 'Detalle del insumo',
                ModuloAdmin.productos => 'Detalle del producto',
                _ => 'Detalle',
              },
              style: AppTextStyles.heading(size: 16, color: AppColors.texto(pagina))),
        ),
        body: SafeArea(
          top: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            children: contenido(pagina, () => Navigator.of(pagina).pop()),
          ),
        ),
      ),
    ));
  }

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheet) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.8,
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
          ...contenido(sheet, () => Navigator.of(sheet).pop()),
        ]),
      ),
    ),
  );
}

/// Un detalle con ficha técnica o con muchas líneas va en página aparte.
bool esDetalleLargo(DetalleRegistro d) => d.ficha != null || d.lineas.length > 4;

/// Las acciones dentro del detalle (sin el ojo, que ya está abierto).
class AccionesSinVer extends StatelessWidget {
  final ModuloAdmin modulo;
  final AdminRegistro registro;
  final VoidCallback alTerminar;
  /// La pantalla del módulo: el detalle se cierra antes de abrir el
  /// formulario, y con su propio contexto (ya cerrado) no abría nada.
  final BuildContext contexto;
  const AccionesSinVer(
      {super.key, required this.modulo, required this.registro, required this.alTerminar, required this.contexto});

  @override
  Widget build(BuildContext context) {
    final p = PermisosRegistro.de(context, modulo, registro);
    Widget boton(String texto, IconData icono, Color color, Future<void> Function(BuildContext, ModuloAdmin, AdminRegistro) f) =>
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () {
              alTerminar();
              if (contexto.mounted) f(contexto, modulo, registro);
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
      if (p.anular) boton(verboAnular(accionesPorModulo[modulo]), Icons.block_rounded, AppColors.tomate, anularRegistroServidor),
      if (p.reactivar) boton('Activar', Icons.restart_alt_rounded, AppColors.verde, reactivarRegistroServidor),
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
  // Sin dispose(): la hoja sigue dibujando los campos mientras se cierra (daba error al guardar)
  if (guardar != true || !context.mounted) return;
  await _ejecutar(context, () => guardarEdicion(a, r, valores), 'Cambios guardados.');
}

/// Anular: lo que pide motivo (compras, ventas, devoluciones) lo pide con al
/// menos 5 letras, como en la web; lo demás solo se confirma.
Future<void> anularRegistroServidor(BuildContext context, ModuloAdmin modulo, AdminRegistro r) async {
  final a = accionesPorModulo[modulo]!;
  final conMotivo = a.anular == ModoAnular.compraConMotivo || a.anular == ModoAnular.filaConMotivo;
  final verbo = verboAnular(a);
  final motivo = TextEditingController();
  final seguro = await showDialog<bool>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, set) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        icon: const Icon(Icons.block_rounded, color: AppColors.tomate, size: 30),
        title: Text('¿$verbo ${r.titulo}?', textAlign: TextAlign.center, style: AppTextStyles.heading(size: 16)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(
            conMotivo
                ? 'Queda anulado y no se puede reactivar.'
                : modulo == ModuloAdmin.proveedores
                    ? 'El proveedor queda inactivo; sus compras se conservan.'
                    : 'Queda inactivo. Lo puedes activar cuando quieras.',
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
            child: Text(verbo),
          ),
        ],
      ),
    ),
  );
  final texto = motivo.text;
  // Sin dispose(): el diálogo sigue dibujando los campos mientras se cierra (daba error al guardar)
  if (seguro != true || !context.mounted) return;
  await _ejecutar(context, () => cambiarEstado(a, r, activar: false, motivo: texto), conMotivo ? '${r.titulo} quedó anulado.' : '${r.titulo} quedó inactivo.');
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

/// Si el usuario puede crear en ese módulo desde la app.
bool puedeCrearServidor(BuildContext context, ModuloAdmin modulo) {
  final m = moduloBackend[modulo];
  return (crearPorModulo.containsKey(modulo) || modulo == ModuloAdmin.devoluciones) &&
      m != null &&
      AppScope.usuarioSinEscuchar(context).puede(m, 'CREAR');
}

/// Formulario corto para crear (categoría, proveedor, cliente o insumo).
Future<void> crearRegistroServidor(BuildContext context, ModuloAdmin modulo) async {
  if (modulo == ModuloAdmin.devoluciones) return registrarDevolucionServidor(context);
  final m = crearPorModulo[modulo]!;
  final controles = {
    for (final c in m.campos)
      if (c.tipo != TipoCampo.opcion && c.tipo != TipoCampo.categoriaInsumo) c.clave: TextEditingController()
  };
  final elegidos = <String, String?>{};
  // Las categorías de insumos vienen del backend
  Map<String, int> categorias = const {};
  if (m.campos.any((c) => c.tipo == TipoCampo.categoriaInsumo)) {
    try {
      categorias = await categoriasDeInsumos();
    } on ApiError catch (e) {
      if (context.mounted) _aviso(ScaffoldMessenger.of(context), e.mensaje, error: true);
      return;
    }
  }
  if (!context.mounted) return;
  String? error;
  final guardar = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheet) => StatefulBuilder(
      builder: (sheet, setSheet) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sheet).bottom),
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.superficie(sheet),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Nuevo en ${modulo.label.toLowerCase()}',
                  style: AppTextStyles.heading(size: 17, color: AppColors.texto(sheet))),
              if (m.aviso.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(m.aviso, style: AppTextStyles.body(size: 12.5, color: AppColors.textoSuave(sheet))),
                ),
              const SizedBox(height: 16),
              for (final c in m.campos) ...[
                if (c.tipo == TipoCampo.opcion || c.tipo == TipoCampo.categoriaInsumo)
                  DropdownButtonFormField<String>(
                    initialValue: elegidos[c.clave],
                    isExpanded: true,
                    items: [
                      for (final o in c.tipo == TipoCampo.opcion ? c.opciones : categorias.keys.toList())
                        DropdownMenuItem(value: o, child: Text(o, overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: (v) => setSheet(() => elegidos[c.clave] = v),
                    decoration: _decoracion(sheet, c),
                  )
                else
                  TextField(
                    controller: controles[c.clave],
                    keyboardType: _teclado(c.tipo),
                    minLines: 1,
                    maxLines: c.tipo == TipoCampo.largo ? 4 : 1,
                    style: AppTextStyles.body(size: 14, color: AppColors.texto(sheet)),
                    decoration: _decoracion(sheet, c),
                  ),
                const SizedBox(height: 12),
              ],
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(error!, style: AppTextStyles.body(size: 12.5, color: AppColors.tomate)),
                ),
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
                      final falta = m.campos.where((c) => c.obligatorio &&
                          (controles[c.clave]?.text.trim().isEmpty ?? (elegidos[c.clave] == null)));
                      if (falta.isNotEmpty) {
                        setSheet(() => error = 'Falta: ${falta.first.etiqueta.toLowerCase()}.');
                        return;
                      }
                      Navigator.of(sheet).pop(true);
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.mostaza,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: const Text('Crear'),
                  ),
                ),
              ]),
            ]),
          ),
        ),
      ),
    ),
  );
  final valores = <String, Object?>{
    for (final e in controles.entries) e.key: e.value.text,
    for (final c in m.campos)
      if (elegidos[c.clave] != null)
        c.clave: c.tipo == TipoCampo.categoriaInsumo ? categorias[elegidos[c.clave]] : elegidos[c.clave],
  };
  // Sin dispose(): la hoja sigue dibujando los campos mientras se cierra (daba error al guardar)
  if (guardar != true || !context.mounted) return;
  final nombre = '${valores['nombre'] ?? valores['nombre_categoria'] ?? ''}'.trim();
  await _ejecutar(context, () => crearRegistro(m, valores), '$nombre quedó creado.');
}

InputDecoration _decoracion(BuildContext context, CampoEditable c) => InputDecoration(
      labelText: c.obligatorio ? '${c.etiqueta} *' : c.etiqueta,
      filled: true,
      fillColor: AppColors.fondo(context),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
    );

TextInputType _teclado(TipoCampo t) => switch (t) {
      TipoCampo.entero => TextInputType.number,
      TipoCampo.decimal => const TextInputType.numberWithOptions(decimal: true),
      TipoCampo.telefono => TextInputType.phone,
      TipoCampo.correo => TextInputType.emailAddress,
      _ => TextInputType.text,
    };

// ───────────────────── Órdenes de producción: avanzar su estado ─────────────────────

const kFlujoProduccion = ['Recibido', 'Confirmado', 'En cocina', 'En camino', 'Entregado'];

/// El estado que sigue de una orden (null si terminó o es producto no conforme).
String? siguienteDeOrden(AdminRegistro r) {
  final fila = r.datos['fila'];
  final actual = fila is List && fila.length > 8 && '${fila[8]}'.isNotEmpty ? '${fila[8]}' : 'Recibido';
  final i = kFlujoProduccion.indexOf(actual);
  return i < 0 || i >= kFlujoProduccion.length - 1 ? null : kFlujoProduccion[i + 1];
}

bool _esDePedido(AdminRegistro r) {
  final fila = r.datos['fila'];
  return fila is List && fila.length > 15 && '${fila[15]}'.trim().toUpperCase().startsWith('PED-');
}

/// Quien edita producción mueve cualquier orden; quien solo edita pedidos, la
/// de un pedido (lo mismo que el backend).
bool puedeMoverOrden(BuildContext context, AdminRegistro r) {
  final u = AppScope.usuarioSinEscuchar(context);
  return r.idBackend != null &&
      (u.puede('ORDENES_PRODUCCION', 'EDITAR') || (_esDePedido(r) && u.puede('PEDIDOS', 'EDITAR')));
}

/// El backend mueve la orden: en cocina descuenta los insumos de su ficha (una
/// vez); al terminar una orden a mano suma lo preparado; su pedido la sigue.
Future<void> avanzarOrdenServidor(BuildContext context, AdminRegistro r) async {
  final sig = siguienteDeOrden(r);
  if (sig == null) return;
  final codigo = (r.datos['fila'] as List).first;
  final aviso = switch (sig) {
    'En cocina' => 'Se descuentan del inventario los insumos de su ficha técnica.',
    'En camino' => _esDePedido(r) ? 'Su pedido también queda «En camino».' : 'Lo preparado se suma al inventario.',
    'Entregado' => 'Su pedido también queda entregado (si ya está pagado).',
    _ => 'La orden pasa a «$sig».',
  };
  final seguro = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text('Pasar $codigo a «$sig»', style: AppTextStyles.heading(size: 15)),
      content: Text(aviso, style: AppTextStyles.body(size: 13)),
      actions: [
        TextButton(onPressed: () => Navigator.of(d).pop(false), child: const Text('Cancelar')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.verde),
          onPressed: () => Navigator.of(d).pop(true),
          child: const Text('Sí, pasar'),
        ),
      ],
    ),
  );
  if (seguro != true || !context.mounted) return;
  await _ejecutar(context, () => Api.post('/ordenes-produccion/${r.idBackend}/estado', {'estado': sig}),
      '$codigo quedó «$sig».');
}


// ───────────────────── Devoluciones: registrar (como en la web) ─────────────────────

bool _anulada(List f, int i) => '${f.length > i ? f[i] : ''}'.toLowerCase().startsWith('anulad');

/// Venta, tipo (Reembolso o Reposición) y por qué. Se devuelve todo lo vendido;
/// la Reposición crea su orden de producción.
Future<void> registrarDevolucionServidor(BuildContext context) async {
  final admin = AppScope.admin(context);
  List<List> filas(ModuloAdmin m) => [
        for (final r in admin.registros(m))
          if (r.datos['fila'] case final List f) f
      ];
  final ventas = filas(ModuloAdmin.ventas);
  final devoluciones = filas(ModuloAdmin.devoluciones);
  final produccion = filas(ModuloAdmin.produccion);
  // Solo las ventas vigentes sin devolución activa
  final elegibles = [
    for (final v in ventas)
      if (v.isNotEmpty && !_anulada(v, 8) && !devoluciones.any((d) => d.length > 1 && '${d[1]}' == '${v[0]}' && !_anulada(d, 9))) v
  ];
  final comentario = TextEditingController();
  List? venta;
  var tipo = tiposDevolucion.first;
  String? error;
  InputDecoration deco(BuildContext c, String label) => InputDecoration(
        labelText: label,
        filled: true,
        fillColor: AppColors.fondo(c),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      );
  final guardar = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheet) => StatefulBuilder(
      builder: (sheet, setSheet) {
        final bloqueo = venta == null ? '' : bloqueoDevolucion(venta!, devoluciones, produccion);
        final suave = AppColors.textoSuave(sheet);
        return Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sheet).bottom),
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.superficie(sheet),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
            ),
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('Registrar devolución', style: AppTextStyles.heading(size: 17, color: AppColors.texto(sheet))),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('Se devuelve todo lo vendido y el total pagado (con domicilio).',
                      style: AppTextStyles.body(size: 12.5, color: suave)),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<List>(
                  initialValue: venta,
                  isExpanded: true,
                  items: [
                    for (final v in elegibles)
                      DropdownMenuItem(
                        value: v,
                        child: Text(
                          '${v[0]} · ${v.length > 2 && '${v[2]}'.isNotEmpty ? v[2] : 'Sin cliente'} · '
                          '${formatoPesos((num.tryParse('${v.length > 7 ? v[7] : 0}') ?? 0).round())}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (v) => setSheet(() {
                    venta = v;
                    error = null;
                  }),
                  decoration: deco(sheet, 'Venta asociada *'),
                ),
                if (elegibles.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text('No hay ventas vigentes sin devolución.', style: AppTextStyles.body(size: 12, color: suave)),
                  ),
                if (bloqueo.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(bloqueo, style: AppTextStyles.body(size: 12.5, color: AppColors.tomate)),
                  ),
                const SizedBox(height: 12),
                SegmentedButton<String>(
                  segments: [for (final t in tiposDevolucion) ButtonSegment(value: t, label: Text(t))],
                  selected: {tipo},
                  onSelectionChanged: (s) => setSheet(() => tipo = s.first),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    tipo == 'Reposición'
                        ? 'Se crea una orden de producción para volver a hacer lo devuelto.'
                        : 'Se le devuelve el dinero al cliente.',
                    style: AppTextStyles.body(size: 12, color: suave),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: comentario,
                  minLines: 2,
                  maxLines: 4,
                  style: AppTextStyles.body(size: 14, color: AppColors.texto(sheet)),
                  decoration: deco(sheet, 'Comentario (por qué se devuelve) *'),
                ),
                const SizedBox(height: 12),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(error!, style: AppTextStyles.body(size: 12.5, color: AppColors.tomate)),
                  ),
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
                        final falta = venta == null
                            ? 'Falta: venta asociada.'
                            : bloqueo.isNotEmpty
                                ? bloqueo
                                : comentario.text.trim().isEmpty
                                    ? 'Falta: por qué se devuelve.'
                                    : null;
                        if (falta != null) {
                          setSheet(() => error = falta);
                          return;
                        }
                        Navigator.of(sheet).pop(true);
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.mostaza,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: const Text('Registrar'),
                    ),
                  ),
                ]),
              ]),
            ),
          ),
        );
      },
    ),
  );
  final elegida = venta;
  if (guardar != true || elegida == null || !context.mounted) return;
  await _ejecutar(
    context,
    () => registrarDevolucion(
      venta: elegida,
      devoluciones: devoluciones,
      produccion: produccion,
      tipo: tipo,
      comentario: comentario.text,
    ),
    tipo == 'Reposición' ? 'Devolución registrada; su orden de reposición quedó en producción.' : 'Devolución registrada.',
  );
}
