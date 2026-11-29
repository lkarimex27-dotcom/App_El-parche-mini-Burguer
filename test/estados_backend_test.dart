import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:parche_mini_burger/admin/data/admin_repository.dart';
import 'package:parche_mini_burger/admin/models/permisos.dart';
import 'package:parche_mini_burger/admin/screens/admin_pedido_detalle_screen.dart';
import 'package:parche_mini_burger/admin/widgets/registro_servidor.dart';
import 'package:parche_mini_burger/models/rol.dart';
import 'package:parche_mini_burger/services/api.dart';
import 'package:parche_mini_burger/services/pedidos_api.dart';
import 'package:parche_mini_burger/state/app_scope.dart';
import 'package:parche_mini_burger/state/orders_model.dart';
import 'package:parche_mini_burger/state/user_model.dart';

/// Confirmar pedidos, su pago y mover la producción: lo hace el backend.
void main() {
  late List<http.Request> enviadas;
  late Map<String, dynamic> pedidoBackend;

  Map<String, dynamic> pedido({String estado = 'Recibido', String pago = 'Pendiente', String metodo = 'Transferencia',
          String tipo = 'recoger', List<Map<String, dynamic>> comprobantes = const []}) =>
      {
        'id_pedido': 51, 'estado': estado, 'estado_pago': pago, 'metodo_pago': metodo, 'tipo_entrega': tipo,
        'direccion_entrega': tipo == 'domicilio' ? 'Calle 1' : 'Recoger en el local', 'subtotal': 30000,
        'costo_domicilio_cop': 0, 'abono': 0, 'creado_en': '2026-11-28T15:00:00Z', 'items': [],
        'comprobantes': comprobantes, 'historial': [],
      };

  setUp(() {
    enviadas = [];
    pedidoBackend = pedido();
    Api.cliente = MockClient((request) async {
      if (request.method != 'GET') enviadas.add(request);
      final data = request.url.path == '/api/pedidos' ? [pedidoBackend] : {'ok': true};
      return http.Response(jsonEncode({'ok': true, 'data': data}), 200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    });
    final view = TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher.views.first;
    view.physicalSize = const Size(400, 1600);
    view.devicePixelRatio = 1.0;
  });
  tearDown(() {
    Api.cliente = http.Client();
    final view = TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher.views.first;
    view.resetPhysicalSize();
    view.resetDevicePixelRatio();
  });

  UserModel admin() => UserModel(nombre: 'Ana', rol: Rol.administrador)..rolesBackend = const ['ADMINISTRADOR'];

  Future<void> abrir(WidgetTester tester) async {
    final pedidos = OrdersModel(iniciales: [pedidoDesdeBackend(pedidoBackend)]);
    await tester.pumpWidget(AppScope(
      usuarioInicial: admin(),
      pedidosInicial: pedidos,
      child: MaterialApp(home: AdminPedidoDetalleScreen(pedido: pedidos.pedidos.single)),
    ));
    await tester.pumpAndSettle();
  }

  test('el siguiente paso sale del estado del backend; la contraentrega a domicilio la cobra el domiciliario', () {
    expect(siguienteEstado(pedidoDesdeBackend(pedido())), 'Confirmado');
    expect(siguienteEstado(pedidoDesdeBackend(pedido(estado: 'Por confirmar'))), 'Recibido');
    expect(siguienteEstado(pedidoDesdeBackend(pedido(estado: 'Entregado'))), isNull);
    expect(cobraEnPuerta(pedidoDesdeBackend(pedido(metodo: 'Efectivo', tipo: 'domicilio'))), isTrue);
    expect(cobraEnPuerta(pedidoDesdeBackend(pedido(metodo: 'Efectivo'))), isFalse);
  });

  testWidgets('«Confirmar pedido» lo manda al backend (que crea su orden de producción)', (tester) async {
    await abrir(tester);

    await tester.tap(find.text('Confirmar pedido'));
    await tester.pumpAndSettle();
    expect(find.textContaining('orden de producción'), findsWidgets);
    await tester.tap(find.text('Sí, continuar'));
    await tester.pumpAndSettle();

    final post = enviadas.single;
    expect(post.method, 'POST');
    expect(post.url.path, '/api/pedidos/51/estado');
    expect(jsonDecode(post.body), {'estado': 'Confirmado'});
  });

  testWidgets('el comprobante se aprueba con lo que llegó o se rechaza con motivo', (tester) async {
    pedidoBackend = pedido(pago: 'Pendiente de verificación', comprobantes: [
      {'indice': 0, 'valor': 30000},
    ]);
    await abrir(tester);

    await tester.tap(find.text('Aprobar pago'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, '30000'), findsOneWidget); // propone lo que dijo el comprobante
    await tester.tap(find.text('Listo'));
    await tester.pumpAndSettle();
    expect(enviadas.last.method, 'PATCH');
    expect(jsonDecode(enviadas.last.body), {'valor_recibido': 30000});

    await tester.tap(find.text('Rechazar'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'No llegó a la cuenta');
    await tester.tap(find.text('Listo'));
    await tester.pumpAndSettle();
    expect(jsonDecode(enviadas.last.body),
        {'estado_pago': 'Rechazado', 'motivo_rechazo_pago': 'No llegó a la cuenta', 'produccion_autorizada': false});
  });

  testWidgets('una contraentrega a domicilio solo se marca pagada si pagó en el local, y no se entrega sin pagar',
      (tester) async {
    pedidoBackend = pedido(estado: 'En camino', metodo: 'Efectivo', tipo: 'domicilio');
    await abrir(tester);

    expect(find.text('Lo entrega y lo cobra el domiciliario: él lo deja pagado y entregado.'), findsOneWidget);
    await tester.tap(find.text('Pagó en el local'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sí, pagó en el local'));
    await tester.pumpAndSettle();
    expect(jsonDecode(enviadas.single.body), {'estado_pago': 'Pagado', 'pagado_en_local': true});
  });

  testWidgets('una orden de producción se pasa al siguiente estado en el backend', (tester) async {
    final orden = AdminRegistro(id: 'op-12', titulo: 'OP-0043', detalle: '', estado: 'Confirmado', idBackend: 12, datos: {
      'fila': ['OP-0043', 'Mini', 1, 43, '2026-11-28', '16:37', '2026-11-28', '16:37', 'Confirmado', '', 0, 'Sí', '[]', '[]',
        'No', 'PED-0051', ''],
    });
    await tester.pumpWidget(AppScope(
      usuarioInicial: admin(),
      child: MaterialApp(
          home: Scaffold(body: AccionesRegistroBar(modulo: ModuloAdmin.produccion, registro: orden))),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Pasar a En cocina'));
    await tester.pumpAndSettle();
    expect(find.text('Se descuentan del inventario los insumos de su ficha técnica.'), findsOneWidget);
    await tester.tap(find.text('Sí, pasar'));
    await tester.pumpAndSettle();

    final post = enviadas.single;
    expect(post.url.path, '/api/ordenes-produccion/12/estado');
    expect(jsonDecode(post.body), {'estado': 'En cocina'});
  });
}
