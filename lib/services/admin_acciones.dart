import 'dart:convert';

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

/// opcion: se elige de [CampoEditable.opciones]; categoriaInsumo: de las
/// categorías de insumos del backend (se manda su id).
enum TipoCampo { texto, entero, decimal, telefono, correo, largo, opcion, categoriaInsumo }

class CampoEditable {
  final String clave;
  final String etiqueta;
  final TipoCampo tipo;
  final bool obligatorio;
  final List<String> opciones;
  const CampoEditable(this.clave, this.etiqueta,
      {this.tipo = TipoCampo.texto, this.obligatorio = false, this.opciones = const []});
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

/// Crear desde la app: solo lo pequeño (como en la web, con los mismos datos).
class CrearModulo {
  final String ruta;
  final List<CampoEditable> campos;
  /// Lo que se manda siempre (estado, stock 0…).
  final Map<String, Object?> fijos;
  final String aviso;
  const CrearModulo(this.ruta, this.campos, {this.fijos = const {}, this.aviso = ''});
}

const kTiposDocumento = ['Cédula de Ciudadanía', 'Cédula Extranjería', 'NIT', 'Pasaporte'];

const Map<ModuloAdmin, CrearModulo> crearPorModulo = {
  ModuloAdmin.categorias: CrearModulo('/categorias-productos', [
    CampoEditable('nombre_categoria', 'Nombre', obligatorio: true),
    CampoEditable('descripcion', 'Descripción', tipo: TipoCampo.largo),
  ], fijos: {'estado': 'ACTIVO'}),
  ModuloAdmin.proveedores: CrearModulo('/proveedores', [
    CampoEditable('nombre', 'Nombre', obligatorio: true),
    CampoEditable('nit', 'NIT'),
    CampoEditable('telefono', 'Teléfono', tipo: TipoCampo.telefono),
    CampoEditable('correo', 'Correo', tipo: TipoCampo.correo),
    CampoEditable('direccion', 'Dirección'),
    CampoEditable('contacto', 'Persona de contacto'),
  ], fijos: {'estado': 'ACTIVO'}),
  ModuloAdmin.clientes: CrearModulo('/clientes', [
    CampoEditable('nombre', 'Nombre', obligatorio: true),
    CampoEditable('tipo_documento', 'Tipo de documento', tipo: TipoCampo.opcion, opciones: kTiposDocumento),
    CampoEditable('documento', 'Documento (6 a 10 caracteres)'),
    CampoEditable('telefono', 'Teléfono', tipo: TipoCampo.telefono),
    CampoEditable('correo', 'Correo', tipo: TipoCampo.correo),
    CampoEditable('direccion', 'Dirección'),
  ], aviso: 'Con correo se le crea su cuenta y le llega una contraseña provisional.'),
  // Lo mismo que manda la web al crear un insumo: el stock y el costo entran con las compras
  ModuloAdmin.inventario: CrearModulo('/insumos', [
    CampoEditable('nombre', 'Nombre', obligatorio: true),
    CampoEditable('id_categoria', 'Categoría', tipo: TipoCampo.categoriaInsumo, obligatorio: true),
    CampoEditable('medida', 'Medida', tipo: TipoCampo.opcion, opciones: ['g', 'ml', 'und'], obligatorio: true),
    CampoEditable('minimo', 'Stock mínimo', tipo: TipoCampo.entero),
  ], fijos: {'costo': 0, 'stock': 0, 'tiene_ficha_tecnica': false, 'estado': 'ACTIVO'},
      aviso: 'El stock y el costo entran con las compras. Su ficha técnica se arma en la web.'),
};

/// Las categorías de insumos (nombre → id) para el formulario de crear.
Future<Map<String, int>> categoriasDeInsumos() async => {
      for (final c in await Api.lista('/categorias-insumos'))
        if (c['estado'] != 'INACTIVO' && c['id_categoria'] is int) '${c['nombre_categoria']}': c['id_categoria'] as int,
    };

/// Crea el registro: los campos escritos (vacíos no se mandan) y los fijos.
Future<void> crearRegistro(CrearModulo m, Map<String, Object?> valores) async {
  final cuerpo = <String, Object?>{...m.fijos};
  for (final c in m.campos) {
    final v = valores[c.clave];
    if (v is String) {
      final convertido = _convertir(c, v);
      if (convertido == null || (convertido is String && convertido.isEmpty)) continue;
      cuerpo[c.clave] = convertido;
    } else if (v != null) {
      cuerpo[c.clave] = v;
    }
  }
  await Api.post(m.ruta, cuerpo);
}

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

// ───────────────────────────── El ojo: «Ver detalle» ─────────────────────────────

/// Un dato del detalle y la sección en la que va (Información, Contacto,
/// Inventario, Valores, Novedades).
class CampoDetalle {
  final String grupo;
  final String etiqueta;
  final String valor;
  const CampoDetalle(this.grupo, this.etiqueta, this.valor);
}

/// Una línea de una compra, venta, devolución u orden: «2 × Mini» y su valor.
/// [adicion] = va debajo de la línea anterior (una adición de ese producto).
class LineaDetalle {
  final String nombre;
  final String cantidad;
  final String nota;
  final int? valor;
  final bool adicion;
  const LineaDetalle(this.nombre, this.cantidad, {this.nota = '', this.valor, this.adicion = false});
}

/// Un insumo de la ficha técnica con su costo (null: su unidad no se convierte).
class IngredienteFicha {
  final String insumo;
  final double cantidad;
  final String medida;
  final double? costo;
  const IngredienteFicha(this.insumo, this.cantidad, this.medida, this.costo);
}

/// La ficha técnica como en la web: insumos, costo por unidad y pasos.
class FichaDetalle {
  final String nombre;
  final String version;
  final List<IngredienteFicha> ingredientes;
  final List<String> pasos;
  const FichaDetalle(this.nombre, this.version, this.ingredientes, this.pasos);

