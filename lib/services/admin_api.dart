import 'dart:convert';

import '../admin/data/admin_repository.dart';
import '../admin/models/permisos.dart';
import '../models/precio.dart';
import 'api.dart';

/// Los módulos del panel con los datos reales del backend (solo lectura en la
/// app: crear, editar y anular se hace en el panel web, que aplica las reglas
/// del negocio). Cada módulo trae su lista; uno sin permiso queda vacío.
Future<Map<ModuloAdmin, List<AdminRegistro>>> cargarModulosDelBackend() async {
  final resultado = <ModuloAdmin, List<AdminRegistro>>{};
  Future<void> cargar(
      ModuloAdmin modulo,
      String ruta,
      List<AdminRegistro> Function(List<Map<String, dynamic>>)
          convertir) async {
    try {
      resultado[modulo] = convertir(await Api.lista(ruta));
    } on ApiError catch (e) {
      // 403: ese rol no ve el módulo. Otro error: sin conexión
      resultado[modulo] = e.status == 403 ? [] : resultado[modulo] ?? [];
    }
  }

  await Future.wait([
    cargar(ModuloAdmin.inventario, '/insumos',
        (l) => [for (final i in l) _insumo(i)]),
    cargar(ModuloAdmin.productos, '/productos',
        (l) => [for (final p in l) _producto(p)]),
    cargar(
        ModuloAdmin.fichasTecnicas,
        '/productos',
        (l) => [
              for (final p in l)
                if (_ingredientes(p).isNotEmpty) _ficha(p)
            ]),
    // Categorías de insumos: solo se consultan en la móvil
    cargar(ModuloAdmin.categoriasInsumos, '/categorias-insumos', (l) => [
          for (final c in l)
            AdminRegistro(
                id: 'catins-${c['id_categoria']}', idBackend: c['id_categoria'] as int?, datos: c,
                titulo: _t(c['nombre_categoria']),
                detalle: _t(c['descripcion'], 'Categoría de insumos'),
                estado: _estado(c['estado'], femenino: true)),
        ]),
    cargar(
        ModuloAdmin.categorias,
        '/categorias-productos',
        (l) => [
              for (final c in l)
                AdminRegistro(
                    id: 'cat-${c['id_categoria']}',
                    idBackend: c['id_categoria'] as int?,
                    datos: c,
                    titulo: _t(c['nombre_categoria']),
                    detalle: _t(c['descripcion'], 'Categoría de productos'),
                    estado: _estado(c['estado'], femenino: true)),
            ]),
    cargar(
        ModuloAdmin.proveedores,
        '/proveedores',
        (l) => [
              for (final p in l)
                AdminRegistro(
                    id: 'prov-${p['id_proveedor']}',
                    idBackend: p['id_proveedor'] as int?,
                    datos: p,
                    titulo: _t(p['nombre']),
                    detalle: _unir([
                      p['nit'] == null ? null : 'NIT ${p['nit']}',
                      p['telefono'],
                      p['contacto']
                    ]),
                    estado: _estado(p['estado'])),
            ]),
    cargar(
        ModuloAdmin.clientes,
        '/clientes',
        (l) => [
              for (final c in l)
                AdminRegistro(
                    id: 'cli-${c['id_persona']}',
                    idBackend: c['id_persona'] as int?,
                    datos: c,
                    titulo: _t(c['nombre']),
                    detalle:
                        _unir([c['documento'], c['telefono'], c['correo']]),
                    estado: _estado(c['estado'])),
            ]),
    cargar(
        ModuloAdmin.usuarios,
        '/usuarios',
        (l) => [
              for (final u in l)
                AdminRegistro(
                    id: 'usu-${u['id_usuario']}',
                    idBackend: u['id_usuario'] as int?,
                    datos: u,
                    titulo: _t(u['nombre'], _t(u['correo'])),
                    detalle: _unir([
                      u['correo'],
                      (u['roles'] as List? ?? const []).join(', ')
                    ]),
                    estado: _estado(u['estado'])),
            ]),
    cargar(
        ModuloAdmin.roles,
        '/roles',
        (l) => [
              for (final r in l)
                AdminRegistro(
                    id: 'rol-${r['id_rol']}',
                    idBackend: r['id_rol'] as int?,
                    datos: r,
                    titulo: _nombreRol(_t(r['nombre_rol'])),
                    detalle: _t(r['descripcion'], 'Rol del negocio'),
                    estado: _estado(r['estado'])),
            ]),
    cargar(
        ModuloAdmin.compras,
        '/compras',
        (l) => [
              for (final c in l)
                AdminRegistro(
                    id: 'com-${c['id_compra']}',
                    idBackend: c['id_compra'] as int?,
                    datos: c,
                    titulo: 'Compra a ${_t(c['proveedor'])}',
                    detalle: _unir(
                        [_t(c['fecha']), formatoPesos(_n(c['total']).round())]),
                    estado: c['estado'] == 'ANULADA' ? 'Anulada' : 'Registrada',
                    valor: _n(c['total'])),
            ]),
    cargar(
        ModuloAdmin.perdidas,
        '/perdidas-insumos',
        (l) => [
              for (final p in l)
                AdminRegistro(
                    id: 'per-${p['id_perdida']}',
                    idBackend: p['id_perdida'] as int?,
                    datos: p,
                    titulo: _t(p['insumo']),
                    detalle: _unir([
                      '${_cantidad(p['cantidad'])} ${_t(p['medida'])}',
                      p['motivo'],
                      _t(p['fecha'])
                    ]),
                    estado: p['estado'] == 'DEVUELTA'
                        ? 'Devuelta'
                        : _n(p['cantidad_devuelta']) > 0
                            ? 'Devuelta en parte'
                            : 'Registrada',
                    cantidad: _n(p['cantidad'])),
            ]),
    // Ventas, devoluciones y producción: filas del panel web (datos_panel)
    cargar(
        ModuloAdmin.ventas,
        '/ventas',
        (l) => [
              for (final v in l)
                if (_fila(v) case final f?)
                  AdminRegistro(
                      id: 'ven-${v['id']}',
                      idBackend: v['id'] as int?,
                      datos: {'fila': f},
                      titulo:
                          '${_t(f.elementAtOrNull(0))} · ${_t(f.elementAtOrNull(2), 'Sin cliente')}',
                      detalle: _unir([
                        _t(f.elementAtOrNull(3)),
                        formatoPesos(_n(f.elementAtOrNull(7)).round())
                      ]),
                      estado: _t(f.elementAtOrNull(8), 'Activa'),
                      valor: _n(f.elementAtOrNull(7))),
            ]),
    cargar(
        ModuloAdmin.devoluciones,
        '/devoluciones',
        (l) => [
              for (final d in l)
                if (_fila(d) case final f?)
                  AdminRegistro(
                      id: 'dev-${d['id']}',
                      idBackend: d['id'] as int?,
                      datos: {'fila': f},
                      titulo:
                          '${_t(f.elementAtOrNull(0))} · venta ${_t(f.elementAtOrNull(1))}',
                      detalle: _unir(
                          [_t(f.elementAtOrNull(4)), _t(f.elementAtOrNull(5))]),
                      estado: _t(f.elementAtOrNull(9), 'Activa'),
                      valor: _n(f.elementAtOrNull(8))),
            ]),
    // Producto no conforme es su propio módulo (no un estado de la orden): solo se consulta
    // Fila: [0 código, 1 productos, 2 insumo, 3 cantidad, 4 motivo, 5 fecha, 6 observación, 7 medida, 8 estado]
    cargar(ModuloAdmin.noConformes, '/productos-no-conformes', (l) => [
          for (final o in l)
            if (_fila(o) case final f?)
              AdminRegistro(
                  id: 'pnc-${o['id']}', idBackend: o['id'] as int?, datos: {'fila': f},
                  titulo: '${_t(f.elementAtOrNull(0))} · ${_t(f.elementAtOrNull(1), _t(f.elementAtOrNull(2)))}',
                  detalle: _unir([
                    '${_cantidad(f.elementAtOrNull(3))} ${_t(f.elementAtOrNull(7))}'.trim(),
                    _t(f.elementAtOrNull(4)),
                    _t(f.elementAtOrNull(5)),
                  ]),
                  estado: _t(f.elementAtOrNull(8), 'Pendiente'),
                  cantidad: _n(f.elementAtOrNull(3))),
        ]),
    cargar(
        ModuloAdmin.produccion,
        '/ordenes-produccion',
        (l) => [
              for (final (o, f, turno, minutos) in colaPeps([
                for (final o in l)
                  if (_fila(o) case final f?) (o, f)
              ]))
                AdminRegistro(
                    id: 'op-${o['id']}',
                    idBackend: o['id'] as int?,
                    datos: {'fila': f},
                    titulo:
                        '${_t(f.elementAtOrNull(0))} · ${_t(f.elementAtOrNull(15), 'a mano')}',
                    detalle: _unir([
                      _t(f.elementAtOrNull(1)),
                      if (turno != null)
                        'Turno $turno · listo en ~$minutos min',
                    ]),
                    estado: _t(f.elementAtOrNull(8), 'Recibido'),
                    cantidad: _n(f.elementAtOrNull(2))),
            ]),
  ]);
  return resultado;
}

