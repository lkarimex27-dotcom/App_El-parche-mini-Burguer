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
  Future<void> cargar(ModuloAdmin modulo, String ruta,
      List<AdminRegistro> Function(List<Map<String, dynamic>>) convertir) async {
    try {
      resultado[modulo] = convertir(await Api.lista(ruta));
    } on ApiError catch (e) {
      // 403: ese rol no ve el módulo. Otro error: sin conexión
      resultado[modulo] = e.status == 403 ? [] : resultado[modulo] ?? [];
    }
  }

  await Future.wait([
    cargar(ModuloAdmin.inventario, '/insumos', (l) => [for (final i in l) _insumo(i)]),
    cargar(ModuloAdmin.productos, '/productos', (l) => [for (final p in l) _producto(p)]),
    cargar(ModuloAdmin.fichasTecnicas, '/productos',
        (l) => [for (final p in l) if (_ingredientes(p).isNotEmpty) _ficha(p)]),
    cargar(ModuloAdmin.categorias, '/categorias-productos', (l) => [
          for (final c in l)
            AdminRegistro(
                id: 'cat-${c['id_categoria']}', idBackend: c['id_categoria'] as int?, datos: c, 
                titulo: _t(c['nombre_categoria']),
                detalle: _t(c['descripcion'], 'Categoría de productos'),
                estado: _estado(c['estado'], femenino: true)),
        ]),
    cargar(ModuloAdmin.proveedores, '/proveedores', (l) => [
          for (final p in l)
            AdminRegistro(
                id: 'prov-${p['id_proveedor']}', idBackend: p['id_proveedor'] as int?, datos: p, 
                titulo: _t(p['nombre']),
                detalle: _unir([p['nit'] == null ? null : 'NIT ${p['nit']}', p['telefono'], p['contacto']]),
                estado: _estado(p['estado'])),
        ]),
    cargar(ModuloAdmin.clientes, '/clientes', (l) => [
          for (final c in l)
            AdminRegistro(
                id: 'cli-${c['id_persona']}', idBackend: c['id_persona'] as int?, datos: c, 
                titulo: _t(c['nombre']),
                detalle: _unir([c['documento'], c['telefono'], c['correo']]),
                estado: _estado(c['estado'])),
        ]),
    cargar(ModuloAdmin.usuarios, '/usuarios', (l) => [
          for (final u in l)
            AdminRegistro(
                id: 'usu-${u['id_usuario']}', idBackend: u['id_usuario'] as int?, datos: u, 
                titulo: _t(u['nombre'], _t(u['correo'])),
                detalle: _unir([u['correo'], (u['roles'] as List? ?? const []).join(', ')]),
                estado: _estado(u['estado'])),
        ]),
    cargar(ModuloAdmin.roles, '/roles', (l) => [
          for (final r in l)
            AdminRegistro(
                id: 'rol-${r['id_rol']}', idBackend: r['id_rol'] as int?, datos: r, 
                titulo: _nombreRol(_t(r['nombre_rol'])),
                detalle: _t(r['descripcion'], 'Rol del negocio'),
                estado: _estado(r['estado'])),
        ]),
    cargar(ModuloAdmin.compras, '/compras', (l) => [
          for (final c in l)
            AdminRegistro(
                id: 'com-${c['id_compra']}', idBackend: c['id_compra'] as int?, datos: c, 
                titulo: 'Compra a ${_t(c['proveedor'])}',
                detalle: _unir([_t(c['fecha']), formatoPesos(_n(c['total']).round())]),
                estado: c['estado'] == 'ANULADA' ? 'Anulada' : 'Registrada',
                valor: _n(c['total'])),
        ]),
    cargar(ModuloAdmin.perdidas, '/perdidas-insumos', (l) => [
          for (final p in l)
            AdminRegistro(
                id: 'per-${p['id_perdida']}', idBackend: p['id_perdida'] as int?, datos: p, 
                titulo: _t(p['insumo']),
                detalle: _unir(['${_cantidad(p['cantidad'])} ${_t(p['medida'])}', p['motivo'], _t(p['fecha'])]),
                estado: p['estado'] == 'DEVUELTA'
                    ? 'Devuelta'
                    : _n(p['cantidad_devuelta']) > 0
                        ? 'Devuelta en parte'
                        : 'Registrada',
                cantidad: _n(p['cantidad'])),
        ]),
    // Ventas, devoluciones y producción: filas del panel web (datos_panel)
    cargar(ModuloAdmin.ventas, '/ventas', (l) => [
          for (final v in l)
            if (_fila(v) case final f?)
              AdminRegistro(
                  id: 'ven-${v['id']}', idBackend: v['id'] as int?, datos: {'fila': f}, 
                  titulo: '${_t(f.elementAtOrNull(0))} · ${_t(f.elementAtOrNull(2), 'Sin cliente')}',
                  detalle: _unir([_t(f.elementAtOrNull(3)), formatoPesos(_n(f.elementAtOrNull(7)).round())]),
                  estado: _t(f.elementAtOrNull(8), 'Activa'),
                  valor: _n(f.elementAtOrNull(7))),
        ]),
    cargar(ModuloAdmin.devoluciones, '/devoluciones', (l) => [
          for (final d in l)
            if (_fila(d) case final f?)
              AdminRegistro(
                  id: 'dev-${d['id']}', idBackend: d['id'] as int?, datos: {'fila': f}, 
                  titulo: '${_t(f.elementAtOrNull(0))} · venta ${_t(f.elementAtOrNull(1))}',
                  detalle: _unir([_t(f.elementAtOrNull(4)), _t(f.elementAtOrNull(5))]),
                  estado: _t(f.elementAtOrNull(9), 'Activa'),
                  valor: _n(f.elementAtOrNull(8))),
        ]),
    cargar(ModuloAdmin.produccion, '/ordenes-produccion', (l) => [
          for (final o in l)
            if (_fila(o) case final f?)
              AdminRegistro(
                  id: 'op-${o['id']}', idBackend: o['id'] as int?, datos: {'fila': f}, 
                  titulo: '${_t(f.elementAtOrNull(0))} · ${_t(f.elementAtOrNull(15), 'a mano')}',
                  detalle: _t(f.elementAtOrNull(1)),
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

double _n(Object? v) => v is num ? v.toDouble() : double.tryParse(v?.toString() ?? '') ?? 0;

String _cantidad(Object? v) {
  final n = _n(v);
  return n == n.roundToDouble() ? n.round().toString() : n.toStringAsFixed(2);
}

String _unir(List<Object?> partes) =>
    partes.map((p) => _t(p)).where((p) => p.isNotEmpty).join(' · ');

String _estado(Object? v, {bool femenino = false}) =>
    v == 'ACTIVO' ? (femenino ? 'Activa' : 'Activo') : (femenino ? 'Inactiva' : 'Inactivo');

String _nombreRol(String r) => r.isEmpty ? r : r[0] + r.substring(1).toLowerCase();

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
    id: 'ins-${i['id_insumo_producto']}', idBackend: i['id_insumo_producto'] as int?, datos: i, 
    titulo: _t(i['nombre']),
    detalle: 'Stock: ${_cantidad(stock)} $medida · Mínimo: ${_cantidad(minimo)}',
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
      id: 'pro-${p['id_insumo_producto']}', idBackend: p['id_insumo_producto'] as int?, datos: p, 
      titulo: _t(p['nombre']),
      detalle: _unir([p['nombre_categoria'], formatoPesos(_n(p['precio']).round())]),
      estado: _estado(p['estado']),
      valor: _n(p['precio']),
    );

List<Map> _ingredientes(Map<String, dynamic> p) =>
    ((p['ficha'] as Map?)?['ingredientes'] as List? ?? const []).whereType<Map>().toList();

AdminRegistro _ficha(Map<String, dynamic> p) => AdminRegistro(
      id: 'fic-${p['id_insumo_producto']}', idBackend: p['id_insumo_producto'] as int?, datos: p, 
      titulo: _t(p['nombre']),
      detalle: [
        for (final i in _ingredientes(p)) '${_t(i['insumo'])} ${_cantidad(i['cantidad'])} ${_t(i['medida'])}'
      ].join(', '),
      estado: 'Vigente',
    );
