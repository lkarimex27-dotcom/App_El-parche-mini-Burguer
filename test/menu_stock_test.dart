import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:parche_mini_burger/models/product.dart';
import 'package:parche_mini_burger/services/api.dart';
import 'package:parche_mini_burger/services/menu_api.dart';

/// El menú del cliente es solo lo que manda /catalogo (el backend quita los
/// productos con algún insumo que no alcanza). Las pruebas van en orden.
void main() {
  late List<Map<String, dynamic>>? catalogo;
  setUp(() {
    Api.cliente = MockClient((r) async {
      final ruta = r.url.path.replaceFirst('/api', '');
      if (ruta == '/catalogo' && catalogo == null) return http.Response('caído', 503);
      final data = ruta == '/catalogo' ? catalogo : <Object>[];
      return http.Response(jsonEncode({'ok': true, 'data': data}), 200, headers: {'content-type': 'application/json'});
    });
  });
  tearDown(() => Api.cliente = http.Client());

  Map<String, dynamic> producto(int id, String nombre) =>
      {'id': id, 'nombre': nombre, 'categoria': 'Hamburguesas', 'precio': 12000, 'imagenes': [], 'ingredientes': []};

  test('sin respuesta del servidor no se muestra el menú de respaldo', () async {
    expect(demoProducts, isNotEmpty); // el de respaldo
    catalogo = null;
    expect(await cargarMenuDelBackend(), isFalse);
    expect(demoProducts, isEmpty);
  });

  test('se muestra solo lo que manda el catálogo', () async {
    catalogo = [producto(1, 'Hamburguesa Sencilla'), producto(2, 'Hamburguesa Doble')];
    await cargarMenuDelBackend();
    expect(demoProducts.map((p) => p.name), ['Hamburguesa Sencilla', 'Hamburguesa Doble']);

    // Se acabó un insumo de la Doble: el servidor ya no la manda y desaparece al recargar
    catalogo = [producto(1, 'Hamburguesa Sencilla')];
    await cargarMenuDelBackend();
    expect(demoProducts.map((p) => p.name), ['Hamburguesa Sencilla']);
  });

  test('si el servidor falla después, queda el último menú que llegó', () async {
    catalogo = null;
    await cargarMenuDelBackend();
    expect(demoProducts.map((p) => p.name), ['Hamburguesa Sencilla']);
  });

  test('si todo está agotado el menú queda vacío', () async {
    catalogo = [];
    await cargarMenuDelBackend();
    expect(demoProducts, isEmpty);
  });
}
