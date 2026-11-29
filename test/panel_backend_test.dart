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

/// El panel de la app muestra los datos reales de cada módulo (solo consulta).
void main() {
  setUp(() {
    Api.cliente = MockClient((request) async {
      final ruta = request.url.path.replaceFirst('/api', '');
      Object? data = switch (ruta) {
        '/insumos' => [
            {'id_insumo_producto': 1, 'nombre': 'Pan de hamburguesa', 'medida': 'und', 'stock': 4, 'minimo': 6, 'estado': 'ACTIVO'},
            {'id_insumo_producto': 2, 'nombre': 'Queso', 'medida': 'kg', 'stock': 0, 'minimo': 1, 'estado': 'ACTIVO'},
          ],
        '/productos' => [
            {
              'id_insumo_producto': 9, 'nombre': 'Hamburguesa Mini', 'precio': 13000, 'estado': 'ACTIVO',
              'nombre_categoria': 'Hamburguesas',
              'ficha': {'ingredientes': [{'insumo': 'Pan de hamburguesa', 'cantidad': 1, 'medida': 'und'}]},
            },
          ],
        '/ventas' => [
            {'id': 35, 'datos_panel': jsonEncode(['VEN-0035', 'Ana', 'Carlos', '2026-11-27', '', '', '', 45000, 'Activa'])},
          ],
        _ => [],
      };
      // Un rol sin permiso para usuarios: el backend responde 403
      if (ruta == '/usuarios') {
        return http.Response(jsonEncode({'ok': false, 'mensaje': 'Sin permiso'}), 403,
            headers: {'content-type': 'application/json; charset=utf-8'});
      }
      return http.Response(jsonEncode({'ok': true, 'data': data}), 200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    });
  });
  tearDown(() => Api.cliente = http.Client());

  test('convierte cada lista del backend en registros del panel', () async {
    final datos = await cargarModulosDelBackend();

    final insumos = datos[ModuloAdmin.inventario]!;
    expect(insumos.map((r) => r.estado), ['Stock bajo', 'Agotado']);
    expect(insumos.first.detalle, 'Stock: 4 und · Mínimo: 6');

    expect(datos[ModuloAdmin.productos]!.single.detalle, 'Hamburguesas · \$13.000');
    expect(datos[ModuloAdmin.fichasTecnicas]!.single.detalle, 'Pan de hamburguesa 1 und');

    final venta = datos[ModuloAdmin.ventas]!.single;
    expect(venta.titulo, 'VEN-0035 · Carlos');
    expect(venta.valor, 45000);

    // Sin permiso: el módulo queda vacío, no se cae la carga de los demás
    expect(datos[ModuloAdmin.usuarios], isEmpty);
  });

  testWidgets('con datos reales el módulo es de consulta: sin «Nuevo» ni acciones', (tester) async {
    final repo = AdminRepository();
    expect(repo.registros(ModuloAdmin.inventario), isNotEmpty); // los de ejemplo

    repo.reemplazarConServidor(await tester.runAsync(cargarModulosDelBackend) ?? {});
    await tester.pumpWidget(AppScope(
      adminInicial: repo,
      usuarioInicial: UserModel(rol: Rol.administrador),
      child: const MaterialApp(home: Scaffold(body: AdminModuleScreen(modulo: ModuloAdmin.inventario))),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Pan de hamburguesa'), findsOneWidget);
    expect(find.textContaining('datos reales'), findsOneWidget);
    expect(find.text('Nuevo'), findsNothing);
  });
}
