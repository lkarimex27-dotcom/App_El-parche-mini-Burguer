import '../admin/data/admin_repository.dart';
import '../admin/models/permisos.dart';
import '../models/precio.dart';
import 'api.dart';

/// Nombre del módulo en los permisos del backend.
const Map<ModuloAdmin, String> moduloBackend = {
  ModuloAdmin.pedidos: 'PEDIDOS',
  ModuloAdmin.produccion: 'ORDENES_PRODUCCION',
  ModuloAdmin.inventario: 'INSUMOS',
  ModuloAdmin.compras: 'COMPRAS',
  ModuloAdmin.productos: 'PRODUCTOS',
  ModuloAdmin.fichasTecnicas: 'PRODUCTOS',
  ModuloAdmin.categorias: 'CATEGORIAS_PRODUCTO',
  ModuloAdmin.perdidas: 'PERDIDA_INSUMOS',
  ModuloAdmin.proveedores: 'PROVEEDORES',
  ModuloAdmin.clientes: 'CLIENTES',
  ModuloAdmin.ventas: 'VENTAS',
  ModuloAdmin.devoluciones: 'DEVOLUCIONES',
  ModuloAdmin.usuarios: 'USUARIOS',
  ModuloAdmin.roles: 'ROLES_PERMISOS',
};

enum TipoCampo { texto, entero, decimal, telefono, correo, largo }

class CampoEditable {
  final String clave;
  final String etiqueta;
  final TipoCampo tipo;
  final bool obligatorio;
  const CampoEditable(this.clave, this.etiqueta, {this.tipo = TipoCampo.texto, this.obligatorio = false});
}

/// Cómo se anula un registro (como en el panel web):
/// - estado: se pasa a INACTIVO y se puede reactivar.
/// - desactivar: el DELETE del backend lo desactiva (proveedores); se reactiva con estado.
/// - compraConMotivo / filaConMotivo: se anula con motivo y no vuelve.
enum ModoAnular { ninguno, estado, desactivar, compraConMotivo, filaConMotivo }

/// Lo que se puede hacer con un módulo desde la app (lo mismo que en la web).
class AccionesModulo {
  final String ruta;
  final String metodoEditar; // PATCH (parcial) o PUT (completo)
  final List<CampoEditable> campos;
  final ModoAnular anular;
  final bool eliminar;
  /// Fila del panel web: posición del estado y del motivo de anulación.
  final int? posEstado;
  final int? posMotivo;

  const AccionesModulo({
    required this.ruta,
    this.metodoEditar = 'PATCH',
    this.campos = const [],
    this.anular = ModoAnular.ninguno,
    this.eliminar = false,
    this.posEstado,
    this.posMotivo,
  });

  bool get editable => campos.isNotEmpty;
}

