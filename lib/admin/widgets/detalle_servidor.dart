import 'package:flutter/material.dart';

import '../../models/precio.dart';
import '../../services/admin_acciones.dart';
import '../../services/api.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_image.dart';
import '../models/permisos.dart';

/// El cuerpo del ojo «Ver detalle»: encabezado con foto o ícono, cifras
/// principales, los datos por secciones, las líneas (de una compra, venta,
/// devolución u orden), el historial y la ficha técnica como en la web.
class DetalleServidorVista extends StatelessWidget {
  final ModuloAdmin modulo;
  final String titulo;
  final String estado;
  final DetalleRegistro detalle;
  final Widget? acciones;

  /// GET de las versiones anteriores de la ficha (null: no se muestran).
  final String? rutaVersiones;
  const DetalleServidorVista({
    this.rutaVersiones,
    super.key,
    required this.modulo,
    required this.titulo,
    required this.estado,
    required this.detalle,
    this.acciones,
  });

  static const _ordenGrupos = [
    'Información',
    'Inventario',
    'Valores',
    'Contacto',
    'Novedades'
  ];

  @override
  Widget build(BuildContext context) {
    final d = detalle;
    final grupos = <String, List<CampoDetalle>>{};
    for (final c in d.campos) {
      grupos.putIfAbsent(c.grupo, () => []).add(c);
    }
    final ficha = d.ficha;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Encabezado(
          modulo: modulo, titulo: titulo, estado: estado, imagen: d.imagen),
      if (d.stock != null) ...[
        const SizedBox(height: 16),
        _Stock(stock: d.stock!)
      ],
      if (d.precio != null &&
          ficha != null &&
          ficha.ingredientes.isNotEmpty) ...[
        const SizedBox(height: 16),
        _Margen(precio: d.precio!, costo: ficha.costoTotal),
      ],
      for (final g in _ordenGrupos)
        if (grupos[g] case final campos?) ...[
          const SizedBox(height: 16),
          _Seccion(titulo: g, child: _Campos(campos: campos)),
        ],
      if (d.lineas.isNotEmpty) ...[
        const SizedBox(height: 16),
        _Seccion(
            titulo: d.tituloLineas,
            child: _Lineas(lineas: d.lineas, total: d.totalLineas)),
      ],
      if (d.historial.isNotEmpty) ...[
        const SizedBox(height: 16),
        _Seccion(titulo: 'Historial', child: _Historial(eventos: d.historial)),
      ],
      if (ficha != null) ...[
        const SizedBox(height: 16),
        _FichaTecnica(ficha: ficha),
        if (rutaVersiones != null) ...[
          const SizedBox(height: 16),
          VersionesFicha(ruta: rutaVersiones!)
        ],
      ],
      if (acciones != null) ...[const SizedBox(height: 18), acciones!],
    ]);
  }
}

class _Encabezado extends StatelessWidget {
  final ModuloAdmin modulo;
  final String titulo;
  final String estado;
  final String imagen;
  const _Encabezado(
      {required this.modulo,
      required this.titulo,
      required this.estado,
      required this.imagen});

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      imagen.isNotEmpty
          ? AppImage('',
              fallbackUrl: imagen,
              placeholderIcon: modulo.icono,
              width: 64,
              height: 64,
              borderRadius: BorderRadius.circular(16))
          : Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: AppColors.mostaza.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(modulo.icono, color: AppColors.mostaza),
            ),
      const SizedBox(width: 14),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(modulo.label.toUpperCase(),
              style: AppTextStyles.body(
                  size: 10.5,
                  weight: FontWeight.w700,
                  color: AppColors.mostaza)),
          const SizedBox(height: 2),
          Text(titulo,
              style: AppTextStyles.heading(
                  size: 18, color: AppColors.texto(context))),
          const SizedBox(height: 6),
          EstadoChip(texto: estado),
        ]),
      ),
    ]);
  }
}

