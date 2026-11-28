import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:parche_mini_burger/services/api.dart';
import 'package:parche_mini_burger/services/pedidos_api.dart';
import 'package:parche_mini_burger/state/cart_model.dart';
import 'package:parche_mini_burger/state/orders_model.dart';
import 'package:parche_mini_burger/state/user_model.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parche_mini_burger/models/product.dart';
import 'package:parche_mini_burger/screens/payment_screen.dart';
import 'package:parche_mini_burger/screens/product_detail_screen.dart';
import 'package:parche_mini_burger/state/app_scope.dart';
import 'package:parche_mini_burger/widgets/primary_button.dart';
import 'package:parche_mini_burger/models/precio.dart';

void main() {
  setUp(() {
    final view = TestWidgetsFlutterBinding.ensureInitialized()
        .platformDispatcher
        .views
        .first;
    view.physicalSize = const Size(400, 900);
    view.devicePixelRatio = 1.0;
  });

  tearDown(() {
    final view = TestWidgetsFlutterBinding.ensureInitialized()
        .platformDispatcher
        .views
        .first;
    view.resetPhysicalSize();
    view.resetDevicePixelRatio();
  });

  /// Backend simulado: barrios y la creación del pedido (que devuelve el pedido).
  List<http.Request> backend() {
    final peticiones = <http.Request>[];
    SharedPreferences.setMockInitialValues({});
    Api.cliente = MockClient((request) async {
      peticiones.add(request);
      final data = request.url.path.endsWith('/barrios')
          ? [
              {'id_barrio': 8, 'nombre': 'Barrio Nuevo', 'costo_domicilio_cop': 5000, 'tiempo_desplazamiento_minutos': 20},
              {'id_barrio': 9, 'nombre': 'Manrique', 'costo_domicilio_cop': null},
            ]
          : request.url.path.endsWith('/pedidos')
              ? {
                  'id_pedido': 77, 'estado': 'Recibido', 'estado_pago': 'Pendiente', 'tipo_entrega': 'recoger',
                  'metodo_pago': 'Efectivo', 'subtotal': 30000, 'costo_domicilio_cop': 0, 'total': 30000,
                  'creado_en': '2026-11-28T15:00:00Z', 'nombre_contacto': 'Ana', 'items': [], 'historial': [],
                }
              : [];
      return http.Response(jsonEncode({'ok': true, 'data': data}), 200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    });
    addTearDown(() => Api.cliente = http.Client());
    return peticiones;
  }

  /// La pantalla de pago abierta desde otra (como desde el carrito), con un producto.
  Future<List<bool?>> abrirPago(WidgetTester tester, {OrdersModel? pedidos}) async {
    final resultados = <bool?>[];
    final carrito = CartModel()..agregar(product: demoProducts.first, cantidad: 2);
    await tester.pumpWidget(AppScope(
      carritoInicial: carrito,
      pedidosInicial: pedidos,
      usuarioInicial: UserModel(nombre: 'Ana Gómez', telefono: '3001234567'),
      child: MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => resultados.add(await Navigator.of(context)
                .push<bool>(MaterialPageRoute(builder: (_) => PaymentScreen(total: carrito.subtotal)))),
            child: const Text('pagar'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('pagar'));
    await tester.pumpAndSettle();
    return resultados;
  }

  /// Toca «Continuar» (o «Hacer pedido» en el último paso).
  Future<void> continuar(WidgetTester tester) async {
    await tester.tap(find.byType(PrimaryButton));
    await tester.pumpAndSettle();
  }

  testWidgets('con transferencia pide el comprobante (galería o archivos)', (tester) async {
    backend();
    await abrirPago(tester);
    await tester.tap(find.text('Recoger'));
    await tester.pumpAndSettle();
    await continuar(tester); // Entrega → Pago

    // En efectivo no se pide comprobante
    expect(find.text('Toca para subir tu comprobante'), findsNothing);
    await tester.tap(find.text('Nequi'));
    await tester.pumpAndSettle();
    // Las cuentas reales del negocio
    await tester.scrollUntilVisible(find.text('02177586911'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('02177586911'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Toca para subir tu comprobante'), 200, scrollable: find.byType(Scrollable).first);
    // Un poco más arriba, para que no quede debajo de la barra del total
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -200));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Toca para subir tu comprobante'));
    await tester.pumpAndSettle();
    expect(find.text('¿De dónde tomamos el comprobante?'), findsOneWidget);
    expect(find.text('Galería'), findsWidgets);
    expect(find.text('Archivos'), findsWidgets);
  });

  testWidgets('no se envía una transferencia sin comprobante', (tester) async {
    final peticiones = backend();
    await abrirPago(tester);
    await tester.tap(find.text('Recoger'));
    await tester.pumpAndSettle();
    await continuar(tester);
    await tester.tap(find.text('Nequi'));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(PrimaryButton));
    await tester.pump();
    expect(find.text('Sube el comprobante de la transferencia.'), findsOneWidget);
    expect(peticiones.where((p) => p.method == 'POST'), isEmpty);
  });

  testWidgets('un barrio sin tarifa no deja pedir domicilio', (tester) async {
    final peticiones = backend();
    await abrirPago(tester);
    await tester.enterText(find.byType(TextField).first, 'Calle 50 # 45-20');
    await tester.tap(find.byType(DropdownButtonFormField<Barrio>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Manrique').last);
    await tester.pumpAndSettle();

    await tester.tap(find.byType(PrimaryButton));
    await tester.pump();
    expect(find.textContaining('Todavía no tenemos la tarifa de domicilio para Manrique'), findsOneWidget);
    expect(peticiones.where((p) => p.method == 'POST'), isEmpty);
  });

  testWidgets('el domicilio suma la tarifa del barrio al total', (tester) async {
    backend();
    await abrirPago(tester);
    final subtotal = demoProducts.first.price * 2;
    await tester.tap(find.byType(DropdownButtonFormField<Barrio>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Barrio Nuevo').last);
    await tester.pumpAndSettle();
    // El total de abajo ya suma la tarifa del barrio
    expect(find.text(formatoPesos(subtotal + 5000)), findsWidgets);
  });

  testWidgets('para recoger en efectivo crea el pedido en el backend y vuelve al carrito', (tester) async {
    final peticiones = backend();
    final pedidos = OrdersModel();
    final resultados = await abrirPago(tester, pedidos: pedidos);
    await tester.tap(find.text('Recoger'));
    await tester.pumpAndSettle();

    await continuar(tester); // Entrega → Pago (efectivo)
    await continuar(tester); // Pago → Revisión
    expect(find.text('Revisa tu pedido'), findsOneWidget);
    await continuar(tester); // Hacer pedido

    final cuerpo = jsonDecode(peticiones.where((p) => p.method == 'POST').single.body) as Map;
    expect(cuerpo['tipo_entrega'], 'recoger');
    expect(cuerpo['pago'], 'Efectivo');
    expect(cuerpo['nombre'], 'Ana Gómez');
    expect(cuerpo.containsKey('comprobante'), isFalse);
    expect(cuerpo['items'], [
      {'producto': demoProducts.first.name, 'cantidad': 2, 'salsas': [], 'adiciones': []}
    ]);
    expect(resultados, [true]);
    expect(pedidos.pedidos.single.codigo, 'PED-0077');
  });

  testWidgets('si lo recibe otra persona, van su nombre y su teléfono', (tester) async {
    final peticiones = backend();
    await abrirPago(tester);
    await tester.tap(find.text('Recoger'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('El pedido lo recibe otra persona'), 150,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('El pedido lo recibe otra persona'));
    await tester.pumpAndSettle();
    // Se borran los datos de la cuenta para escribir los de quien recibe
    expect(find.text('Ana Gómez'), findsNothing);
    await tester.enterText(find.widgetWithText(TextField, 'Nombre de quien recibe'), 'Carlos Ruiz');
    await tester.enterText(find.widgetWithText(TextField, 'Teléfono de quien recibe'), '3109876543');

    await continuar(tester);
    await continuar(tester);
    expect(find.textContaining('(otra persona)'), findsOneWidget);
    await continuar(tester);

    final cuerpo = jsonDecode(peticiones.where((p) => p.method == 'POST').single.body) as Map;
    expect(cuerpo['nombre'], 'Carlos Ruiz');
    expect(cuerpo['telefono'], '3109876543');
  });

  testWidgets('el detalle ya no pide tamaño ni mitad y mitad', (tester) async {
    await tester.pumpWidget(AppScope(
      child: MaterialApp(home: ProductDetailScreen(product: demoProducts.first)),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Tamaño'), findsNothing);
    expect(find.text('Mediana'), findsNothing);
    expect(find.text('Grande'), findsNothing);
    expect(find.text('Pedir mitad y mitad'), findsNothing);

    // El precio del producto sí se ve, y el botón cobra eso.
    expect(find.text(formatoPesos(demoProducts.first.price)), findsWidgets);
    expect(
      find.text('Agregar · ${formatoPesos(demoProducts.first.price)}'),
      findsOneWidget,
    );
  });
}
