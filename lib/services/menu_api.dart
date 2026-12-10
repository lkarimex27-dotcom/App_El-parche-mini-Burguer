import 'dart:async';

import 'package:flutter/material.dart';

import '../models/extras.dart';
import '../models/product.dart';
import 'api.dart';

/// Ya llegó el catálogo del servidor al menos una vez.
bool _menuDelServidor = false;

/// Carga el menú del backend (GET /catalogo): el mismo que ve la web, con
/// sus precios. El backend quita lo inactivo y los productos con algún
/// insumo que no alcanza, así que un producto sin stock deja de aparecer.
/// Si el servidor no responde se queda el último menú que llegó; si nunca
/// llegó, el menú queda vacío (el de respaldo no sabe qué tiene stock).
Future<bool> cargarMenuDelBackend() async {
  final List<Map<String, dynamic>> datos;
  try {
    datos = await Api.lista('/catalogo');
  } on ApiError {
    if (!_menuDelServidor) vaciarMenu();
    return false;
  }

  final productos = <Product>[];
  final salsas = <Extra>[];
  final adiciones = <Extra>[];
  for (final item in datos) {
    final nombre = (item['nombre'] ?? '').toString().trim();
    final categoria = (item['categoria'] ?? '').toString().trim();
    final precio = (item['precio'] as num?)?.round() ?? 0;
    if (nombre.isEmpty) continue;
    switch (categoria) {
      case 'Salsas':
        salsas.add(Extra('s_${item['id']}', nombre));
      case 'Adiciones':
        adiciones.add(Extra('a_${item['id']}', nombre, precio: precio));
      default:
        productos.add(_producto(item, nombre, categoria, precio));
    }
  }
  _menuDelServidor = true;
  if (productos.isEmpty) {
    // Todo agotado: no se muestra nada
    vaciarMenu();
    return true;
  }

  // Lo que queda de adiciones y bebidas (las dos se compran y llevan stock)
  try {
    reemplazarStock({
      for (final g in await Api.lista('/catalogo/gaseosas'))
        g['nombre'].toString().trim().toLowerCase():
            g['agotada'] == true ? 0 : (g['stock'] as num? ?? 0).toInt(),
    });
  } on ApiError {
    // Sin el stock se pide igual: el backend revisa las cantidades al crear el pedido
  }
  reemplazarMenu(productos, _categoriasDe(productos));
  reemplazarExtras(salsas: salsas, adiciones: adiciones);
  return true;
}

/// Las fotos de las gaseosas que trae la app (las mismas de la web):
/// assets/images/bebidas/<sabor>-<personal|1500|2500|3000>.jpg
const _saboresConFoto = ['coca-cola', 'colombiana', 'manzana', 'naranja', 'pepsi', 'uva'];

String _fotoGaseosa(String sabor, String tamano) {
  final slug = _normal(sabor).replaceAll(' ', '-');
  if (!_saboresConFoto.contains(slug)) return '';
  final m = RegExp(r'(\d+(?:[.,]\d+)?)\s*(ml|l)\b', caseSensitive: false).firstMatch(tamano);
  var clave = 'personal';
  if (m != null && !tamano.toLowerCase().contains('personal')) {
    final ml = double.parse(m.group(1)!.replaceAll(',', '.')) * (m.group(2)!.toLowerCase() == 'l' ? 1000 : 1);
    const tamanos = {'personal': 400, '1500': 1500, '2500': 2500, '3000': 3000};
    clave = tamanos.entries
        .reduce((a, b) => (b.value - ml).abs() < (a.value - ml).abs() ? b : a)
        .key;
  }
  return 'assets/images/bebidas/$slug-$clave.jpg';
}

/// "Gaseosa Coca-Cola (Personal)" → sabor Coca-Cola, tamaño Personal
final _gaseosa = RegExp(r'^Gaseosa\s+(.+?)\s*\((.+)\)$', caseSensitive: false);

