import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:parche_mini_burger/admin/data/admin_repository.dart';
import 'package:parche_mini_burger/admin/models/permisos.dart';
import 'package:parche_mini_burger/services/admin_acciones.dart';
import 'package:parche_mini_burger/services/api.dart';

/// Ver, editar, anular y eliminar desde la app van a las mismas rutas del
/// backend que usa el panel web (que aplica las reglas del negocio).
void main() {
  late List<http.Request> peticiones;
  late http.Response Function(http.Request) responder;

  setUp(() {
    peticiones = [];
    responder = (_) => http.Response(jsonEncode({'ok': true, 'data': {}}), 200,
        headers: {'content-type': 'application/json; charset=utf-8'});
    Api.cliente = MockClient((r) async {
      peticiones.add(r);
      return responder(r);
    });
  });
  tearDown(() => Api.cliente = http.Client());

  final proveedor = AdminRegistro(
    id: 'prov-18', titulo: 'PepsiCo', detalle: '', estado: 'Activo', idBackend: 18,
    datos: {'id_proveedor': 18, 'nombre': 'PepsiCo', 'telefono': '601 423 2480', 'estado': 'ACTIVO', 'nit': '890.920.904-0'},
  );

  test('editar manda solo lo que cambió (PATCH)', () async {
    final a = accionesPorModulo[ModuloAdmin.proveedores]!;
    await guardarEdicion(a, proveedor, {
      for (final c in a.campos) c.clave: valorActual(proveedor, c),
      'telefono': '601 000 0000',
    });
    expect(peticiones.single.method, 'PATCH');
    expect(peticiones.single.url.path, '/api/proveedores/18');
    expect(jsonDecode(peticiones.single.body), {'telefono': '601 000 0000'});
  });

  test('anular un proveedor lo desactiva (sus compras se conservan) y se puede reactivar', () async {
    final a = accionesPorModulo[ModuloAdmin.proveedores]!;
    expect(sePuedeAnular(proveedor, a), isTrue);
    expect(a.eliminar, isFalse);
    await cambiarEstado(a, proveedor, activar: false);
    expect(peticiones.single.method, 'DELETE');

    final inactivo = AdminRegistro(
        id: 'x', titulo: 'PepsiCo', detalle: '', estado: 'Inactivo', idBackend: 18, datos: {'estado': 'INACTIVO'});
    expect(sePuedeReactivar(inactivo, a), isTrue);
    await cambiarEstado(a, inactivo, activar: true);
    expect(jsonDecode(peticiones.last.body), {'estado': 'ACTIVO'});
  });

  test('anular una venta cambia su fila con el estado y el motivo, como la web', () async {
    final fila = ['VEN-0035', 'Ana', 'Carlos', '2026-11-27', '', '', 40000, 45000, 'Activa'];
    final venta = AdminRegistro(id: 'ven-35', titulo: 'VEN-0035', detalle: '', estado: 'Activa', idBackend: 35, datos: {'fila': fila});
    await cambiarEstado(accionesPorModulo[ModuloAdmin.ventas]!, venta, activar: false, motivo: 'Cliente canceló');

    expect(peticiones.single.method, 'PUT');
    expect(peticiones.single.url.path, '/api/ventas/35');
    final enviada = (jsonDecode(peticiones.single.body) as Map)['datos_panel'] as List;
    expect(enviada[8], 'Anulada');
    expect(enviada[14], 'Cliente canceló');
  });

  test('anular una compra pide su motivo', () async {
    final compra = AdminRegistro(id: 'com-40', titulo: 'Compra', detalle: '', estado: 'Registrada', idBackend: 40);
    await cambiarEstado(accionesPorModulo[ModuloAdmin.compras]!, compra, activar: false, motivo: 'Llegó dañada');
    expect(peticiones.single.url.path, '/api/compras/40/estado');
    expect(jsonDecode(peticiones.single.body), {'estado': 'ANULADA', 'motivo': 'Llegó dañada'});
  });

  test('si el backend no deja eliminar, llega su motivo', () async {
    responder = (_) => http.Response(
        jsonEncode({'ok': false, 'mensaje': 'No se puede eliminar: tiene ventas.'}), 409,
        headers: {'content-type': 'application/json; charset=utf-8'});
    final producto = AdminRegistro(id: 'pro-9', titulo: 'Mini', detalle: '', estado: 'Activo', idBackend: 9);
    await expectLater(
      eliminarRegistro(accionesPorModulo[ModuloAdmin.productos]!, producto),
      throwsA(isA<ApiError>().having((e) => e.mensaje, 'mensaje', 'No se puede eliminar: tiene ventas.')),
    );
    expect(peticiones.single.method, 'DELETE');
    expect(peticiones.single.url.path, '/api/productos/9');
  });

  test('el ojo muestra todo el registro con nombres claros y en pesos', () {
    final producto = AdminRegistro(id: 'pro-9', titulo: 'Mini', detalle: '', estado: 'Activo', idBackend: 9, datos: {
      'id_insumo_producto': 9, 'nombre': 'Hamburguesa Mini', 'precio': 13000, 'estado': 'ACTIVO',
      'nombre_categoria': 'Hamburguesas', 'imagenes': ['/imagenes/1'],
      'ficha': {'ingredientes': [{'insumo': 'Pan', 'cantidad': 1, 'medida': 'und'}]},
    });
    final filas = {for (final (k, v) in detalleDe(ModuloAdmin.productos, producto)) k: v};
    expect(filas['Nombre'], 'Hamburguesa Mini');
    expect(filas['Precio'], '\$13.000');
    expect(filas['Categoría'], 'Hamburguesas');
    expect(filas['Estado'], 'Activo');
    expect(filas['Ficha técnica'], 'Pan 1 und');
    expect(filas.containsKey('Imagenes'), isFalse);
  });
}