const Map<ModuloAdmin, AccionesModulo> accionesPorModulo = {
  ModuloAdmin.inventario: AccionesModulo(
    ruta: '/insumos',
    campos: [
      CampoEditable('nombre', 'Nombre', obligatorio: true),
      CampoEditable('minimo', 'Stock mínimo', tipo: TipoCampo.entero),
      CampoEditable('maximo', 'Stock máximo', tipo: TipoCampo.decimal),
      CampoEditable('descripcion', 'Descripción', tipo: TipoCampo.largo),
    ],
    anular: ModoAnular.estado,
    eliminar: true,
  ),
  ModuloAdmin.productos: AccionesModulo(
    ruta: '/productos',
    campos: [
      CampoEditable('nombre', 'Nombre', obligatorio: true),
      CampoEditable('precio', 'Precio', tipo: TipoCampo.entero),
      CampoEditable('descripcion', 'Descripción (la ve el cliente)', tipo: TipoCampo.largo),
      CampoEditable('etiqueta', 'Etiqueta (Favorita, Nuevo…)'),
    ],
    anular: ModoAnular.estado,
    eliminar: true,
  ),
  ModuloAdmin.categorias: AccionesModulo(
    ruta: '/categorias-productos',
    metodoEditar: 'PUT',
    campos: [
      CampoEditable('nombre_categoria', 'Nombre', obligatorio: true),
      CampoEditable('descripcion', 'Descripción', tipo: TipoCampo.largo),
    ],
    anular: ModoAnular.estado,
    eliminar: true,
  ),
  ModuloAdmin.proveedores: AccionesModulo(
    ruta: '/proveedores',
    campos: [
      CampoEditable('nombre', 'Nombre', obligatorio: true),
      CampoEditable('nit', 'NIT'),
      CampoEditable('telefono', 'Teléfono', tipo: TipoCampo.telefono),
      CampoEditable('correo', 'Correo', tipo: TipoCampo.correo),
      CampoEditable('direccion', 'Dirección'),
      CampoEditable('contacto', 'Persona de contacto'),
    ],
    // Los proveedores no se borran: sus compras los necesitan
    anular: ModoAnular.desactivar,
  ),
  ModuloAdmin.clientes: AccionesModulo(
    ruta: '/clientes',
    campos: [
      CampoEditable('nombre', 'Nombre', obligatorio: true),
      CampoEditable('telefono', 'Teléfono', tipo: TipoCampo.telefono),
      CampoEditable('correo', 'Correo', tipo: TipoCampo.correo),
      CampoEditable('direccion', 'Dirección'),
    ],
    anular: ModoAnular.estado,
    eliminar: true,
  ),
  ModuloAdmin.usuarios: AccionesModulo(
    ruta: '/usuarios',
    campos: [
      CampoEditable('nombre', 'Nombre', obligatorio: true),
      CampoEditable('telefono', 'Teléfono', tipo: TipoCampo.telefono),
    ],
    anular: ModoAnular.estado,
    eliminar: true,
  ),
  ModuloAdmin.roles: AccionesModulo(
    ruta: '/roles',
    metodoEditar: 'PUT',
    campos: [
      CampoEditable('nombre_rol', 'Nombre', obligatorio: true),
      CampoEditable('descripcion', 'Descripción', tipo: TipoCampo.largo),
    ],
    anular: ModoAnular.estado,
    eliminar: true,
  ),
  ModuloAdmin.compras: AccionesModulo(ruta: '/compras', anular: ModoAnular.compraConMotivo),
  ModuloAdmin.ventas: AccionesModulo(
      ruta: '/ventas', anular: ModoAnular.filaConMotivo, posEstado: 8, posMotivo: 14),
  ModuloAdmin.devoluciones: AccionesModulo(
      ruta: '/devoluciones', anular: ModoAnular.filaConMotivo, posEstado: 9, posMotivo: 10),
};

bool _activo(AdminRegistro r, AccionesModulo a) {
  if (a.posEstado != null) return !r.estado.toLowerCase().startsWith('anulad');
  if (a.anular == ModoAnular.compraConMotivo) return r.estado != 'Anulada';
  return r.datos['estado'] == null || r.datos['estado'] == 'ACTIVO';
}

/// Si el registro se puede anular ahora (o reactivar, en los que vuelven).
bool sePuedeAnular(AdminRegistro r, AccionesModulo a) =>
    a.anular != ModoAnular.ninguno && _activo(r, a);

bool sePuedeReactivar(AdminRegistro r, AccionesModulo a) =>
    (a.anular == ModoAnular.estado || a.anular == ModoAnular.desactivar) && !_activo(r, a);

/// El valor actual de un campo para el formulario de editar.
String valorActual(AdminRegistro r, CampoEditable c) {
  final v = r.datos[c.clave];
  if (v == null) return '';
  if (v is num && c.tipo == TipoCampo.entero) return v.round().toString();
  return v.toString();
}

Object? _convertir(CampoEditable c, String texto) {
  final t = texto.trim();
  return switch (c.tipo) {
    TipoCampo.entero => t.isEmpty ? null : int.tryParse(t.replaceAll('.', '')),
    TipoCampo.decimal => t.isEmpty ? null : double.tryParse(t.replaceAll(',', '.')),
    _ => t,
  };
}

/// Guarda los cambios del formulario. PATCH manda solo lo cambiado; PUT manda
/// todos los campos (el backend los pide completos).
Future<void> guardarEdicion(AccionesModulo a, AdminRegistro r, Map<String, String> valores) async {
  final cuerpo = <String, Object?>{};
  for (final c in a.campos) {
    final nuevo = valores[c.clave] ?? '';
    if (a.metodoEditar == 'PATCH' && nuevo == valorActual(r, c)) continue;
    final valor = _convertir(c, nuevo);
    // Un correo vacío no se manda (el backend lo pide con formato)
    if (c.tipo == TipoCampo.correo && (valor as String).isEmpty && a.ruta != '/proveedores') continue;
    if (valor != null) cuerpo[c.clave] = valor;
  }
  if (a.metodoEditar == 'PUT' && r.datos['estado'] != null) cuerpo['estado'] = r.datos['estado'];
  if (cuerpo.isEmpty) return;
  final ruta = '${a.ruta}/${r.idBackend}';
  a.metodoEditar == 'PUT' ? await Api.put(ruta, cuerpo) : await Api.patch(ruta, cuerpo);
}