String _t(Object? v, [String vacio = '']) {
  final s = v?.toString().trim() ?? '';
  return s.isEmpty ? vacio : s;
}

double _n(Object? v) =>
    v is num ? v.toDouble() : double.tryParse(v?.toString() ?? '') ?? 0;

String _cantidad(Object? v) => formatoCantidad(_n(v));

String _unir(List<Object?> partes) =>
    partes.map((p) => _t(p)).where((p) => p.isNotEmpty).join(' · ');

String _estado(Object? v, {bool femenino = false}) => v == 'ACTIVO'
    ? (femenino ? 'Activa' : 'Activo')
    : (femenino ? 'Inactiva' : 'Inactivo');

String _nombreRol(String r) =>
    r.isEmpty ? r : r[0] + r.substring(1).toLowerCase();

List<dynamic>? _fila(Map<String, dynamic> r) {
  final d = r['datos_panel'];
  if (d is List) return d;
  if (d is String) {
    try {
      final f = jsonDecode(d);
      return f is List ? f : null;
    } catch (_) {
      return null;
    }
  }
  return null;
}

AdminRegistro _insumo(Map<String, dynamic> i) {
  final stock = _n(i['stock']);
  final minimo = _n(i['minimo']);
  final medida = _t(i['medida'], 'und');
  return AdminRegistro(
    id: 'ins-${i['id_insumo_producto']}',
    idBackend: i['id_insumo_producto'] as int?,
    datos: i,
    titulo: _t(i['nombre']),
    detalle:
        'Stock: ${_cantidad(stock)} $medida · Mínimo: ${_cantidad(minimo)}',
    estado: i['estado'] != 'ACTIVO'
        ? 'Inactivo'
        : stock <= 0
            ? 'Agotado'
            : stock <= minimo
                ? 'Stock bajo'
                : 'Disponible',
    cantidad: stock,
  );
}