/// El color de un estado: rojo si está anulado, inactivo o agotado; mostaza
/// si está bajo o a medias; verde en lo demás.
Color colorDeEstado(String estado) {
  final t = estado.toLowerCase();
  return t.startsWith('anulad') ||
          t.startsWith('inactiv') ||
          t.contains('agotad') ||
          t.contains('rechaz')
      ? AppColors.tomate
      : t.contains('bajo') || t.contains('parte') || t.contains('pendiente')
          ? AppColors.mostaza
          : AppColors.verde;
}

class EstadoChip extends StatelessWidget {
  final String texto;
  const EstadoChip({super.key, required this.texto});

  @override
  Widget build(BuildContext context) {
    final color = colorDeEstado(texto);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(100)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(texto, style: AppTextStyles.heading(size: 11, color: color)),
      ]),
    );
  }
}

/// Una sección con su título, como en el panel web (raya mostaza + mayúsculas).
class _Seccion extends StatelessWidget {
  final String titulo;
  final Widget child;
  final Widget? extra;
  const _Seccion({required this.titulo, required this.child, this.extra});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: AppColors.fondo(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.linea(context)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Container(
            width: 4,
            height: 15,
            decoration: BoxDecoration(
                color: AppColors.mostaza,
                borderRadius: BorderRadius.circular(100)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(titulo.toUpperCase(),
                style: AppTextStyles.heading(
                    size: 11.5, color: AppColors.texto(context))),
          ),
          if (extra != null) extra!,
        ]),
        const SizedBox(height: 8),
        child,
      ]),
    );
  }
}

/// Los datos de una sección: etiqueta a la izquierda y valor a la derecha;
/// los largos (una dirección, una descripción) van debajo de su etiqueta.
class _Campos extends StatelessWidget {
  final List<CampoDetalle> campos;
  const _Campos({required this.campos});

  @override
  Widget build(BuildContext context) {
    final suave = AppColors.textoSuave(context);
    final texto = AppColors.texto(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (var i = 0; i < campos.length; i++)
        Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            border: i == 0
                ? null
                : Border(top: BorderSide(color: AppColors.linea(context))),
          ),
          child: campos[i].valor.length > 26 || campos[i].valor.contains('\n')
              ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(campos[i].etiqueta,
                      style: AppTextStyles.body(size: 12, color: suave)),
                  const SizedBox(height: 3),
                  SelectableText(campos[i].valor,
                      style: AppTextStyles.body(
                          size: 13.5, weight: FontWeight.w600, color: texto)),
                ])
              : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(campos[i].etiqueta,
                      style: AppTextStyles.body(size: 12.5, color: suave)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: SelectableText(campos[i].valor,
                          textAlign: TextAlign.right,
                          style: AppTextStyles.body(
                              size: 13.5,
                              weight: FontWeight.w600,
                              color: texto)),
                    ),
                  ),
                ]),
        ),
    ]);
  }
}

/// El stock de un insumo con su barra frente al mínimo (rojo si no llega).
class _Stock extends StatelessWidget {
  final (double, double, double?, String) stock;
  const _Stock({required this.stock});

  @override
  Widget build(BuildContext context) {
    final (actual, minimo, maximo, medida) = stock;
    final tope = (maximo ?? 0) > 0
        ? maximo!
        : (minimo > 0 ? minimo * 3 : (actual > 0 ? actual : 1));
    final color = actual <= 0
        ? AppColors.tomate
        : actual <= minimo
            ? AppColors.tomate
            : actual <= minimo * 1.5
                ? AppColors.mostaza
                : AppColors.verde;
    final aviso = actual <= 0
        ? 'Agotado: regístralo en Compras'
        : actual <= minimo
            ? 'Por debajo del mínimo: hay que comprar'
            : 'Por encima del mínimo';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('EN STOCK',
            style: AppTextStyles.body(
                size: 10.5, weight: FontWeight.w700, color: color)),
        const SizedBox(height: 2),
        Text('${formatoCantidad(actual)} $medida',
            style: AppTextStyles.heading(
                size: 24, color: AppColors.texto(context))),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(100),
          child: LinearProgressIndicator(
            value: (actual / tope).clamp(0, 1).toDouble(),
            minHeight: 8,
            color: color,
            backgroundColor: color.withValues(alpha: 0.15),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '$aviso · Mínimo ${formatoCantidad(minimo)}${maximo != null && maximo > 0 ? ' · Máximo ${formatoCantidad(maximo)}' : ''}',
          style: AppTextStyles.body(
              size: 12, color: AppColors.textoSuave(context)),
        ),
      ]),
    );
  }
}

