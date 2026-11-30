import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:parche_mini_burger/admin/widgets/detalle_servidor.dart';
import 'package:parche_mini_burger/services/api.dart';

/// Las versiones anteriores de la ficha se piden al servidor y cada una se
/// abre para ver sus insumos y su preparación.
void main() {
  tearDown(() => Api.cliente = http.Client());

  Future<void> abrir(WidgetTester tester, Object data) async {
    Api.cliente = MockClient((r) async {
      expect(r.url.path, endsWith('/productos/5/ficha/versiones'));
      return http.Response(jsonEncode({'ok': true, 'data': data}), 200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    });
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: VersionesFicha(ruta: '/productos/5/ficha/versiones')))));
    await tester.pumpAndSettle();
  }

  testWidgets('lista las versiones y muestra sus insumos al abrirlas', (tester) async {
    await abrir(tester, [
      {
        'numero_version': 2,
        'estado': 'INACTIVA',
        'fecha': '2026-11-20T15:00:00Z',
        'contenido': {
          'version': 'v2',
          'preparacion': 'Asar la carne 4 minutos por lado',
          'ingredientes': [
            {'insumo': 'Pan', 'cantidad': 1.0, 'medida': 'und'},
            {'insumo': 'Carne', 'cantidad': 120.5, 'medida': 'g'},
          ],
        },
      },
      {'numero_version': 1, 'estado': 'INACTIVA', 'fecha': '2026-10-01T15:00:00Z', 'contenido': {}},
    ]);
    expect(find.text('Versión v2'), findsOneWidget);
    expect(find.text('Versión 1'), findsOneWidget);

    await tester.tap(find.text('Versión v2'));
    await tester.pumpAndSettle();
    expect(find.text('• Pan: 1 und'), findsOneWidget);
    expect(find.text('• Carne: 120.5 g'), findsOneWidget);
    expect(find.text('Asar la carne 4 minutos por lado'), findsOneWidget);
  });

  testWidgets('sin versiones anteriores lo dice', (tester) async {
    await abrir(tester, []);
    expect(find.textContaining('primera versión'), findsOneWidget);
  });
}
