import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:parche_mini_burger/models/extras.dart';
import 'package:parche_mini_burger/models/product.dart';
import 'package:parche_mini_burger/screens/product_detail_screen.dart';
import 'package:parche_mini_burger/services/api.dart';
import 'package:parche_mini_burger/services/pedidos_api.dart';
import 'package:parche_mini_burger/state/app_scope.dart';
import 'package:parche_mini_burger/state/cart_model.dart';
import 'package:parche_mini_burger/state/user_model.dart';

/// La ficha no deja pedir más adiciones de las que hay, y las cantidades
/// (escritas tocando el número) viajan al backend con el pedido.
void main() {
  final hamburguesa = productosDelMenu.firstWhere((p) => p.permiteAdiciones);
  final tocineta = kAdiciones.firstWhere((a) => a.nombre == 'Tocineta');

  setUp(() {
    reemplazarStock({'tocineta': 2});
    final v = TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher.views.first;
    v.physicalSize = const Size(420, 1400);
    v.devicePixelRatio = 1.0;
  });
  tearDown(() {
    reemplazarStock({});
    final v = TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher.views.first;
    v.resetPhysicalSize();
    v.resetDevicePixelRatio();
  });

  testWidgets('escribir más adiciones de las que hay avisa y deja el máximo', (tester) async {
    final carrito = CartModel();
    await tester.pumpWidget(AppScope(
      carritoInicial: carrito,
      usuarioInicial: UserModel(),
      child: MaterialApp(home: ProductDetailScreen(product: hamburguesa)),
    ));
    await tester.pumpAndSettle();

    final lista = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(find.text('Adiciones'), 150, scrollable: lista);
    await tester.tap(find.text('Adiciones'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Tocineta'), 150, scrollable: lista);
    expect(find.textContaining('quedan 2'), findsOneWidget);

    // Se toca el número (0) de la tocineta y se escribe 5
    final fila = find.ancestor(of: find.text('Tocineta'), matching: find.byType(Row)).first;
    await tester.tap(find.descendant(of: fila, matching: find.text('0')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '5');
    await tester.tap(find.text('Listo'));
    await tester.pumpAndSettle();

    expect(find.text('No hay tanto de este insumo'), findsOneWidget);
    expect(find.text('Solo hay 2 de «Tocineta».'), findsOneWidget);
    await tester.tap(find.text('Entendido'));
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('Agregar ·'));
    await tester.pumpAndSettle();
    final linea = carrito.lineas.single;
    expect(linea.cantidadDe(tocineta), 2);
    expect(linea.precioUnitario, hamburguesa.price + tocineta.precio * 2);
  });

  test('el pedido lleva la cantidad de cada adición y la nota para cocina', () async {
    http.Request? enviado;
    Api.cliente = MockClient((request) async {
      enviado = request;
      return http.Response(
          jsonEncode({
            'ok': true,
            'data': {'id_pedido': 9, 'estado': 'Recibido', 'items': [], 'historial': [], 'creado_en': '2026-11-28T15:00:00Z'},
          }),
          201,
          headers: {'content-type': 'application/json; charset=utf-8'});
    });
    addTearDown(() => Api.cliente = http.Client());

    final carrito = CartModel()
      ..agregar(
        product: hamburguesa,
        adiciones: {tocineta},
        cantidades: {tocineta.id: 2},
        nota: 'Sin cebolla · bien asada',
      );
    await crearPedido(
      carrito: carrito, nombre: 'Ana', telefono: '3001234567',
      aDomicilio: false, direccion: '', pago: 'Efectivo',
    );

    final item = (jsonDecode(enviado!.body)['items'] as List).single as Map;
    expect(item['adiciones'], [
      {'nombre': 'Tocineta', 'cantidad': 2}
    ]);
    expect(item['nota'], 'Sin cebolla · bien asada');
  });
}