/// Precio, costo de hacerlo (su ficha) y lo que queda, en tres cifras.
class _Margen extends StatelessWidget {
  final int precio;
  final double costo;
  const _Margen({required this.precio, required this.costo});

  @override
  Widget build(BuildContext context) {
    final ganancia = precio - costo.round();
    final porcentaje = precio > 0 ? (ganancia / precio * 100).round() : 0;
    Widget cifra(String etiqueta, String valor, Color color) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(16),
            ),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(etiqueta,
                  style: AppTextStyles.body(
                      size: 11, color: AppColors.textoSuave(context))),
              const SizedBox(height: 3),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(valor,
                    style: AppTextStyles.heading(size: 16, color: color)),
              ),
            ]),
          ),
        );
    return Row(children: [
      cifra('Precio', formatoPesos(precio), AppColors.texto(context)),
      const SizedBox(width: 8),
      cifra('Costo', formatoPesos(costo.round()), AppColors.mostaza),
      const SizedBox(width: 8),
      cifra('Ganancia · $porcentaje%', formatoPesos(ganancia),
          ganancia >= 0 ? AppColors.verde : AppColors.tomate),
    ]);
  }
}

/// Las líneas: cantidad, nombre (con sus salsas o su nota) y valor; las
/// adiciones van corridas bajo su producto. Al final, el total.
class _Lineas extends StatelessWidget {
  final List<LineaDetalle> lineas;
  final int? total;
  const _Lineas({required this.lineas, this.total});

  @override
  Widget build(BuildContext context) {
    final texto = AppColors.texto(context);
    final suave = AppColors.textoSuave(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (var i = 0; i < lineas.length; i++)
        Container(
          padding: EdgeInsets.fromLTRB(lineas[i].adicion ? 22 : 0, 8, 0, 8),
          decoration: BoxDecoration(
            border: i == 0 || lineas[i].adicion
                ? null
                : Border(top: BorderSide(color: AppColors.linea(context))),
          ),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              constraints: const BoxConstraints(minWidth: 38),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              decoration: BoxDecoration(
                color: AppColors.mostaza.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                  lineas[i].adicion
                      ? '+ ${lineas[i].cantidad}'
                      : lineas[i].cantidad,
                  textAlign: TextAlign.center,
                  style: AppTextStyles.heading(
                      size: 11.5, color: AppColors.mostaza)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(lineas[i].nombre,
                        style: AppTextStyles.body(
                            size: 13.5,
                            weight: lineas[i].adicion
                                ? FontWeight.w500
                                : FontWeight.w600,
                            color: texto)),
                    if (lineas[i].nota.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(lineas[i].nota,
                            style: AppTextStyles.body(size: 12, color: suave)),
                      ),
                  ]),
            ),
            if (lineas[i].valor != null) ...[
              const SizedBox(width: 8),
              Text(formatoPesos(lineas[i].valor!),
                  style: AppTextStyles.body(
                      size: 13, weight: FontWeight.w600, color: texto)),
            ],
          ]),
        ),
      if (total != null && total! > 0)
        Container(
          margin: const EdgeInsets.only(top: 6),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.mostaza.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(children: [
            Expanded(
                child: Text('Total',
                    style: AppTextStyles.body(size: 13, color: suave))),
            Text(formatoPesos(total!),
                style:
                    AppTextStyles.heading(size: 15, color: AppColors.mostaza)),
          ]),
        ),
    ]);
  }
}