AdminRegistro _producto(Map<String, dynamic> p) => AdminRegistro(
      id: 'pro-${p['id_insumo_producto']}',
      idBackend: p['id_insumo_producto'] as int?,
      datos: p,
      titulo: _t(p['nombre']),
      detalle:
          _unir([p['nombre_categoria'], formatoPesos(_n(p['precio']).round())]),
      estado: _estado(p['estado']),
      valor: _n(p['precio']),
    );

List<Map> _ingredientes(Map<String, dynamic> p) =>
    ((p['ficha'] as Map?)?['ingredientes'] as List? ?? const [])
        .whereType<Map>()
        .toList();

AdminRegistro _ficha(Map<String, dynamic> p) => AdminRegistro(
      id: 'fic-${p['id_insumo_producto']}',
      idBackend: p['id_insumo_producto'] as int?,
      datos: p,
      titulo: _t(p['nombre']),
      detalle: [
        for (final i in _ingredientes(p))
          '${_t(i['insumo'])} ${_cantidad(i['cantidad'])} ${_t(i['medida'])}'
      ].join(', '),
      estado: 'Vigente',
    );

/// Minutos por unidad y fogones a la vez: los mismos del estimador del backend
/// (config/constants.js ESTIMADOR.PREPARACION_BASE_MINUTOS y CAPACIDAD_COCINA_PEDIDOS).
const _minutosPorUnidad = 15;
const _fogones = 2;
const _estadosEnCola = {'Recibido', 'Confirmado', 'En cocina'};

