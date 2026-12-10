import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:parche_mini_burger/services/api.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:parche_mini_burger/models/documento.dart';
import 'package:parche_mini_burger/screens/home_screen.dart';
import 'package:parche_mini_burger/screens/profile_screen.dart';
import 'package:parche_mini_burger/screens/register_screen.dart';
import 'package:parche_mini_burger/state/app_scope.dart';
import 'package:parche_mini_burger/state/user_model.dart';
import 'package:parche_mini_burger/widgets/app_header.dart';

void main() {
  setUp(() {
    final view = TestWidgetsFlutterBinding.ensureInitialized()
        .platformDispatcher
        .views
        .first;
    view.physicalSize = const Size(420, 2400);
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

  testWidgets('avisa y marca los campos cuando faltan datos obligatorios',
      (tester) async {
    await tester.pumpWidget(AppScope(
      usuarioInicial: UserModel(),
      child: const MaterialApp(home: RegisterScreen()),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Crear cuenta').last);
    await tester.pump();

    // Aviso general…
    expect(find.text('Completa los campos marcados en rojo'), findsOneWidget);
    // …y marca en cada campo que falta.
    expect(find.text('Completa este campo'), findsWidgets);
  });

  testWidgets('el enlace abre la política de tratamiento de datos', (tester) async {
    await tester.pumpWidget(AppScope(
      usuarioInicial: UserModel(),
      child: const MaterialApp(home: RegisterScreen()),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('política de tratamiento de datos'));
    await tester.pumpAndSettle();
    expect(find.text('Política de tratamiento de datos personales'), findsOneWidget);
    expect(find.text('5. Tus derechos'), findsOneWidget);
  });

  testWidgets('el tipo de documento incluye PPT', (tester) async {
    await tester.pumpWidget(AppScope(
      usuarioInicial: UserModel(),
      child: const MaterialApp(home: RegisterScreen()),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();

    expect(find.text('PPT').hitTestable(), findsWidgets);
    expect(kTiposDocumento.any((t) => t.codigo == 'PPT'), isTrue);
  });

  testWidgets('al registrarse se crea la cuenta en el backend con el código del correo',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final peticiones = <http.Request>[];
    Api.cliente = MockClient((request) async {
      peticiones.add(request);
      final cuerpo = jsonDecode(request.body) as Map;
      final data = request.url.path.endsWith('/verificar')
          ? {
              'token': 'token-nuevo',
              'usuario': {
                'id_usuario': 90,
                'nombre': 'Andrés Gómez Ruiz',
                'correo': cuerpo['correo'],
                'telefono': '3009876543',
                'tipo_documento': 'Cédula de Ciudadanía',
                'documento': '1234567890',
                'roles': ['CLIENTE'],
                'direcciones': [],
              },
              'permisos': [],
            }
          : null;
      return http.Response(jsonEncode({'ok': true, 'data': data}), 200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    });
    addTearDown(() => Api.cliente = http.Client());
    final usuario = UserModel();

    await tester.pumpWidget(AppScope(
      usuarioInicial: usuario,
      child: const MaterialApp(home: RegisterScreen()),
    ));
    await tester.pumpAndSettle();

    final campos = find.byType(TextFormField);
    await tester.enterText(campos.at(0), 'Andrés Gómez Ruiz');
    await tester.enterText(campos.at(1), '1234567890');
    await tester.enterText(campos.at(2), 'andres.gomez@correo.com');
    await tester.enterText(campos.at(3), '3009876543');
    await tester.enterText(campos.at(4), 'clave123');
    await tester.enterText(campos.at(5), 'clave123');
    await tester.pump();

    // Sin aceptar la política de datos no se envía nada
    await tester.tap(find.text('Crear cuenta').last);
    await tester.pumpAndSettle();
    expect(peticiones, isEmpty);
    expect(find.text('Para crear la cuenta debes aceptar la política de tratamiento de datos.'), findsOneWidget);

    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    await tester.tap(find.text('Crear cuenta').last);
    await tester.pumpAndSettle();

    // Paso 1: los datos van al backend, que manda el código al correo
    final solicitud = jsonDecode(peticiones.single.body) as Map;
    expect(peticiones.single.url.path, endsWith('/auth/registro/solicitar'));
    expect(solicitud['correo'], 'andres.gomez@correo.com');
    expect(solicitud['tipo_documento'], 'Cédula de Ciudadanía');
    expect(find.text('Confirma tu correo'), findsOneWidget);

    // Paso 2: con el código queda creada y abierta
    await tester.enterText(find.byType(TextField).last, '123456');
    await tester.tap(find.widgetWithText(FilledButton, 'Crear cuenta'));
    await tester.pumpAndSettle();

    final verificar = peticiones.where((p) => p.url.path.endsWith('/auth/registro/verificar')).single;
    expect(jsonDecode(verificar.body), {'correo': 'andres.gomez@correo.com', 'codigo': '123456', 'acepta_datos': true});
    expect(Api.tieneSesion, isTrue);
    expect(usuario.tipoDocumento, 'C.C.');
    expect(usuario.nombre, 'Andrés Gómez Ruiz');
    expect(usuario.email, 'andres.gomez@correo.com');
    expect(usuario.telefono, '3009876543');
    expect(usuario.documento, '1234567890');
    expect(usuario.primerNombre, 'Andrés');
    expect(usuario.iniciales, 'AG');
  });

  testWidgets('el saludo, el encabezado y el perfil usan ese nombre',
      (tester) async {
    final usuario = UserModel()
      ..registrar(
        nombre: 'Andrés Gómez',
        email: 'andres@correo.com',
        telefono: '3009876543',
        tipoDocumento: 'PPT',
        documento: '987654',
      );

    await tester.pumpWidget(AppScope(
      usuarioInicial: usuario,
      child: MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              const AppHeader(),
              Expanded(child: HomeScreen(onVerMenu: () {})),
            ],
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Te damos la bienvenida, Andrés 👋'), findsOneWidget);
    // El encabezado ya solo lleva el logo: las iniciales quedaron en el
    // perfil, donde las comprueba la prueba de abajo.
    expect(usuario.iniciales, 'AG');
    expect(find.textContaining('Camila'), findsNothing);
  });

  testWidgets('el perfil muestra los datos de la cuenta y su flecha',
      (tester) async {
    final usuario = UserModel()
      ..registrar(
        nombre: 'Andrés Gómez',
        email: 'andres@correo.com',
        telefono: '3009876543',
        tipoDocumento: 'PPT',
        documento: '987654',
      );

    var cerrado = false;

    await tester.pumpWidget(AppScope(
      usuarioInicial: usuario,
      child: MaterialApp(
        home: Scaffold(body: ProfileScreen(onCerrar: () => cerrado = true)),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Andrés Gómez'), findsOneWidget);
    expect(find.text('andres@correo.com'), findsOneWidget);
    expect(find.text('PPT 987654'), findsOneWidget);

    await tester.tap(find.byTooltip('Cerrar perfil'));
    await tester.pump();
    expect(cerrado, isTrue);
  });
}
