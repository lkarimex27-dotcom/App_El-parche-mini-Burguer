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

/// Crear en los módulos pequeños y editar desde el detalle (el ojo).
void main() {
  late List<http.Request> enviadas;

  setUp(() {
    enviadas = [];
    Api.cliente = MockClient((request) async {
      final ruta = request.url.path.replaceFirst('/api', '');
      if (request.method != 'GET') enviadas.add(request);
      Object? data = switch (ruta) {
        '/insumos' when request.method == 'GET' => [
            {'id_insumo_producto': 1, 'nombre': 'Pan de hamburguesa', 'medida': 'und', 'stock': 40, 'minimo': 6,
              'estado': 'ACTIVO'},
          ],
        '/categorias-insumos' => [
            {'id_categoria': 3, 'nombre_categoria': 'Panadería', 'estado': 'ACTIVO'},
            {'id_categoria': 4, 'nombre_categoria': 'Vieja', 'estado': 'INACTIVO'},
          ],
        _ => request.method == 'GET' ? [] : {'id_insumo_producto': 2},
      };
      return http.Response(jsonEncode({'ok': true, 'data': data}), request.method == 'POST' ? 201 : 200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    });
  });
  tearDown(() => Api.cliente = http.Client());

  Future<void> abrirInventario(WidgetTester tester) async {
    final repo = AdminRepository();
    repo.reemplazarConServidor(await tester.runAsync(cargarModulosDelBackend) ?? {});
    final admin = UserModel(rol: Rol.administrador)..rolesBackend = const ['ADMINISTRADOR'];
    await tester.pumpWidget(AppScope(
      adminInicial: repo,
      usuarioInicial: admin,
      child: const MaterialApp(home: Scaffold(body: AdminModuleScreen(modulo: ModuloAdmin.inventario))),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('el admin crea un insumo con lo mismo que manda la web (stock y costo en 0)', (tester) async {
    await abrirInventario(tester);

    await tester.tap(find.text('Nuevo'));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text('Nuevo en inventario'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, 'Nombre *'), 'Harina');
    await tester.tap(find.widgetWithText(DropdownButtonFormField<String>, 'Categoría *'));
    await tester.pumpAndSettle();
    expect(find.text('Vieja'), findsNothing); // las inactivas no salen
    await tester.tap(find.text('Panadería').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(DropdownButtonFormField<String>, 'Medida *'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('g').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Stock mínimo'), '500');

    await tester.tap(find.text('Crear'));
    await tester.pump();
    await tester.pumpAndSettle();

    final post = enviadas.singleWhere((r) => r.method == 'POST');
    expect(post.url.path, '/api/insumos');
    expect(jsonDecode(post.body), {
      'costo': 0, 'stock': 0, 'tiene_ficha_tecnica': false, 'estado': 'ACTIVO',
      'nombre': 'Harina', 'id_categoria': 3, 'medida': 'g', 'minimo': 500,
    });
  });

  testWidgets('sin lo obligatorio no se crea y avisa qué falta', (tester) async {
    await abrirInventario(tester);
    await tester.tap(find.text('Nuevo'));
    await tester.pump();
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Nombre *'), 'Harina');
    await tester.tap(find.text('Crear'));
    await tester.pumpAndSettle();

    expect(find.text('Falta: categoría.'), findsOneWidget);
    expect(enviadas, isEmpty);
  });

  testWidgets('Editar dentro del detalle abre el formulario (antes no hacía nada)', (tester) async {
    await abrirInventario(tester);

    await tester.tap(find.text('Ver'));
    await tester.pumpAndSettle();
    final editar = find.widgetWithText(OutlinedButton, 'Editar');
    await tester.ensureVisible(editar);
    await tester.tap(editar);
    await tester.pumpAndSettle();

    expect(find.text('Editar inventario'), findsOneWidget);

    // Guardar ya no revienta al cerrar la hoja y manda solo lo cambiado
    await tester.enterText(find.widgetWithText(TextField, 'Nombre *'), 'Pan brioche');
    await tester.tap(find.text('Guardar cambios'));
    await tester.pumpAndSettle();
    final patch = enviadas.singleWhere((r) => r.method == 'PATCH');
    expect(patch.url.path, '/api/insumos/1');
    expect(jsonDecode(patch.body), {'nombre': 'Pan brioche'});
  });
}