Product _producto(
    Map<String, dynamic> item, String nombre, String categoria, int precio) {
  final esBebida = categoria == kCategoriaBebidas;
  final gaseosa = esBebida ? _gaseosa.firstMatch(nombre) : null;
  final imagenes = (item['imagenes'] as List? ?? const []);
  final etiqueta = (item['etiqueta'] ?? '').toString().trim();
  return Product(
    id: 'b${item['id']}',
    name: nombre,
    category: categoria,
    // La foto propia de la app si el producto se llama igual (o la de la botella
    // de esa gaseosa); si no, la del backend
    imageAsset: gaseosa != null
        ? _fotoGaseosa(gaseosa.group(1)!, gaseosa.group(2)!)
        : _fotoLocal(nombre),
    imageUrl: imagenes.isEmpty ? '' : Api.imagen(imagenes.first.toString()),
    price: precio,
    description: (item['descripcion'] ?? '').toString(),
    ingredientes: [
      for (final i in (item['ingredientes'] as List? ?? const [])) i.toString()
    ],
    permiteSalsas: !esBebida,
    permiteAdiciones: !esBebida,
    destacado: etiqueta.isNotEmpty,
    marca: gaseosa?.group(1) ?? (esBebida ? nombre : ''),
    tamano: gaseosa?.group(2) ?? '',
  );
}

String _normal(String s) => s
    .toLowerCase()
    .replaceAll(RegExp('[áà]'), 'a')
    .replaceAll(RegExp('[éè]'), 'e')
    .replaceAll(RegExp('[íì]'), 'i')
    .replaceAll(RegExp('[óò]'), 'o')
    .replaceAll(RegExp('[úù]'), 'u')
    .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
    .trim();

String _fotoLocal(String nombre) {
  final buscado = _normal(nombre);
  for (final p in menuDeRespaldo) {
    if (p.imageAsset.isNotEmpty && _normal(p.name) == buscado) return p.imageAsset;
  }
  return '';
}

/// Orden de las categorías en el menú; las que no estén aquí van al final.
const _orden = [
  'hamburguesas', 'perros', 'perras', 'salchipapas', 'arepa', 'patacones', 'chuzos'
];

IconData _iconoDe(String categoria) {
  final c = _normal(categoria);
  if (c.contains('hamburg')) return Icons.lunch_dining;
  if (c.contains('arepa')) return Icons.breakfast_dining;
  if (c.contains('chuzo')) return Icons.outdoor_grill;
  if (c.contains('patac')) return Icons.ramen_dining;
  if (c.contains('perra')) return Icons.local_fire_department;
  if (c.contains('perro')) return Icons.dinner_dining;
  if (c.contains('papa')) return Icons.fastfood;
  return Icons.restaurant_menu;
}

List<Categoria> _categoriasDe(List<Product> productos) {
  final nombres = {
    for (final p in productos)
      if (p.category != kCategoriaBebidas) p.category
  }.toList();
  int rango(String c) {
    final i = _orden.indexWhere((o) => _normal(c).startsWith(o));
    return i == -1 ? _orden.length : i;
  }

  nombres.sort((a, b) => rango(a).compareTo(rango(b)));
  return [for (final n in nombres) Categoria(n, _iconoDe(n))];
}


/// Vuelve a pedir el menú al volver a la app y cada 2 minutos mientras está
/// abierta: si un insumo se acaba, el producto desaparece sin reabrir la app.
/// shortcut: sondeo cada 2 min; si se necesita al instante, avisar por SSE como el panel.
class MenuAlDia with WidgetsBindingObserver {
  MenuAlDia._();
  static final _instancia = MenuAlDia._();
  static Timer? _timer;

  static void iniciar() {
    WidgetsBinding.instance.addObserver(_instancia);
    _timer ??= Timer.periodic(const Duration(minutes: 2), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        unawaited(cargarMenuDelBackend());
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(cargarMenuDelBackend());
  }
}
