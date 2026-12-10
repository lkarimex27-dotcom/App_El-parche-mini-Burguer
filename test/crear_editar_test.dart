import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:parche_mini_burger/admin/data/admin_repository.dart';
import 'package:parche_mini_burger/admin/models/permisos.dart';
import 'package:parche_mini_burger/admin/screens/admin_module_screen.dart';
import 'package:parche_mini_burger/models/rol.dart';
import 'package:parche_mini_burger/services/admin_api.dart';
import 'package:parche_mini_burger/services/api.dart';
import 'package:parche_mini_burger/state/app_scope.dart';
import 'package:parche_mini_burger/state/user_model.dart';

/// Alcance de la móvil: los proveedores se crean y editan; insumos, categorías y
/// clientes solo se consultan.
void main() {
  late List<http.Request> enviadas;

  setUp(() {
    enviadas = [];
    Api.cliente = MockClient((request) async {
      final ruta = request.url.path.replaceFirst('/api', '');
      if (request.method != 'GET') enviadas.add(request);
      Object? data = switch (ruta) {
        '/proveedores' when request.method == 'GET' => [
            {'id_proveedor': 1, 'nombre': 'Carnes del Valle', 'telefono': '3001112233', 'estado': 'ACTIVO'},
          ],
        '/productos-no-conformes' when request.method == 'GET' => [
            {'id': 3, 'datos_panel': ['PNC-0003', 'Hamburguesa Sencilla', '', 2, 'Pan quemado', '2026-11-29', '', 'und', 'Pendiente']},
          ],
        '/categorias-insumos' when request.method == 'GET' => [
            {'id_categoria': 4, 'nombre_categoria': 'Panadería', 'descripcion': 'Panes y bases', 'estado': 'ACTIVO'},
          ],
        '/insumos' when request.method == 'GET' => [
            {'id_insumo_producto': 7, 'nombre': 'Pan', 'medida': 'und', 'stock': 40, 'minimo': 6, 'estado': 'ACTIVO'},
          ],
        _ => request.method == 'GET' ? [] : {'id_proveedor': 2},
      };
      return http.Response(jsonEncode({'ok': true, 'data': data}), request.method == 'POST' ? 201 : 200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    });
  });
  tearDown(() => Api.cliente = http.Client());

  Future<void> abrir(WidgetTester tester, ModuloAdmin modulo) async {
    final repo = AdminRepository();
    repo.reemplazarConServidor(await tester.runAsync(cargarModulosDelBackend) ?? {});
    final admin = UserModel(rol: Rol.administrador)..rolesBackend = const ['ADMINISTRADOR'];
    await tester.pumpWidget(AppScope(
      adminInicial: repo,
      usuarioInicial: admin,
      child: MaterialApp(home: Scaffold(body: AdminModuleScreen(modulo: modulo))),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('el admin crea un proveedor activo', (tester) async {
    await abrir(tester, ModuloAdmin.proveedores);

    await tester.tap(find.text('Nuevo'));
    await tester.pump();
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Nombre *'), 'Lácteos La Vaca');
    await tester.enterText(find.widgetWithText(TextField, 'Teléfono'), '3004445566');
    await tester.tap(find.text('Crear'));
    await tester.pumpAndSettle();

    final post = enviadas.singleWhere((r) => r.method == 'POST');
    expect(post.url.path, '/api/proveedores');
    expect(jsonDecode(post.body), {'estado': 'ACTIVO', 'nombre': 'Lácteos La Vaca', 'telefono': '3004445566'});
  });

  testWidgets('sin lo obligatorio no se crea y avisa qué falta', (tester) async {
    await abrir(tester, ModuloAdmin.proveedores);
    await tester.tap(find.text('Nuevo'));
    await tester.pump();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Crear'));
    await tester.pumpAndSettle();

    expect(find.text('Falta: nombre.'), findsOneWidget);
    expect(enviadas, isEmpty);
  });

  testWidgets('Editar dentro del detalle abre el formulario y guarda solo lo cambiado', (tester) async {
    await abrir(tester, ModuloAdmin.proveedores);

    await tester.tap(find.text('Ver'));
    await tester.pumpAndSettle();
    final editar = find.widgetWithText(OutlinedButton, 'Editar');
    await tester.ensureVisible(editar);
    await tester.tap(editar);
    await tester.pumpAndSettle();
    expect(find.text('Editar proveedores'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, 'Teléfono'), '3009998877');
    await tester.tap(find.text('Guardar cambios'));
    await tester.pumpAndSettle();
    final patch = enviadas.singleWhere((r) => r.method == 'PATCH');
    expect(patch.url.path, '/api/proveedores/1');
    expect(jsonDecode(patch.body), {'telefono': '3009998877'});
  });

  testWidgets('los insumos solo se consultan: sin Nuevo, Editar ni Eliminar', (tester) async {
    await abrir(tester, ModuloAdmin.inventario);
    expect(find.text('Pan'), findsOneWidget);
    expect(find.text('Ver'), findsOneWidget);
    expect(find.text('Nuevo'), findsNothing);
    expect(find.text('Editar'), findsNothing);
    expect(find.text('Eliminar'), findsNothing);
  });

  testWidgets('producto no conforme es un módulo que solo se consulta', (tester) async {
    await abrir(tester, ModuloAdmin.noConformes);
    expect(find.text('PNC-0003 · Hamburguesa Sencilla'), findsOneWidget);
    expect(find.textContaining('Pan quemado'), findsOneWidget);
    expect(find.text('Nuevo'), findsNothing);
    expect(find.text('Editar'), findsNothing);
    expect(find.text('Eliminar'), findsNothing);
  });

  testWidgets('las categorías de insumos solo se consultan', (tester) async {
    await abrir(tester, ModuloAdmin.categoriasInsumos);
    expect(find.text('Panadería'), findsOneWidget);
    expect(find.text('Nuevo'), findsNothing);
    expect(find.text('Editar'), findsNothing);
  });
}