/// Anula (o reactiva) como lo hace el panel web.
Future<void> cambiarEstado(AccionesModulo a, AdminRegistro r, {required bool activar, String motivo = ''}) async {
  final ruta = '${a.ruta}/${r.idBackend}';
  switch (a.anular) {
    case ModoAnular.desactivar:
      activar ? await Api.patch(ruta, {'estado': 'ACTIVO'}) : await Api.borrar(ruta);
    case ModoAnular.estado:
      final cuerpo = <String, Object?>{'estado': activar ? 'ACTIVO' : 'INACTIVO'};
      if (a.metodoEditar == 'PUT') {
        // PUT pide los campos completos: se mandan los que ya tiene
        for (final c in a.campos) {
          final v = _convertir(c, valorActual(r, c));
          if (v != null && !(v is String && v.isEmpty)) cuerpo[c.clave] = v;
        }
      }
      a.metodoEditar == 'PUT' ? await Api.put(ruta, cuerpo) : await Api.patch(ruta, cuerpo);
    case ModoAnular.compraConMotivo:
      await Api.patch('$ruta/estado', {'estado': 'ANULADA', 'motivo': motivo.trim()});
    case ModoAnular.filaConMotivo:
      final fila = List<Object?>.from(r.datos['fila'] as List? ?? const []);
      while (fila.length <= (a.posMotivo ?? 0)) {
        fila.add('');
      }
      fila[a.posEstado!] = 'Anulada';
      fila[a.posMotivo!] = motivo.trim();
      await Api.put(ruta, {'datos_panel': fila});
    case ModoAnular.ninguno:
      break;
  }
}

Future<void> eliminarRegistro(AccionesModulo a, AdminRegistro r) => Api.borrar('${a.ruta}/${r.idBackend}');

// ───────────────────────────── Ver detalle ─────────────────────────────

/// Nombres legibles de los campos del backend.
const _etiquetas = {
  'nombre': 'Nombre', 'nombre_categoria': 'Nombre', 'nombre_rol': 'Nombre', 'descripcion': 'Descripción',
  'estado': 'Estado', 'medida': 'Medida', 'stock': 'Stock', 'minimo': 'Stock mínimo', 'maximo': 'Stock máximo',
  'costo': 'Costo', 'precio': 'Precio', 'nombre_categoria_': 'Categoría', 'etiqueta': 'Etiqueta',
  'unidades_paquete': 'Unidades por paquete', 'contenido_unidad': 'Contenido', 'empaque': 'Empaque',
  'porcion': 'Porción', 'nit': 'NIT', 'telefono': 'Teléfono', 'correo': 'Correo', 'direccion': 'Dirección',
  'contacto': 'Contacto', 'tipo': 'Tipo', 'insumos': 'Insumos que vende', 'contacto_tipo_documento': 'Doc. del contacto',
  'contacto_documento': 'N° doc. del contacto', 'contacto_telefono': 'Teléfono del contacto',
  'contacto_correo': 'Correo del contacto', 'contacto_cargo': 'Cargo del contacto', 'tipo_documento': 'Tipo de documento',
  'documento': 'Documento', 'de_local': 'Compra en el local', 'roles': 'Roles', 'tipo_persona': 'Tipo de persona',
  'proveedor': 'Proveedor', 'fecha': 'Fecha', 'fecha_registro': 'Registrada', 'subtotal': 'Subtotal', 'iva': 'IVA',
  'total': 'Total', 'motivo_anulacion': 'Motivo de anulación', 'insumo': 'Insumo', 'cantidad': 'Cantidad',
  'motivo': 'Motivo', 'responsable': 'Responsable', 'observacion': 'Observación', 'cantidad_devuelta': 'Devuelto',
  'motivo_devolucion': 'Motivo de la devolución', 'fecha_creacion': 'Creado', 'barrio': 'Barrio',
  'direcciones': 'Direcciones', 'telefono_emergencia': 'Teléfono de emergencia',
};
const _dinero = {'costo', 'precio', 'subtotal', 'iva', 'total'};
const _ocultos = {
  'imagenes', 'ficha', 'datos_panel', 'fila', 'id_categoria', 'id_usuario', 'id_persona', 'id_proveedor',
  'id_compra', 'id_insumo_producto', 'id_perdida', 'id_rol', 'es_administrador_principal',
  'requiere_cambio_contrasena', 'tiene_ficha_tecnica', 'fecha_actualizacion', 'correo_personal',
};

