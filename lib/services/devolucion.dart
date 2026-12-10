import 'dart:convert';

import 'api.dart';

/// Registrar una devolución desde la móvil, igual que en el panel web
/// (useAdminPanel: saleReturnBlock, el guardado de «devoluciones» y
/// buildProductionRows para la Reposición).
///
/// Filas del panel:
/// - venta: [0 código, 1 vendedor, 2 cliente, 3 fecha, 4 tipo, 5 método, 6 subtotal, 7 total, 8 estado, 9 pedido, 10 estado del pedido, 11 líneas JSON]
/// - devolución: [0 código, 1 venta, 2 cliente, 3 comentario, 4 tipo, 5 fecha, 6 productos JSON, 7 id, 8 total devuelto, 9 estado, 10 motivo de anulación]
/// - producción: [0 código, 1 productos, 2 cantidad, 3 turno, 4 fecha, 5 hora, 6 fecha, 7 hora, 8 estado, …, 12 historial, 13 líneas, 14, 15 pedido/devolución, 16 comentario]

const tiposDevolucion = ['Reembolso', 'Reposición'];

bool _activa(Object? estado) => !'${estado ?? ''}'.toLowerCase().startsWith('anulad');

/// Por qué no se puede devolver esta venta ('' si se puede).
String bloqueoDevolucion(List venta, List<List> devoluciones, List<List> produccion) {
  if (venta.length > 8 && !_activa(venta[8])) return 'Esta venta está anulada.';
  // Una venta se devuelve una vez y completa (si la devolución se anula, queda libre otra vez)
  for (final d in devoluciones) {
    if (d.length > 1 && '${d[1]}' == '${venta[0]}' && _activa(d.length > 9 ? d[9] : 'Activa')) {
      return 'Esta venta ya tiene la devolución ${d[0]}.';
    }
  }
  final pedido = venta.length > 9 ? '${venta[9] ?? ''}'.trim() : '';
  if (pedido.isEmpty || pedido == 'Sin pedido') return '';
  final ordenes = produccion
      .where((o) => o.length > 15 && '${o[15]}' == pedido && '${o[8]}' != 'Producto no conforme')
      .toList();
  if (ordenes.isEmpty) return 'El pedido $pedido no tiene orden de producción terminada.';
  for (final o in ordenes) {
    final estado = '${o[8]}'.isEmpty ? 'Recibido' : '${o[8]}';
    if (estado != 'En camino' && estado != 'Entregado') {
      return 'La orden de producción ${o[0]} del pedido $pedido está en «$estado»: solo se puede devolver cuando haya salido de cocina.';
    }
  }
  return '';
}

/// Las líneas guardadas en la venta (productos y sus adiciones).
List<Map<String, dynamic>> lineasDeVenta(List venta) {
  try {
    final l = jsonDecode('${venta.length > 11 ? venta[11] ?? '[]' : '[]'}');
    if (l is! List) return const [];
    return [
      for (final (i, x) in l.indexed)
        if (x is Map && '${x['product'] ?? ''}'.trim().isNotEmpty && (num.tryParse('${x['quantity']}') ?? 0) > 0)
          {
            'id': '${x['id'] ?? 'sale-line-$i'}',
            'product': '${x['product']}'.trim(),
            'category': '${x['category'] ?? ''}',
            'quantity': num.parse('${x['quantity']}'),
            'unitPrice': num.tryParse('${x['unitPrice']}') ?? 0,
            if (x['parentId'] != null) 'parentId': '${x['parentId']}',
            if (x['sauces'] is List && (x['sauces'] as List).isNotEmpty) 'sauces': [for (final s in x['sauces']) '$s'],
            if ('${x['note'] ?? ''}'.isNotEmpty) 'note': '${x['note']}',
          },
    ];
  } catch (_) {
    return const [];
  }
}