/// Los cambios de estado de una orden, del primero al último.
class _Historial extends StatelessWidget {
  final List<(String, String)> eventos;
  const _Historial({required this.eventos});

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      for (var i = 0; i < eventos.length; i++)
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(
              width: 18,
              child: Column(children: [
                const SizedBox(height: 4),
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: i == eventos.length - 1
                        ? colorDeEstado(eventos[i].$1)
                        : AppColors.borde,
                    shape: BoxShape.circle,
                  ),
                ),
                if (i < eventos.length - 1)
                  Expanded(
                      child:
                          Container(width: 2, color: AppColors.linea(context))),
              ]),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(children: [
                  Expanded(
                    child: Text(eventos[i].$1,
                        style: AppTextStyles.body(
                            size: 13,
                            weight: FontWeight.w600,
                            color: AppColors.texto(context))),
                  ),
                  Text(eventos[i].$2,
                      style: AppTextStyles.body(
                          size: 12, color: AppColors.textoSuave(context))),
                ]),
              ),
            ),
          ]),
        ),
    ]);
  }
}

/// La ficha técnica como en el panel web: tabla de insumos con cantidad y
/// costo, el costo por unidad y los pasos numerados.
class _FichaTecnica extends StatelessWidget {
  final FichaDetalle ficha;
  const _FichaTecnica({required this.ficha});

  @override
  Widget build(BuildContext context) {
    final texto = AppColors.texto(context);
    final suave = AppColors.textoSuave(context);
    final linea = AppColors.linea(context);
    return _Seccion(
      titulo: 'Ficha técnica',
      extra: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: AppColors.mostaza.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(100),
        ),
        child: Text('Versión ${ficha.version}',
            style: AppTextStyles.heading(size: 10.5, color: AppColors.mostaza)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (ficha.nombre.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(ficha.nombre,
                style: AppTextStyles.body(size: 12.5, color: suave)),
          ),
        if (ficha.ingredientes.isNotEmpty)
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: linea),
            ),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    color: AppColors.superficie(context),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: Row(children: [
                      Expanded(
                          child: Text('Insumo',
                              style:
                                  AppTextStyles.body(size: 11, color: suave))),
                      Text('Cantidad',
                          style: AppTextStyles.body(size: 11, color: suave)),
                      SizedBox(
                        width: 76,
                        child: Text('Costo',
                            textAlign: TextAlign.right,
                            style: AppTextStyles.body(size: 11, color: suave)),
                      ),
                    ]),
                  ),
                  for (final i in ficha.ingredientes)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 9),
                      decoration: BoxDecoration(
                          border: Border(top: BorderSide(color: linea))),
                      child: Row(children: [
                        Expanded(
                            child: Text(i.insumo,
                                style: AppTextStyles.body(
                                    size: 13, color: texto))),
                        const SizedBox(width: 8),
                        Text('${formatoCantidad(i.cantidad)} ${i.medida}',
                            style:
                                AppTextStyles.body(size: 12.5, color: suave)),
                        SizedBox(
                          width: 76,
                          child: Text(
                              i.costo == null
                                  ? '—'
                                  : formatoPesos(i.costo!.round()),
                              textAlign: TextAlign.right,
                              style: AppTextStyles.body(
                                  size: 13,
                                  weight: FontWeight.w600,
                                  color: texto)),
                        ),
                      ]),
                    ),
                  Container(
                    color: AppColors.mostaza.withValues(alpha: 0.07),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    child: Row(children: [
                      Expanded(
                        child: Text('Costo de los insumos por unidad',
                            style:
                                AppTextStyles.body(size: 12.5, color: suave)),
                      ),
                      Text(formatoPesos(ficha.costoTotal.round()),
                          style: AppTextStyles.heading(
                              size: 14, color: AppColors.mostaza)),
                    ]),
                  ),
                ]),
          ),
        if (ficha.faltanCostos)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Algún insumo de la ficha no tiene costo o su unidad no se puede convertir: no se cuenta en el costo.',
              style: AppTextStyles.body(size: 11.5, color: AppColors.tomate),
            ),
          ),
        const SizedBox(height: 14),
        Text('Cómo se prepara',
            style: AppTextStyles.body(
                size: 11.5, weight: FontWeight.w600, color: suave)),
        const SizedBox(height: 8),
        if (ficha.pasos.isEmpty)
          Text('No hay pasos de preparación registrados.',
              style: AppTextStyles.body(size: 12.5, color: suave))
        else
          for (var p = 0; p < ficha.pasos.length; p++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child:
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  width: 22,
                  height: 22,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.mostaza.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: Text('${p + 1}',
                      style: AppTextStyles.heading(
                          size: 11, color: AppColors.mostaza)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(ficha.pasos[p],
                        style: AppTextStyles.body(size: 13.5, color: texto)),
                  ),
                ),
              ]),
            ),
      ]),
    );
  }
}