/// Cantidades que se miden en la unidad del insumo (11.850 ml).
const _conMedida = {'stock', 'minimo', 'maximo', 'porcion', 'cantidad', 'cantidad_devuelta'};

String _formato(String clave, Object? v, [String medida = '']) {
  if (v == null) return '';
  if (v is bool) return v ? 'Sí' : 'No';
  if (v is num && _dinero.contains(clave)) return formatoPesos(v.round());
  if (v is num) {
    final n = formatoCantidad(v);
    return _conMedida.contains(clave) && medida.isNotEmpty ? '$n $medida' : n;
  }
  if (v is List) {
    return v.map((e) => e is Map ? (e['insumo'] ?? e['nombre'] ?? e.values.join(' ')).toString() : '$e').join(', ');
  }
  if (v is Map) return v.values.where((e) => e != null).join(' · ');
  final s = v.toString();
  if (clave == 'tipo' && (s == 'INSUMO' || s == 'PRODUCTO')) return s == 'INSUMO' ? 'Insumo' : 'Producto';
  if (clave == 'estado') {
    return switch (s) {
      'ACTIVO' => 'Activo', 'INACTIVO' => 'Inactivo', 'REGISTRADA' => 'Registrada', 'ANULADA' => 'Anulada',
      'DEVUELTA' => 'Devuelta', _ => s,
    };
  }
  // Fechas ISO → día/mes/año
  final f = DateTime.tryParse(s);
  if (f != null && s.length >= 10 && s.contains('-')) {
    final l = f.toLocal();
    return '${l.day}/${l.month}/${l.year}';
  }
  return s;
}

/// Las etiquetas de las filas del panel web (ventas, devoluciones, producción).
const Map<ModuloAdmin, Map<int, String>> _columnasFila = {
  ModuloAdmin.ventas: {
    0: 'Código', 1: 'Vendedor', 2: 'Cliente', 3: 'Fecha', 4: 'Tipo', 5: 'Método de pago', 6: 'Subtotal',
    7: 'Total', 8: 'Estado', 9: 'Pedido', 14: 'Motivo de anulación',
  },
  ModuloAdmin.devoluciones: {
    0: 'Código', 1: 'Venta', 2: 'Cliente', 3: 'Tipo', 4: 'Motivo', 5: 'Fecha', 8: 'Total devuelto', 9: 'Estado',
    10: 'Motivo de anulación',
  },
  ModuloAdmin.produccion: {
    0: 'Código', 1: 'Productos', 2: 'Cantidad', 3: 'Prioridad', 4: 'Fecha', 5: 'Hora', 8: 'Estado',
    9: 'Salida', 15: 'Pedido', 16: 'Observación',
  },
};
const Set<String> _filaDinero = {'Subtotal', 'Total', 'Total devuelto'};

/// Todo lo del registro, con nombres legibles (para el ojo «Ver detalle»).
List<(String, String)> detalleDe(ModuloAdmin modulo, AdminRegistro r) {
  final columnas = _columnasFila[modulo];
  final fila = r.datos['fila'];
  if (columnas != null && fila is List) {
    return [
      for (final e in columnas.entries)
        if (e.key < fila.length && '${fila[e.key] ?? ''}'.trim().isNotEmpty && !'${fila[e.key]}'.startsWith('['))
          (
            e.value,
            _filaDinero.contains(e.value) && fila[e.key] is num
                ? formatoPesos((fila[e.key] as num).round())
                : '${fila[e.key]}'
          ),
    ];
  }
  final salida = <(String, String)>[];
  for (final e in r.datos.entries) {
    if (_ocultos.contains(e.key) || e.key.startsWith('id_')) continue;
    final texto = _formato(e.key, e.value, '${r.datos['medida'] ?? ''}');
    if (texto.trim().isEmpty) continue;
    final etiqueta = e.key == 'nombre_categoria' && modulo != ModuloAdmin.categorias
        ? 'Categoría'
        : _etiquetas[e.key] ?? (e.key[0].toUpperCase() + e.key.substring(1).replaceAll('_', ' '));
    salida.add((etiqueta, texto));
  }
  // La ficha técnica completa de un producto
  final ficha = r.datos['ficha'];
  if (ficha is Map && ficha['ingredientes'] is List && (ficha['ingredientes'] as List).isNotEmpty) {
    salida.add((
      'Ficha técnica',
      [
        for (final i in (ficha['ingredientes'] as List).whereType<Map>())
          '${i['insumo']} ${_formato('cantidad', i['cantidad'])} ${i['medida'] ?? ''}'.trim()
      ].join('\n')
    ));
  }
  return salida;
}