/// La cola de producción PEPS (primero en entrar, primero en salir): las
/// órdenes activas van primero, por su turno (fila[3]) y luego por fecha y hora;
/// a cada una le da su turno y en cuántos minutos estaría lista, repartiendo la
/// cola entre los fogones como el backend. Las terminadas van después, sin turno.
List<(Map<String, dynamic>, List<dynamic>, int?, int?)> colaPeps(
    List<(Map<String, dynamic>, List<dynamic>)> ordenes,
    {DateTime? ahora}) {
  final hoy = ahora ?? DateTime.now();
  String estado(List f) => _t(f.elementAtOrNull(8), 'Recibido');
  int turno(List f) => _n(f.elementAtOrNull(3)).toInt();
  String llegada(List f) =>
      '${_t(f.elementAtOrNull(4))} ${_t(f.elementAtOrNull(5))}';
  final activas =
      ordenes.where((o) => _estadosEnCola.contains(estado(o.$2))).toList()
        ..sort((a, b) {
          // Lo que ya está en cocina sale antes que lo que espera
          final cocina = (estado(a.$2) == 'En cocina' ? 0 : 1)
              .compareTo(estado(b.$2) == 'En cocina' ? 0 : 1);
          if (cocina != 0) return cocina;
          final t = turno(a.$2).compareTo(turno(b.$2));
          return t != 0 ? t : llegada(a.$2).compareTo(llegada(b.$2));
        });
  final fogones = List.filled(_fogones, 0.0);
  final resultado = <(Map<String, dynamic>, List<dynamic>, int?, int?)>[];
  for (var i = 0; i < activas.length; i++) {
    final (o, f) = activas[i];
    var duracion = _n(f.elementAtOrNull(2)).clamp(1, 1000) * _minutosPorUnidad;
    if (estado(f) == 'En cocina') {
      final inicio = _inicioCocina(f);
      if (inicio != null) {
        duracion = (duracion - hoy.difference(inicio).inMinutes).clamp(0, duracion).toDouble();
      }
    }
    final libre = fogones.indexOf(fogones.reduce((a, b) => a < b ? a : b));
    fogones[libre] += duracion;
    resultado.add((o, f, i + 1, fogones[libre].ceil()));
  }
  return [
    ...resultado,
    for (final o in ordenes)
      if (!_estadosEnCola.contains(estado(o.$2))) (o.$1, o.$2, null, null),
  ];
}

/// Cuándo pasó a «En cocina», del historial de la fila (fila[12]); la hora
/// llega como «22:03» o «10:05:03 PM».
DateTime? _inicioCocina(List f) {
  try {
    final h = jsonDecode('${f.elementAtOrNull(12) ?? '[]'}');
    if (h is! List) return null;
    final e = h.lastWhere((e) => e is Map && e['status'] == 'En cocina',
        orElse: () => null);
    if (e is! Map) return null;
    final m =
        RegExp(r'(\d{1,2}):(\d{2})(?::\d{2})?\s*([AP]M)?', caseSensitive: false)
            .firstMatch('${e['time']}');
    final dia = DateTime.tryParse('${e['date']}');
    if (m == null || dia == null) return null;
    final hh = int.parse(m.group(1)!);
    final ampm = m.group(3)?.toUpperCase();
    final hora = ampm == null ? hh : hh % 12 + (ampm == 'PM' ? 12 : 0);
    return DateTime(dia.year, dia.month, dia.day, hora, int.parse(m.group(2)!));
  } catch (_) {
    return null;
  }
}