  double get costoTotal => ingredientes.fold(0.0, (s, i) => s + (i.costo ?? 0));
  bool get faltanCostos => ingredientes.any((i) => i.costo == null);
}

/// Todo lo que muestra el ojo de un registro.
class DetalleRegistro {
  final List<CampoDetalle> campos;
  final String tituloLineas;
  final List<LineaDetalle> lineas;
  final int? totalLineas;
  final List<(String, String)> historial;
  final FichaDetalle? ficha;
  final int? precio;
  final String imagen;
  /// Stock, mínimo y máximo de un insumo (para la barra), en su medida.
  final (double, double, double?, String)? stock;
  const DetalleRegistro({
    this.campos = const [],
    this.tituloLineas = '',
    this.lineas = const [],
    this.totalLineas,
    this.historial = const [],
    this.ficha,
    this.precio,
    this.imagen = '',
    this.stock,
  });
}

/// Las columnas de las filas del panel web (ventas, devoluciones, producción)
/// con su sección. El estado va en el encabezado y las líneas aparte.
const Map<ModuloAdmin, List<(int, String, String)>> _columnasFila = {
  ModuloAdmin.ventas: [
    (0, 'Código', 'Información'), (9, 'Pedido', 'Información'), (2, 'Cliente', 'Información'),
    (1, 'Vendedor', 'Información'), (3, 'Fecha', 'Información'), (4, 'Tipo', 'Información'),
    (10, 'Estado del pedido', 'Información'), (5, 'Método de pago', 'Valores'), (6, 'Subtotal', 'Valores'),
    (7, 'Total', 'Valores'), (14, 'Motivo de anulación', 'Novedades'),
  ],
  // [0 código, 1 venta, 2 cliente, 3 comentario, 4 tipo, 5 fecha, 6 productos, 7 id, 8 total, 9 estado, 10 motivo de anulación]
  ModuloAdmin.devoluciones: [
    (0, 'Código', 'Información'), (1, 'Venta', 'Información'), (2, 'Cliente', 'Información'),
    (4, 'Tipo', 'Información'), (5, 'Fecha', 'Información'), (3, 'Motivo', 'Información'),
    (8, 'Total devuelto', 'Valores'), (10, 'Motivo de anulación', 'Novedades'),
  ],
  ModuloAdmin.produccion: [
    (0, 'Código', 'Información'), (15, 'Pedido', 'Información'), (2, 'Cantidad', 'Información'),
    (3, 'Prioridad', 'Información'), (4, 'Fecha', 'Información'), (5, 'Hora', 'Información'),
    (9, 'Salida', 'Información'), (16, 'Observación', 'Novedades'),
  ],
};
const Set<String> _filaDinero = {'Subtotal', 'Total', 'Total devuelto'};
/// Dónde está la lista de productos en cada fila del panel.
const Map<ModuloAdmin, int> _lineasFila = {
  ModuloAdmin.ventas: 11,
  ModuloAdmin.devoluciones: 6,
  ModuloAdmin.produccion: 13,
};

String _grupoDe(String clave) {
  if (clave.startsWith('contacto') ||
      const {'telefono', 'correo', 'direccion', 'direcciones', 'telefono_emergencia', 'barrio'}.contains(clave)) {
    return 'Contacto';
  }
  if (const {'medida', 'stock', 'minimo', 'maximo', 'unidades_paquete', 'contenido_unidad', 'empaque', 'porcion'}
      .contains(clave)) {
    return 'Inventario';
  }
  if (_dinero.contains(clave)) return 'Valores';
  if (const {'motivo_anulacion', 'motivo_devolucion', 'cantidad_devuelta'}.contains(clave)) return 'Novedades';
  return 'Información';
}

double _num(Object? v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;

/// Los datos del registro con nombres claros, por sección (para el ojo).
List<CampoDetalle> camposDe(ModuloAdmin modulo, AdminRegistro r) {
  final columnas = _columnasFila[modulo];
  final fila = r.datos['fila'];
  if (columnas != null && fila is List) {
    return [
      for (final (i, etiqueta, grupo) in columnas)
        if (i < fila.length && '${fila[i] ?? ''}'.trim().isNotEmpty && !'${fila[i]}'.startsWith('['))
          CampoDetalle(
            grupo,
            etiqueta,
            _filaDinero.contains(etiqueta) && fila[i] is num ? formatoPesos((fila[i] as num).round()) : '${fila[i]}',
          ),
    ];
  }
  final salida = <CampoDetalle>[];
  for (final e in r.datos.entries) {
    // El estado va en el encabezado y las líneas de una compra, en su tabla
    if (_ocultos.contains(e.key) || e.key.startsWith('id_') || e.key == 'estado' || e.key == 'detalles') continue;
    // Un costo o precio en 0 no dice nada (un insumo no tiene precio de venta)
    if (const {'costo', 'precio'}.contains(e.key) && _num(e.value) == 0) continue;
    // Un producto no lleva stock propio (sale de su ficha): su «0» no dice nada
    if (modulo != ModuloAdmin.inventario && const {'stock', 'minimo', 'maximo'}.contains(e.key) && _num(e.value) == 0) {
      continue;
    }
    // Con ficha, el precio ya está arriba junto al costo y la ganancia
    if (e.key == 'precio' && ((r.datos['ficha'] as Map?)?['ingredientes'] as List?)?.isNotEmpty == true) continue;
    // Un insumo muestra su stock, mínimo y máximo (en su medida) en la tarjeta de arriba
    if (modulo == ModuloAdmin.inventario && const {'stock', 'minimo', 'maximo', 'medida'}.contains(e.key)) continue;
    final texto = _formato(e.key, e.value, '${r.datos['medida'] ?? ''}');
    if (texto.trim().isEmpty) continue;
    // El nombre ya es el título del detalle
    if (const {'nombre', 'nombre_rol', 'insumo'}.contains(e.key) && texto.toLowerCase() == r.titulo.toLowerCase()) {
      continue;
    }
    final etiqueta = e.key == 'nombre_categoria' && modulo != ModuloAdmin.categorias
        ? 'Categoría'
        : _etiquetas[e.key] ?? (e.key[0].toUpperCase() + e.key.substring(1).replaceAll('_', ' '));
    salida.add(CampoDetalle(_grupoDe(e.key), etiqueta, texto));
  }
  return salida;
}

/// Lo mismo, en pares (etiqueta, valor).
List<(String, String)> detalleDe(ModuloAdmin modulo, AdminRegistro r) =>
    [for (final c in camposDe(modulo, r)) (c.etiqueta, c.valor)];

/// Los pasos de la preparación: la web los guarda como lista JSON; los
/// antiguos son un texto con un paso por renglón («1. se mezcla…»).
List<String> pasosDePreparacion(Object? preparacion) {
  final texto = '${preparacion ?? ''}'.trim();
  if (texto.isEmpty) return const [];
  try {
    final lista = jsonDecode(texto);
    if (lista is List) return [for (final p in lista) '$p'.trim()].where((p) => p.isNotEmpty).toList();
  } catch (_) {
    // Texto de antes: un paso por renglón
  }
  return texto
      .split(RegExp(r'\r?\n'))
      .map((p) => p.trim().replaceFirst(RegExp(r'^\d+\s*[.)-]\s*'), ''))
      .where((p) => p.isNotEmpty)
      .toList();
}

const _factor = {'g': ('masa', 1.0), 'kg': ('masa', 1000.0), 'ml': ('volumen', 1.0), 'L': ('volumen', 1000.0)};

/// [cantidad] en [de] llevada a la unidad del insumo [a] (50 g de algo que se
/// compra por kg = 0,05). Con paquete: 2 und de un paquete de 15 = 2/15 paq.
/// null si no se puede convertir (una «cucharada» de algo comprado por kg).
double? cantidadEnUnidad(double cantidad, String de, String a, {double? paquete, String unidadPaquete = 'und'}) {
  if (de.trim().toLowerCase() == a.trim().toLowerCase()) return cantidad;
  if (paquete != null && paquete > 0) {
    if (a.trim() == 'paq') {
      final dentro = cantidadEnUnidad(cantidad, de, unidadPaquete);
      return dentro == null ? null : dentro / paquete;
    }
    if (de.trim() == 'paq') return cantidadEnUnidad(cantidad * paquete, unidadPaquete, a);
  }
  final x = _factor[de.trim()];
  final y = _factor[a.trim()];
  return x != null && y != null && x.$1 == y.$1 ? cantidad * x.$2 / y.$2 : null;
}

/// La ficha técnica de un producto (o de un insumo preparado), con el costo de
/// cada insumo a su último precio de compra, como la calcula la web.
FichaDetalle? fichaDe(AdminRegistro r, List<AdminRegistro> insumos) {
  final ficha = r.datos['ficha'];
  if (ficha is! Map) return null;
  final ingredientes = (ficha['ingredientes'] as List? ?? const []).whereType<Map>().toList();
  final pasos = pasosDePreparacion(ficha['preparacion']);
  if (ingredientes.isEmpty && pasos.isEmpty) return null;
  Map<String, dynamic>? insumoLlamado(String nombre) {
    for (final i in insumos) {
      final n = '${i.datos['nombre'] ?? i.titulo}';
      if (n.toLowerCase().trim() == nombre.toLowerCase().trim()) return i.datos;
    }
    return null;
  }

  return FichaDetalle(
    '${ficha['nombre'] ?? ''}'.trim(),
    '${ficha['version'] ?? ''}'.trim().isEmpty ? 'v1.0' : '${ficha['version']}'.trim(),
    [
      for (final i in ingredientes)
        () {
          final nombre = '${i['insumo'] ?? ''}';
          final cantidad = _num(i['cantidad']);
          final medida = '${i['medida'] ?? 'und'}';
          final insumo = insumoLlamado(nombre);
          double? costo;
          if (insumo != null) {
            final enSuUnidad = cantidadEnUnidad(cantidad, medida, '${insumo['medida'] ?? medida}',
                paquete: _num(insumo['unidades_paquete']) > 0 ? _num(insumo['unidades_paquete']) : null,
                unidadPaquete: '${insumo['contenido_unidad'] ?? 'und'}');
            costo = enSuUnidad == null ? null : enSuUnidad * _num(insumo['costo']);
          }
          return IngredienteFicha(nombre, cantidad, medida, costo);
        }(),
    ],
    pasos,
  );
}

List<Map> _jsonLista(Object? v) {
  try {
    final l = v is String ? jsonDecode(v) : v;
    return l is List ? l.whereType<Map>().toList() : const [];
  } catch (_) {
    return const [];
  }
}

/// Todo lo que muestra el ojo: datos por sección, líneas, historial, ficha.
DetalleRegistro detalleRegistro(ModuloAdmin modulo, AdminRegistro r, {List<AdminRegistro> insumos = const []}) {
  final d = r.datos;
  final fila = d['fila'];
  var lineas = <LineaDetalle>[];
  var tituloLineas = '';
  int? total;
  var historial = <(String, String)>[];

  if (modulo == ModuloAdmin.compras && d['detalles'] is List) {
    tituloLineas = 'Insumos comprados';
    lineas = [
      for (final l in (d['detalles'] as List).whereType<Map>())
        LineaDetalle(
          '${l['insumo'] ?? ''}',
          '${formatoCantidad(_num(l['cantidad']))} ${l['medida'] ?? ''}'.trim(),
          nota: [
            if ('${l['empaque'] ?? ''}'.isNotEmpty) '${l['empaque']}',
            if (_num(l['costo_unitario']) > 0) 'a ${formatoPesos(_num(l['costo_unitario']).round())} c/u',
          ].join(' · '),
          valor: _num(l['subtotal']).round(),
        ),
    ];
  }

  final i = _lineasFila[modulo];
  if (i != null && fila is List && i < fila.length) {
    tituloLineas = modulo == ModuloAdmin.devoluciones
        ? 'Productos devueltos'
        : modulo == ModuloAdmin.produccion
            ? 'Qué se prepara'
            : 'Productos vendidos';
    final crudas = _jsonLista(fila[i]);
    var suma = 0;
    for (final l in crudas) {
      final cantidad = _num(l['quantity']);
      final precio = _num(l['unitPrice']);
      final valor = precio > 0 ? (cantidad * precio).round() : null;
      suma += valor ?? 0;
      final salsas = (l['sauces'] as List? ?? const []).map((s) => '$s').where((s) => s.isNotEmpty).toList();
      lineas.add(LineaDetalle(
        '${l['product'] ?? l['name'] ?? ''}',
        '${formatoCantidad(cantidad)}${l['unit'] != null ? ' ${l['unit']}' : ' ×'}',
        nota: [
          if (salsas.isNotEmpty) 'Salsas: ${salsas.join(', ')}',
          if ('${l['note'] ?? ''}'.trim().isNotEmpty) 'Nota: ${'${l['note']}'.trim()}',
        ].join('\n'),
        valor: valor,
        adicion: l['parentId'] != null,
      ));
    }
    // Solo la devolución no trae su total (en ventas y compras está en «Valores», con domicilio e IVA)
    if (modulo == ModuloAdmin.devoluciones && suma > 0) total = suma;
    if (modulo == ModuloAdmin.produccion && fila.length > 12) {
      historial = [
        for (final h in _jsonLista(fila[12])) ('${h['status'] ?? ''}', '${h['date'] ?? ''} ${h['time'] ?? ''}'.trim()),
      ];
    }
  }

  final imagenes = d['imagenes'];
  final esInsumo = modulo == ModuloAdmin.inventario;
  return DetalleRegistro(
    campos: camposDe(modulo, r),
    tituloLineas: tituloLineas,
    lineas: lineas,
    totalLineas: total,
    historial: historial,
    ficha: fichaDe(r, insumos),
    precio: _num(d['precio']) > 0 ? _num(d['precio']).round() : null,
    imagen: imagenes is List && imagenes.isNotEmpty ? Api.imagen('${imagenes.first}') : '',
    stock: esInsumo && d['stock'] != null
        ? (_num(d['stock']), _num(d['minimo']), d['maximo'] == null ? null : _num(d['maximo']), '${d['medida'] ?? 'und'}')
        : null,
  );
}