/// Las versiones anteriores de la ficha (la activa es la de arriba). Cada
/// una se abre para ver sus insumos y su preparación.
class VersionesFicha extends StatefulWidget {
  final String ruta;
  const VersionesFicha({super.key, required this.ruta});

  @override
  State<VersionesFicha> createState() => _VersionesFichaState();
}

class _VersionesFichaState extends State<VersionesFicha> {
  late final Future<dynamic> _versiones = Api.get(widget.ruta);

  @override
  Widget build(BuildContext context) {
    final suave = AppColors.textoSuave(context);
    final texto = AppColors.texto(context);
    return _Seccion(
      titulo: 'Versiones anteriores',
      child: FutureBuilder<dynamic>(
        future: _versiones,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Padding(
              padding: EdgeInsets.all(8),
              child: Center(
                  child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2))),
            );
          }
          if (snap.hasError) {
            final e = snap.error;
            return Text(e is ApiError ? e.mensaje : 'No se pudieron cargar',
                style: AppTextStyles.body(size: 12, color: suave));
          }
          final lista = snap.data is List ? snap.data as List : const [];
          if (lista.isEmpty) {
            return Text(
                'Esta es la primera versión: no tiene cambios anteriores.',
                style: AppTextStyles.body(size: 12, color: suave));
          }
          return Material(
            type: MaterialType.transparency,
            child: Column(children: [
              for (final v in lista.whereType<Map>())
                Theme(
                  data: Theme.of(context)
                      .copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    childrenPadding: const EdgeInsets.only(bottom: 10),
                    expandedCrossAxisAlignment: CrossAxisAlignment.start,
                    title: Text('Versión ${_etiqueta(v)}',
                        style: AppTextStyles.heading(size: 12.5, color: texto)),
                    subtitle: Text(_fecha(v['fecha']),
                        style: AppTextStyles.body(size: 11, color: suave)),
                    children: [
                      for (final i in _ingredientes(v))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text(
                              '• ${i['insumo']}: ${_cantidad(i['cantidad'])} ${i['medida'] ?? ''}',
                              style:
                                  AppTextStyles.body(size: 12, color: texto)),
                        ),
                      if (_contenido(v)['preparacion']
                              ?.toString()
                              .trim()
                              .isNotEmpty ??
                          false) ...[
                        const SizedBox(height: 6),
                        Text(_contenido(v)['preparacion'].toString(),
                            style: AppTextStyles.body(size: 12, color: suave)),
                      ],
                    ],
                  ),
                ),
            ]),
          );
        },
      ),
    );
  }

  static Map _contenido(Map v) =>
      v['contenido'] is Map ? v['contenido'] as Map : const {};
  static List<Map> _ingredientes(Map v) =>
      (_contenido(v)['ingredientes'] is List
              ? _contenido(v)['ingredientes'] as List
              : const [])
          .whereType<Map>()
          .toList();
  static String _etiqueta(Map v) {
    final propia = _contenido(v)['version']?.toString().trim() ?? '';
    return propia.isNotEmpty ? propia : '${v['numero_version'] ?? ''}';
  }

  static String _cantidad(Object? c) {
    final n = c is num ? c : num.tryParse('$c');
    if (n == null) return '$c';
    return n == n.roundToDouble() ? n.toInt().toString() : n.toString();
  }

  static String _fecha(Object? f) {
    final d = DateTime.tryParse('$f')?.toLocal();
    if (d == null) return '';
    String dos(int n) => n.toString().padLeft(2, '0');
    return 'Hasta el ${dos(d.day)}/${dos(d.month)}/${d.year}';
  }
}