String _fecha(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
String _hora(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
int _numero(Object? codigo, String prefijo) =>
    int.tryParse(RegExp('^$prefijo-(\\d+)\$', caseSensitive: false).firstMatch('${codigo ?? ''}')?.group(1) ?? '') ?? 0;
String _siguiente(List<List> filas, String prefijo) {
  final ultimo = filas.fold(0, (m, f) => f.isEmpty ? m : (_numero(f[0], prefijo) > m ? _numero(f[0], prefijo) : m));
  return '$prefijo-${(ultimo + 1).toString().padLeft(4, '0')}';
}

/// La fila de la devolución: se devuelve todo lo vendido y el total pagado (con domicilio).
List<Object?> filaDevolucion({
  required List venta,
  required List<List> devoluciones,
  required String tipo,
  required String comentario,
  required DateTime hoy,
}) {
  final total = num.tryParse('${venta.length > 7 ? venta[7] : ''}') ?? num.tryParse('${venta.length > 6 ? venta[6] : ''}') ?? 0;
  return [
    _siguiente(devoluciones, 'DEV'),
    '${venta[0]}',
    '${venta.length > 2 ? venta[2] ?? '' : ''}',
    comentario.trim(),
    tipo,
    _fecha(hoy),
    jsonEncode([
      for (final l in lineasDeVenta(venta))
        {
          'id': l['id'],
          'product': l['product'],
          'quantity': l['quantity'],
          'unitPrice': l['unitPrice'],
          if (l['parentId'] != null) 'parentId': l['parentId'],
        },
    ]),
    '',
    total,
    'Activa',
    '',
  ];
}

/// La orden de producción de una Reposición: vuelve a hacer lo devuelto,
/// ligada al código de la devolución (como la web: turno al final de la cola).
List<Object?>? filaReposicion({
  required List devolucion,
  required List venta,
  required List<List> produccion,
  required DateTime hoy,
}) {
  final lineas = lineasDeVenta(venta);
  if (lineas.isEmpty) return null;
  final principales = lineas.where((l) => l['parentId'] == null).toList();
  final totales = <String, num>{};
  for (final l in principales) {
    totales[l['product'] as String] = (totales[l['product']] ?? 0) + (l['quantity'] as num);
  }
  final adiciones = lineas.length - principales.length;
  final etiqueta = [for (final e in totales.entries) e.value > 1 ? '${e.key} ×${e.value}' : e.key].join(', ') +
      (adiciones > 0 ? ' + $adiciones ${adiciones == 1 ? 'adición' : 'adiciones'}' : '');
  final turno = produccion.fold<num>(0, (m, f) {
        final t = num.tryParse('${f.length > 3 ? f[3] : ''}') ?? 0;
        return t > m ? t : m;
      }) +
      1;
  final fecha = _fecha(hoy), hora = _hora(hoy);
  const estado = 'Confirmado';
  return [
    _siguiente(produccion, 'OP'),
    etiqueta,
    principales.fold<num>(0, (s, l) => s + (l['quantity'] as num)),
    turno,
    fecha,
    hora,
    fecha,
    hora,
    estado,
    '',
    0,
    'Sí',
    jsonEncode([
      {'status': estado, 'date': fecha, 'time': hora}
    ]),
    jsonEncode([
      for (final l in lineas)
        {
          'id': l['id'],
          'name': l['product'],
          'quantity': l['quantity'],
          'category': l['category'],
          if (l['parentId'] != null) 'parentId': l['parentId'],
          if (l['sauces'] != null) 'sauces': l['sauces'],
          if (l['note'] != null) 'note': l['note'],
        },
    ]),
    'No',
    '${devolucion[0]}',
    'Reposición por devolución ${devolucion[0]}: ${devolucion[3]}',
  ];
}

/// Guarda la devolución y, si es Reposición, su orden de producción.
/// Devuelve el código de la devolución.
Future<String> registrarDevolucion({
  required List venta,
  required List<List> devoluciones,
  required List<List> produccion,
  required String tipo,
  required String comentario,
  DateTime? ahora,
}) async {
  final hoy = ahora ?? DateTime.now();
  final bloqueo = bloqueoDevolucion(venta, devoluciones, produccion);
  if (bloqueo.isNotEmpty) throw ApiError(409, bloqueo);
  if (comentario.trim().isEmpty) throw const ApiError(400, 'Escribe por qué se devuelve.');
  final fila = filaDevolucion(venta: venta, devoluciones: devoluciones, tipo: tipo, comentario: comentario, hoy: hoy);
  if (tipo == 'Reposición' && lineasDeVenta(venta).isEmpty) {
    throw const ApiError(400, 'Esta venta no tiene sus productos guardados: no se puede hacer la reposición.');
  }
  final guardada = await Api.post('/devoluciones', {'datos_panel': fila});
  // El servidor pone el código (y el total): la orden de reposición se liga al que quedó guardado
  final filaGuardada = guardada is Map && guardada['datos_panel'] is List ? guardada['datos_panel'] as List : fila;
  final orden = tipo == 'Reposición'
      ? filaReposicion(devolucion: filaGuardada, venta: venta, produccion: produccion, hoy: hoy)
      : null;
  if (orden != null) {
    try {
      await Api.post('/ordenes-produccion', {'datos_panel': orden});
    } on ApiError catch (e) {
      throw ApiError(e.status, 'La devolución ${filaGuardada[0]} quedó registrada, pero no su orden de reposición: ${e.mensaje}');
    }
  }
  return '${filaGuardada[0]}';
}
