import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:parche_mini_burger/screens/forgot_password_screen.dart';
import 'package:parche_mini_burger/screens/home_screen.dart';
import 'package:parche_mini_burger/services/api.dart';
import 'package:parche_mini_burger/state/app_scope.dart';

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

  testWidgets('recupera la contraseña con el código que manda el servidor',
      (tester) async {
    final enviadas = <String, Map>{};
    Api.cliente = MockClient((r) async {
      final ruta = r.url.path.replaceFirst('/api', '');
      final cuerpo = jsonDecode(r.body) as Map;
      enviadas[ruta] = cuerpo;
      http.Response json(int status, Object body) => http.Response(jsonEncode(body), status,
          headers: {'content-type': 'application/json; charset=utf-8'});
      return switch (ruta) {
        '/auth/recuperar' => http.Response('', 204),
        '/auth/recuperar/verificar' => cuerpo['codigo'] == '123456'
            ? json(200, {'ok': true, 'data': {'token': 'llave-de-un-solo-uso'}})
            : json(400, {'ok': false, 'mensaje': 'El código no es válido o ya venció'}),
        '/auth/restablecer' => json(200, {'ok': true, 'data': null}),
        _ => json(404, {'ok': false, 'mensaje': 'no'}),
      };
    });
    addTearDown(() => Api.cliente = http.Client());

    await tester.pumpWidget(const MaterialApp(home: ForgotPasswordScreen()));
    await tester.pump();

    // Paso 1: un correo mal escrito no se envía.
    await tester.enterText(find.byType(TextField).first, 'esto-no-es-correo');
    await tester.tap(find.text('Enviar código'));
    await tester.pump();
    expect(find.text('Escribe un correo válido'), findsOneWidget);
    expect(enviadas, isEmpty);

    await tester.enterText(find.byType(TextField).first, 'camila@correo.com');
    await tester.tap(find.text('Enviar código'));
    await tester.pumpAndSettle();
    expect(find.text('Revisa tu correo'), findsOneWidget);
    expect(enviadas['/auth/recuperar'], {'correo': 'camila@correo.com'});

    // Paso 2: el servidor rechaza un código equivocado y se muestra su mensaje.
    await tester.enterText(find.byType(TextField).first, '000000');
    await tester.tap(find.text('Verificar código'));
    await tester.pumpAndSettle();
    expect(find.text('El código no es válido o ya venció'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '123456');
    await tester.tap(find.text('Verificar código'));
    await tester.pumpAndSettle();
    expect(find.text('Crea tu contraseña nueva'), findsOneWidget);

    // Paso 3: las mismas reglas del backend, y que las dos coincidan.
    final campos = find.byType(TextField);
    await tester.enterText(campos.at(0), 'miclave123');
    await tester.enterText(campos.at(1), 'miclave123');
    await tester.tap(find.text('Guardar contraseña'));
    await tester.pump();
    expect(find.text('La contraseña debe incluir una mayúscula'), findsOneWidget);

    await tester.enterText(campos.at(0), 'MiClave123');
    await tester.enterText(campos.at(1), 'MiClave124');
    await tester.tap(find.text('Guardar contraseña'));
    await tester.pump();
    expect(find.text('Las dos contraseñas no son iguales'), findsOneWidget);
    expect(enviadas.containsKey('/auth/restablecer'), isFalse);

    await tester.enterText(campos.at(1), 'MiClave123');
    await tester.tap(find.text('Guardar contraseña'));
    await tester.pumpAndSettle();
    expect(enviadas['/auth/restablecer'],
        {'correo': 'camila@correo.com', 'token': 'llave-de-un-solo-uso', 'nueva': 'MiClave123'});
    expect(find.text('Crea tu contraseña nueva'), findsNothing);
  });

  testWidgets('el Inicio abre con la bienvenida antes de las categorías',
      (tester) async {
    await tester.pumpWidget(AppScope(
      child: MaterialApp(home: Scaffold(body: HomeScreen(onVerMenu: () {}))),
    ));
    await tester.pump();

    expect(find.textContaining('Te damos la bienvenida'), findsOneWidget);

    // La bienvenida va por encima de las categorías en la pantalla.
    final yBienvenida =
        tester.getTopLeft(find.textContaining('Te damos la bienvenida')).dy;
    final yCategorias = tester.getTopLeft(find.text('Categorías')).dy;
    expect(yBienvenida, lessThan(yCategorias));
  });
}
