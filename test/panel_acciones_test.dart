import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:parche_mini_burger/admin/data/admin_repository.dart';
import 'package:parche_mini_burger/admin/models/permisos.dart';
import 'package:parche_mini_burger/admin/widgets/registro_servidor.dart';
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

  test('un proveedor se desactiva y activa con su estado; eliminar es aparte (solo sin compras)', () async {
    final a = accionesPorModulo[ModuloAdmin.proveedores]!;
    expect(sePuedeAnular(proveedor, a), isTrue);
    expect(verboAnular(a), 'Desactivar');
    expect(a.eliminar, isTrue);
    await cambiarEstado(a, proveedor, activar: false);
    expect(peticiones.single.method, 'PATCH');
    expect(jsonDecode(peticiones.single.body), {'estado': 'INACTIVO'});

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
    // Con ficha, el precio va arriba junto al costo y la ganancia
    expect(filas.containsKey('Precio'), isFalse);
    expect(detalleRegistro(ModuloAdmin.productos, producto).precio, 13000);
    expect(filas['Categoría'], 'Hamburguesas');
    // El estado va en el encabezado y la ficha en su propia sección
    expect(filas.containsKey('Estado'), isFalse);
    expect(filas.containsKey('Ficha técnica'), isFalse);
    expect(filas.containsKey('Imagenes'), isFalse);
    expect(detalleRegistro(ModuloAdmin.productos, producto).imagen, endsWith('/api/imagenes/1'));
  });

  test('la ficha técnica trae costos por insumo (con unidades y paquetes) y los pasos', () {
    final producto = AdminRegistro(id: 'pro-9', titulo: 'Mini', detalle: '', estado: 'Activo', datos: {
      'precio': 13000,
      'ficha': {
        'version': 'v1.1',
        'preparacion': '["Calentar la plancha.","Asar la carne."]',
        'ingredientes': [
          {'insumo': 'Carne', 'cantidad': 100, 'medida': 'g'},
          {'insumo': 'Huevos', 'cantidad': 2, 'medida': 'und'},
          {'insumo': 'Sal', 'cantidad': 1, 'medida': 'cucharada'},
        ],
      },
    });
    final insumos = [
      AdminRegistro(id: 'a', titulo: 'Carne', detalle: '', estado: '', datos: {'nombre': 'Carne', 'medida': 'kg', 'costo': 20000}),
      AdminRegistro(id: 'b', titulo: 'Huevos', detalle: '', estado: '', datos: {
        'nombre': 'Huevos', 'medida': 'paq', 'costo': 15000, 'unidades_paquete': 30, 'contenido_unidad': 'und'}),
      AdminRegistro(id: 'c', titulo: 'Sal', detalle: '', estado: '', datos: {'nombre': 'Sal', 'medida': 'kg', 'costo': 3000}),
    ];
    final ficha = fichaDe(producto, insumos)!;
    expect(ficha.version, 'v1.1');
    expect(ficha.pasos, ['Calentar la plancha.', 'Asar la carne.']);
    expect(ficha.ingredientes[0].costo, 2000); // 100 g de algo a $20.000 el kg
    expect(ficha.ingredientes[1].costo, 1000); // 2 de un paquete de 30 a $15.000
    expect(ficha.ingredientes[2].costo, isNull); // una cucharada no se convierte a kg
    expect(ficha.costoTotal, 3000);
    expect(ficha.faltanCostos, isTrue);
    // Los pasos viejos venían numerados en un texto
    expect(pasosDePreparacion('1. se mezcla\n2.se licúa'), ['se mezcla', 'se licúa']);
  });

  test('las ventas, devoluciones y órdenes muestran sus productos y campos bien puestos', () {
    final venta = AdminRegistro(id: 'v', titulo: '', detalle: '', estado: 'Activa', datos: {
      'fila': ['VTA-1', 'Admin', 'Ana', '2026-11-26', 'Domicilio', 'Efectivo', 30500, 30500, '', 'PED-0051', 'Entregado',
        '[{"product":"Mini","quantity":2,"unitPrice":13000,"sauces":["BBQ"]},{"product":"Huevo","quantity":1,"unitPrice":4500,"parentId":"x"}]'],
    });
    final d = detalleRegistro(ModuloAdmin.ventas, venta);
    expect(d.lineas.map((l) => (l.nombre, l.cantidad, l.valor, l.adicion)).toList(),
        [('Mini', '2 ×', 26000, false), ('Huevo', '1 ×', 4500, true)]);
    expect(d.lineas.first.nota, 'Salsas: BBQ');
    expect(d.totalLineas, isNull); // el total de la venta (con domicilio) está en Valores
    final campos = {for (final c in d.campos) c.etiqueta: c.valor};
    expect(campos['Total'], '\$30.500');
    expect(campos['Estado del pedido'], 'Entregado');

    final devolucion = AdminRegistro(id: 'd', titulo: '', detalle: '', estado: 'Activa', datos: {
      'fila': ['DEV-1', 'VTA-1', 'Ana', 'No le gustó', 'Reembolso', '2026-11-20', '[]'],
    });
    final c = {for (final x in detalleRegistro(ModuloAdmin.devoluciones, devolucion).campos) x.etiqueta: x.valor};
    expect(c['Tipo'], 'Reembolso');
    expect(c['Motivo'], 'No le gustó');
  });

  test('lo largo (ficha técnica, muchas líneas) va en página aparte; lo corto en la hoja', () {
    final conFicha = AdminRegistro(id: 'i', titulo: 'Salsa', detalle: '', estado: 'Disponible', datos: {
      'stock': 10, 'medida': 'ml',
      'ficha': {'preparacion': 'Mezclar', 'ingredientes': [{'insumo': 'Aceite', 'cantidad': 5, 'medida': 'ml'}]},
    });
    final corto = AdminRegistro(id: 'c', titulo: 'Bebidas', detalle: '', estado: 'Activa', datos: {'descripcion': 'Frías'});
    expect(esDetalleLargo(detalleRegistro(ModuloAdmin.inventario, conFicha)), isTrue);
    expect(esDetalleLargo(detalleRegistro(ModuloAdmin.categorias, corto)), isFalse);
  });
}
