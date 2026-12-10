import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:parche_mini_burger/domiciliario/screens/detalle_entrega_screen.dart';
import 'package:parche_mini_burger/models/order.dart';
import 'package:parche_mini_burger/services/api.dart';
import 'package:parche_mini_burger/state/app_scope.dart';
import 'package:parche_mini_burger/state/orders_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// El repartidor ve los domicilios reales del backend y, al entregar, registra
/// el efectivo que cobró (ya no hay PIN que el backend no conoce).
void main() {
  late List<http.Request> peticiones;

  Map<String, dynamic> pedido(int id, String estado,
          {String tipo = 'domicilio', String pago = 'Pendiente', int total = 30000, int? abono}) =>
      {
        'id_pedido': id, 'estado': estado, 'estado_pago': pago, 'tipo_entrega': tipo,
        'metodo_pago': 'Efectivo', 'subtotal': total - 5000, 'costo_domicilio_cop': 5000,
        'total': total, 'abono': abono, 'creado_en': '2026-11-28T15:0$id:00Z',
        'nombre_contacto': 'Ana', 'telefono_contacto': '3001234567',
        'direccion_entrega': 'Calle 50 # 45-20', 'items': [], 'historial': [],
      };

  setUp(() {
    peticiones = [];
    SharedPreferences.setMockInitialValues({});
    Api.cliente = MockClient((request) async {
      peticiones.add(request);
      final data = request.method == 'GET'
          ? [
              pedido(1, 'En camino'),
              pedido(2, 'En cocina'),
              pedido(3, 'Entregado', pago: 'Pagado'),
              pedido(4, 'En camino', tipo: 'recoger'), // no es domicilio
              pedido(5, 'Recibido'), // todavía no sale a cocina
            ]
          : {'id_pedido': 1, 'estado': 'Entregado', 'estado_pago': 'Pagado'};
      return http.Response(jsonEncode({'ok': true, 'data': data}), 200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    });
  });
  tearDown(() => Api.cliente = http.Client());

  test('trae solo los domicilios en cocina, en camino o entregados', () async {
    final pedidos = OrdersModel();
    await pedidos.cargarEntregas('repartidor@parche.co');

    expect(pedidos.pedidos.map((p) => p.codigo).toSet(), {'PED-0001', 'PED-0002', 'PED-0003'});
    expect(pedidos.pedidosAsignados('repartidor@parche.co'), hasLength(3));
  });

  test('lo que se cobra al entregar es lo que dice el backend', () {
    Order con(String pago, {int abono = 0}) =>
        Order(id: 'PED-0009', fecha: DateTime(2026), status: OrderStatus.enCamino,
            lineas: const [], subtotal: 95000, domicilio: 5000, metodoPago: 'Efectivo',
            estadoPago: pago, abono: abono);
    expect(con('Pendiente').porCobrar, 100000);
    expect(con('Abonado', abono: 60000).porCobrar, 40000);
    expect(con('Abonado').porCobrar, 50000); // sin el valor guardado: la mitad
    expect(con('Pagado').porCobrar, 0);
  });

  testWidgets('al entregar registra el efectivo cobrado en el backend', (tester) async {
    tester.view.physicalSize = const Size(420, 2200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final pedidos = OrdersModel();
    await tester.runAsync(() => pedidos.cargarEntregas('repartidor@parche.co'));
    final enCamino = pedidos.porId('PED-0001')!;

    await tester.pumpWidget(AppScope(
      pedidosInicial: pedidos,
      child: MaterialApp(home: DetalleEntregaScreen(pedido: enCamino)),
    ));
    await tester.pumpAndSettle();
    expect(find.text('\$30.000'), findsWidgets); // por cobrar

    await tester.tap(find.widgetWithText(ElevatedButton, 'Entregado'));
    await tester.pumpAndSettle();
    expect(find.text('Confirmar entrega'), findsOneWidget);

    // Menos de lo que se debe: no deja
    await tester.enterText(find.byType(TextField), '20000');
    await tester.tap(find.widgetWithText(FilledButton, 'Entregado'));
    await tester.pump();
    expect(find.text('Debes cobrar al menos \$30.000.'), findsOneWidget);

    // Le pagan con un billete de 50.000
    await tester.enterText(find.byType(TextField), '50000');
    await tester.pump();
    expect(find.text('Devuelves \$20.000'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Entregado'));
    await tester.pumpAndSettle();

    final entrega = peticiones.where((p) => p.method == 'POST').single;
    expect(entrega.url.path, endsWith('/pedidos/1/entrega'));
    expect(jsonDecode(entrega.body), {'efectivo': 50000});
    expect(enCamino.status, OrderStatus.entregado);
    expect(enCamino.estadoPago, 'Pagado');
  });
}
