import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:parche_mini_burger/services/api.dart';
import 'package:parche_mini_burger/services/devolucion.dart';

/// Venta: [0 código, 1 vendedor, 2 cliente, 3 fecha, 4 tipo, 5 método, 6 subtotal, 7 total, 8 estado, 9 pedido, 10 estado pedido, 11 líneas]
List venta({String pedido = 'PED-0010', String estado = 'Pagada'}) => [
      'VEN-0005', 'Admin', 'Camila Ruiz', '2026-11-29', 'Domicilio', 'Efectivo', 20000, 24000, estado, pedido, 'Entregado',
      jsonEncode([
        {'id': 'l1', 'product': 'Hamburguesa Sencilla', 'category': 'Hamburguesas', 'quantity': 2, 'unitPrice': 10000, 'note': 'Sin cebolla'},
        {'id': 'l2', 'product': 'Queso extra', 'category': 'Adiciones', 'quantity': 1, 'unitPrice': 2000, 'parentId': 'l1'},
      ]),
    ];

List orden(String codigo, String pedido, String estado, int turno) =>
    [codigo, 'x', 1, turno, '2026-11-29', '12:00', '', '', estado, '', 0, '', '[]', '[]', '', pedido, ''];

void main() {
  final hoy = DateTime(2026, 11, 29, 21, 5);

  group('bloqueoDevolucion (como saleReturnBlock de la web)', () {
    test('venta anulada, ya devuelta u orden aún en cocina no se devuelven', () {
      expect(bloqueoDevolucion(venta(estado: 'Anulada'), [], []), 'Esta venta está anulada.');
      expect(bloqueoDevolucion(venta(), [['DEV-0001', 'VEN-0005', '', '', '', '', '[]', '', 0, 'Activa']], [orden('OP-1', 'PED-0010', 'Entregado', 1)]),
          'Esta venta ya tiene la devolución DEV-0001.');
      expect(bloqueoDevolucion(venta(), [], []), 'El pedido PED-0010 no tiene orden de producción terminada.');
      expect(bloqueoDevolucion(venta(), [], [orden('OP-1', 'PED-0010', 'En cocina', 1)]), contains('está en «En cocina»'));
    });

    test('una devolución anulada libera la venta; sin pedido no se revisa producción', () {
      expect(bloqueoDevolucion(venta(), [['DEV-0001', 'VEN-0005', '', '', '', '', '[]', '', 0, 'Anulada']], [orden('OP-1', 'PED-0010', 'En camino', 1)]), '');
      expect(bloqueoDevolucion(venta(pedido: 'Sin pedido'), [], []), '');
    });
  });

  test('la fila de la devolución lleva todo lo vendido y el total pagado', () {
    final f = filaDevolucion(venta: venta(), devoluciones: [['DEV-0007']], tipo: 'Reembolso', comentario: ' Llegó fría ', hoy: hoy);
    expect(f.sublist(0, 6), ['DEV-0008', 'VEN-0005', 'Camila Ruiz', 'Llegó fría', 'Reembolso', '2026-11-29']);
    expect((jsonDecode(f[6] as String) as List).length, 2);
    expect(f.sublist(8), [24000, 'Activa', '']);
  });

  test('la Reposición arma su orden de producción ligada a la devolución', () {
    final dev = filaDevolucion(venta: venta(), devoluciones: [], tipo: 'Reposición', comentario: 'Pan quemado', hoy: hoy);
    final op = filaReposicion(devolucion: dev, venta: venta(), produccion: [orden('OP-0041', 'PED-0010', 'Entregado', 7)], hoy: hoy)!;
    expect(op.sublist(0, 9), ['OP-0042', 'Hamburguesa Sencilla ×2 + 1 adición', 2, 8, '2026-11-29', '21:05', '2026-11-29', '21:05', 'Confirmado']);
    final lineas = jsonDecode(op[13] as String) as List;
    expect(lineas.first, {'id': 'l1', 'name': 'Hamburguesa Sencilla', 'quantity': 2, 'category': 'Hamburguesas', 'note': 'Sin cebolla'});
    expect(lineas.last['parentId'], 'l1');
    expect(op.sublist(15), ['DEV-0001', 'Reposición por devolución DEV-0001: Pan quemado']);
  });

  test('registrar una Reposición guarda la devolución y su orden en el servidor', () async {
    final enviadas = <String, List>{};
    Api.cliente = MockClient((r) async {
      final ruta = r.url.path.replaceFirst('/api', '');
      final fila = (jsonDecode(r.body) as Map)['datos_panel'] as List;
      enviadas[ruta] = fila;
      // El servidor cambia el código si chocaba con otro (dos devoluciones a la vez)
      final guardada = ruta == '/devoluciones' ? ['DEV-0042', ...fila.skip(1)] : fila;
      return http.Response(jsonEncode({'ok': true, 'data': {'id': 1, 'datos_panel': guardada}}), 201,
          headers: {'content-type': 'application/json'});
    });
    addTearDown(() => Api.cliente = http.Client());

    final codigo = await registrarDevolucion(
      venta: venta(),
      devoluciones: [],
      produccion: [orden('OP-0041', 'PED-0010', 'Entregado', 7)],
      tipo: 'Reposición',
      comentario: 'Pan quemado',
      ahora: hoy,
    );
    expect(codigo, 'DEV-0042');
    expect(enviadas['/devoluciones']![4], 'Reposición');
    // La orden de reposición queda ligada al código que guardó el servidor
    expect(enviadas['/ordenes-produccion']![15], 'DEV-0042');
  });
}
