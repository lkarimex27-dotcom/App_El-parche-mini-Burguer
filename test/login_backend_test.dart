import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:parche_mini_burger/admin/screens/admin_nav_screen.dart';
import 'package:parche_mini_burger/domiciliario/screens/domiciliario_nav_screen.dart';
import 'package:parche_mini_burger/empleado/screens/empleado_nav_screen.dart';
import 'package:parche_mini_burger/models/rol.dart';
import 'package:parche_mini_burger/screens/login_screen.dart';
import 'package:parche_mini_burger/screens/main_nav_screen.dart';
import 'package:parche_mini_burger/services/api.dart';
import 'package:parche_mini_burger/state/app_scope.dart';
import 'package:parche_mini_burger/state/user_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// El login va contra el backend (simulado aquí): él valida la clave y dice
/// el rol. Ya no hay claves de panel dentro de la app.
void main() {
  late List<http.Request> peticiones;

  /// Respuesta del backend al login: la cuenta con [roles], o 401.
  void backend({List<String>? roles, bool provisional = false}) {
    Api.cliente = MockClient((request) async {
      peticiones.add(request);
      // Lo demás que piden las pantallas al abrir (pedidos, barrios…): listas vacías
      if (!request.url.path.endsWith('/auth/login')) {
        return http.Response(jsonEncode({'ok': true, 'data': []}), 200,
            headers: {'content-type': 'application/json; charset=utf-8'});
      }
      if (roles == null) {
        return http.Response(
            jsonEncode({'ok': false, 'mensaje': 'Correo o contraseña incorrectos'}), 401,
            headers: {'content-type': 'application/json; charset=utf-8'});
      }
      return http.Response(
          jsonEncode({
            'ok': true,
            'data': {
              'token': 'token-de-prueba',
              'requiere_cambio_contrasena': provisional,
              'usuario': {
                'id_usuario': 7,
                'nombre': 'Ana Gómez',
                'correo': 'ana@parche.co',
                'telefono': '3001234567',
                'roles': roles,
                'direcciones': ['Calle 50 # 45-20, Bello'],
              },
              'permisos': [
                {'modulo': 'PEDIDOS', 'privilegios': ['VER', 'EDITAR']}
              ],
            },
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    });
  }

  setUp(() {
    peticiones = [];
    SharedPreferences.setMockInitialValues({});
    final v = TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher.views.first;
    v.physicalSize = const Size(420, 2200);
    v.devicePixelRatio = 1.0;
  });

  tearDown(() {
    final v = TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher.views.first;
    v.resetPhysicalSize();
    v.resetDevicePixelRatio();
    Api.cliente = http.Client();
  });

  Future<UserModel> entrar(WidgetTester tester, {String clave = 'Clave12345'}) async {
    final usuario = UserModel();
    await tester.pumpWidget(AppScope(
      usuarioInicial: usuario,
      child: const MaterialApp(home: LoginScreen()),
    ));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Ana@Parche.co');
    await tester.enterText(find.byType(TextFormField).at(1), clave);
    await tester.tap(find.text('Iniciar sesión'));
    await tester.pumpAndSettle();
    return usuario;
  }

  test('el rol sale de los roles del backend (el de más alcance manda)', () {
    expect(rolDesdeBackend(['CLIENTE']), Rol.cliente);
    expect(rolDesdeBackend(['DOMICILIARIO']), Rol.repartidor);
    expect(rolDesdeBackend(['EMPLEADO']), Rol.empleado);
    expect(rolDesdeBackend(['CLIENTE', 'ADMINISTRADOR']), Rol.administrador);
  });

  testWidgets('envía correo y clave al backend y guarda el token', (tester) async {
    backend(roles: ['CLIENTE']);
    final usuario = await entrar(tester);

    final login = peticiones.where((p) => p.url.path.endsWith('/auth/login')).single;
    final cuerpo = jsonDecode(login.body) as Map;
    expect(cuerpo, {'correo': 'ana@parche.co', 'contrasena': 'Clave12345'});
    expect(Api.tieneSesion, isTrue);
    expect(usuario.nombre, 'Ana Gómez');
    expect(usuario.direcciones.single.detalle, 'Calle 50 # 45-20, Bello');
    expect(usuario.puede('PEDIDOS', 'EDITAR'), isTrue);
    expect(usuario.puede('COMPRAS', 'VER'), isFalse);
    expect(find.byType(MainNavScreen), findsOneWidget);
  });

  testWidgets('un administrador entra a su panel', (tester) async {
    backend(roles: ['ADMINISTRADOR']);
    expect((await entrar(tester)).rol, Rol.administrador);
    expect(find.byType(AdminNavScreen), findsOneWidget);
  });

  testWidgets('un empleado entra a su panel', (tester) async {
    backend(roles: ['EMPLEADO']);
    await entrar(tester);
    expect(find.byType(EmpleadoNavScreen), findsOneWidget);
  });

  testWidgets('un domiciliario entra a sus entregas', (tester) async {
    backend(roles: ['DOMICILIARIO']);
    await entrar(tester);
    expect(find.byType(DomiciliarioNavScreen), findsOneWidget);
  });

  testWidgets('con la clave mala se queda en el login con el aviso del backend',
      (tester) async {
    backend();
    final usuario = await entrar(tester, clave: 'Mala12345');

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('Correo o contraseña incorrectos'), findsOneWidget);
    expect(usuario.email, isEmpty);
    expect(Api.tieneSesion, isFalse);
  });

  testWidgets('una contraseña provisional no abre sesión: se cambia en la web',
      (tester) async {
    backend(roles: ['EMPLEADO'], provisional: true);
    await entrar(tester);

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.textContaining('contraseña provisional'), findsOneWidget);
    expect(Api.tieneSesion, isFalse);
  });
}
