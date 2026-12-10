import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:parche_mini_burger/models/documento.dart';
import 'package:parche_mini_burger/screens/profile_data_screen.dart';
import 'package:parche_mini_burger/services/api.dart';
import 'package:parche_mini_burger/state/app_scope.dart';
import 'package:parche_mini_burger/state/user_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// "Mis datos" con sesión guarda en el servidor (PATCH /auth/me) y solo
/// cambia los datos en la app si el servidor los aceptó.
void main() {
  late List<http.Request> enviadas;
  late int status;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Api.guardarToken('token-de-prueba');
    enviadas = [];
    status = 200;
    Api.cliente = MockClient((r) async {
      enviadas.add(r);
      final body = status == 200 ? {'ok': true, 'data': {}} : {'ok': false, 'mensaje': 'El documento debe tener entre 6 y 10 caracteres'};
      return http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json; charset=utf-8'});
    });
  });
  tearDown(() async {
    Api.cliente = http.Client();
    await Api.guardarToken(null);
  });

  Future<UserModel> abrir(WidgetTester tester) async {
    final usuario = UserModel(nombre: 'Camila Ruiz', email: 'camila@correo.com', telefono: '3001234567', tipoDocumento: 'C.C.', documento: '1234567');
    await tester.pumpWidget(AppScope(
      usuarioInicial: usuario,
      child: MaterialApp(home: Builder(builder: (c) => Scaffold(body: TextButton(
        onPressed: () => Navigator.of(c).push(MaterialPageRoute(builder: (_) => const ProfileDataScreen())),
        child: const Text('abrir'),
      )))),
    ));
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    return usuario;
  }

  testWidgets('guarda nombre y teléfono en el servidor, sin el correo', (tester) async {
    final usuario = await abrir(tester);
    await tester.enterText(find.widgetWithText(TextFormField, '3001234567'), '3109876543');
    await tester.tap(find.text('Guardar cambios'));
    await tester.pumpAndSettle();

    final patch = enviadas.single;
    expect(patch.method, 'PATCH');
    expect(patch.url.path, endsWith('/auth/me'));
    expect(jsonDecode(patch.body), {'nombre': 'Camila Ruiz', 'tipo_documento': tipoDocumentoParaBackend('C.C.'), 'documento': '1234567', 'telefono': '3109876543'});
    expect(usuario.telefono, '3109876543');
    expect(find.text('Mis datos'), findsNothing);
  });

  testWidgets('si el servidor lo rechaza no cambia nada y muestra el motivo', (tester) async {
    status = 400;
    final usuario = await abrir(tester);
    await tester.enterText(find.widgetWithText(TextFormField, '3001234567'), '3109876543');
    await tester.tap(find.text('Guardar cambios'));
    await tester.pumpAndSettle();

    expect(find.textContaining('El documento debe tener entre 6 y 10'), findsOneWidget);
    expect(usuario.telefono, '3001234567');
    expect(find.text('Mis datos'), findsOneWidget);
  });
}
