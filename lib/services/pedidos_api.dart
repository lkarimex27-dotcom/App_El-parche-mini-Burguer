import '../models/extras.dart';
import '../models/order.dart';
import '../models/product.dart';
import '../state/cart_model.dart';
import 'api.dart';

/// Un barrio con domicilio (GET /barrios). Sin tarifa = costo por confirmar:
/// el backend no recibe pedidos a domicilio ahí todavía.
class Barrio {
  final int id;
  final String nombre;
  final int? costo;
  final int? minutos;

  const Barrio({required this.id, required this.nombre, this.costo, this.minutos});
}

Future<List<Barrio>> cargarBarrios() async {
  final barrios = [
    for (final b in await Api.lista('/barrios'))
      Barrio(
        id: (b['id_barrio'] as num).toInt(),
        nombre: b['nombre'].toString(),
        costo: (b['costo_domicilio_cop'] as num?)?.round(),
        minutos: (b['tiempo_desplazamiento_minutos'] as num?)?.round(),
      ),
  ]..sort((a, b) => a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase()));
  return barrios;
}

/// Estado del backend → estado de la app. Un pago rechazado se ve como
/// rechazado aunque el pedido siga recibido.
OrderStatus estadoDesdeBackend(String? estado, {String? tipoEntrega, String? estadoPago}) {
  if (estadoPago == 'Rechazado' && estado != 'Cancelado') return OrderStatus.rechazado;
  switch (estado) {
    case 'Confirmado':
      return OrderStatus.aprobado;
    case 'En cocina':
      return OrderStatus.preparacion;
    case 'En camino':
      return tipoEntrega == 'domicilio' ? OrderStatus.enCamino : OrderStatus.listo;
    case 'Entregado':
      return OrderStatus.entregado;
    case 'Cancelado':
      return OrderStatus.cancelado;
    default: // Por confirmar, Recibido
      return OrderStatus.pendiente;
  }
}

String codigoPedido(int id) => 'PED-${id.toString().padLeft(4, '0')}';

/// Un pedido del backend como lo muestra la app.
Order pedidoDesdeBackend(Map<String, dynamic> p, {String? domiciliario}) {
  final id = (p['id_pedido'] as num).toInt();
  final tipo = p['tipo_entrega']?.toString();
  Product? delMenu(String nombre) {
    for (final m in demoProducts) {
      if (m.name.toLowerCase() == nombre.toLowerCase()) return m;
    }
    return null;
  }

  final lineas = <OrderLine>[];
  for (final it in (p['items'] as List? ?? const []).whereType<Map>()) {
    final nombre = it['producto'].toString();
    final detalle = (it['detalle'] as Map?) ?? const {};
    final adiciones = [
      for (final a in (detalle['adiciones'] as List? ?? const []).whereType<Map>())
        Extra(
          'a_${a['nombre']}',
          (a['cantidad'] as num? ?? 1) > 1 ? '${a['cantidad']}× ${a['nombre']}' : a['nombre'].toString(),
          precio: ((a['precio'] as num? ?? 0) * (a['cantidad'] as num? ?? 1)).round(),
        ),
    ];
    final unitario = (it['precio_unitario'] as num? ?? 0).round();
    final producto = delMenu(nombre);
    lineas.add(OrderLine(
      productId: producto?.id ?? '',
      nombre: nombre,
      categoria: producto?.category ?? '',
      imageAsset: producto?.imageAsset ?? '',
      imageUrl: producto?.imageUrl ?? '',
      cantidad: (it['cantidad'] as num? ?? 1).toInt(),
      // El backend da el unitario con las adiciones: el producto solo es lo demás
      precioBase: unitario - sumaExtras(adiciones),
      salsas: [for (final s in (detalle['salsas'] as List? ?? const [])) Extra('s_$s', s.toString())],
      adiciones: adiciones,
      nota: (detalle['nota'] ?? '').toString(),
    ));
  }

  final historial = [
    for (final h in (p['historial'] as List? ?? const []).whereType<Map>())
      OrderEvento(
        fecha: DateTime.tryParse(h['fecha'].toString())?.toLocal() ?? DateTime.now(),
        texto: h['estado'].toString(),
        estado: ['Recibido', 'Confirmado', 'En cocina', 'En camino', 'Entregado', 'Cancelado']
                .contains(h['estado'])
            ? estadoDesdeBackend(h['estado'].toString(), tipoEntrega: tipo)
            : null,
      ),
  ];
  final fecha = DateTime.tryParse(p['creado_en'].toString())?.toLocal() ?? DateTime.now();
  final rechazo = p['motivo_rechazo_pago']?.toString();
  return Order(
    id: codigoPedido(id),
    fecha: fecha,
    status: estadoDesdeBackend(p['estado']?.toString(),
        tipoEntrega: tipo, estadoPago: p['estado_pago']?.toString()),
    lineas: lineas,
    subtotal: (p['subtotal'] as num? ?? 0).round(),
    domicilio: (p['costo_domicilio_cop'] as num? ?? 0).round(),
    metodoPago: p['metodo_pago']?.toString() ?? '',
    cliente: (p['nombre_contacto'] ?? p['cliente'] ?? '').toString(),
    telefonoCliente: p['telefono_contacto']?.toString(),
    direccion: tipo == 'domicilio' ? p['direccion_entrega']?.toString() : null,
    note: rechazo == null || rechazo.isEmpty ? null : rechazo,
    historial: historial.isEmpty ? null : historial,
    idBackend: id,
    estadoPago: p['estado_pago']?.toString(),
    abono: (p['abono'] as num? ?? 0).round(),
    estadoBackend: p['estado']?.toString(),
    pagoMixto: p['pago_mixto'] == true,
    comprobantes: [
      for (final c in (p['comprobantes'] as List? ?? const []).whereType<Map>()) c.cast<String, dynamic>()
    ],
    domiciliarioId: domiciliario,
  );
}

/// Los pedidos del cliente con su estado real (GET /pedidos/mios).
Future<List<Order>> misPedidos() async {
  return [for (final p in await Api.lista('/pedidos/mios')) pedidoDesdeBackend(p)];
}

/// Crea el pedido en el backend con lo que hay en el carrito. El backend
/// recalcula precios, domicilio y reglas de pago: si algo no cuadra responde
/// con el motivo (producto agotado, abono del 50%, barrio sin tarifa…).
Future<Order> crearPedido({
  required CartModel carrito,
  required String nombre,
  required String telefono,
  required bool aDomicilio,
  required String direccion,
  Barrio? barrio,
  required String pago,
  String? comprobanteDataUrl,
  int? valorTransferido,
  bool comprobanteDudoso = false,
  String? notas,
}) async {
  final data = await Api.post('/pedidos', {
    'nombre': nombre.trim(),
    'telefono': telefono.trim(),
    'tipo_entrega': aDomicilio ? 'domicilio' : 'recoger',
    'direccion': aDomicilio ? direccion.trim() : 'Recoge en el local',
    if (aDomicilio && barrio != null) 'id_barrio': barrio.id,
    'pago': pago,
    if (comprobanteDataUrl != null) 'comprobante': comprobanteDataUrl,
    if (comprobanteDataUrl != null && valorTransferido != null) 'valor_pago': valorTransferido,
    // No pareció un comprobante y el cliente lo envió igual: el panel lo avisa
    if (comprobanteDataUrl != null && comprobanteDudoso) 'comprobante_dudoso': true,
    if (notas != null && notas.trim().isNotEmpty) 'notas': notas.trim(),
    'items': [
      for (final l in carrito.lineas)
        {
          'producto': l.product.name,
          'cantidad': l.cantidad,
          'salsas': [for (final s in l.salsas) s.nombre],
          'adiciones': [for (final a in l.adiciones) {'nombre': a.nombre, 'cantidad': l.cantidadDe(a)}],
          if (l.nota.trim().isNotEmpty) 'nota': l.nota.trim(),
        }
    ],
  }) as Map;
  return pedidoDesdeBackend(data.cast<String, dynamic>());
}

/// Los domicilios que le tocan al repartidor: los que van en camino o se
/// preparan (para saber qué viene) y los entregados recientes (su historial).
/// El backend no asigna repartidor: todos ven los domicilios del negocio.
Future<List<Order>> entregasDelRepartidor(String correo) async {
  const activos = ['Confirmado', 'En cocina', 'En camino'];
  final pedidos = [
    for (final p in await Api.lista('/pedidos'))
      if (p['tipo_entrega'] == 'domicilio' &&
          (activos.contains(p['estado']) || p['estado'] == 'Entregado'))
        pedidoDesdeBackend(p, domiciliario: correo),
  ]..sort((a, b) => b.fecha.compareTo(a.fecha));
  final entregados = pedidos.where((p) => p.status == OrderStatus.entregado).take(40).toSet();
  return [for (final p in pedidos) if (p.status != OrderStatus.entregado || entregados.contains(p)) p];
}

/// El repartidor entrega y cobra lo que faltaba: el efectivo recibido o la foto
/// del comprobante. El backend deja el pedido «Entregado» y «Pagado».
Future<void> entregarEnBackend(Order pedido, {int? efectivo, String? fotoDataUrl}) async {
  if (pedido.idBackend == null) throw const ApiError(0, 'Este pedido no está en el servidor.');
  await Api.post('/pedidos/${pedido.idBackend}/entrega', {
    if (efectivo != null) 'efectivo': efectivo,
    if (fotoDataUrl != null) 'foto': fotoDataUrl,
  });
}

// ───────────────────── Panel: estado y pago del pedido ─────────────────────

/// Los pasos del pedido en el backend (solo hacia adelante).
const kFlujoPedido = ['Por confirmar', 'Recibido', 'Confirmado', 'En cocina', 'En camino', 'Entregado'];

/// El paso que sigue (null si ya terminó o está cancelado).
String? siguienteEstado(Order p) {
  final i = kFlujoPedido.indexOf(p.estadoBackend ?? 'Recibido');
  return i < 0 || i >= kFlujoPedido.length - 1 ? null : kFlujoPedido[i + 1];
}

/// Contraentrega a domicilio (o la parte en efectivo de un pago mixto): lo
/// cobra el domiciliario al entregar; el panel solo lo marca si pagó en el local.
bool cobraEnPuerta(Order p) => p.direccion != null && (p.metodoPago == 'Efectivo' || p.pagoMixto);

/// El backend avanza el pedido: al confirmarlo crea su orden de producción y
/// en cocina descuenta los insumos (las mismas reglas del panel web).
Future<void> avanzarPedidoEnBackend(Order p, String estado) =>
    Api.post('/pedidos/${p.idBackend}/estado', {'estado': estado});

/// Aprueba el comprobante con lo que llegó: queda «Pagado» (y nace su venta)
/// o «Abonado» si cubre solo el abono.
Future<void> aprobarPagoEnBackend(Order p, int valorRecibido) =>
    Api.patch('/pedidos/${p.idBackend}', {'valor_recibido': valorRecibido});

Future<void> rechazarPagoEnBackend(Order p, String motivo) => Api.patch('/pedidos/${p.idBackend}', {
      'estado_pago': 'Rechazado',
      'motivo_rechazo_pago': motivo.trim(),
      'produccion_autorizada': false,
    });

/// Lo deja «Pagado» (y el backend crea su venta). Si lo iba a cobrar el
/// domiciliario, es porque el cliente pagó en el local.
Future<void> marcarPagadoEnBackend(Order p) => Api.patch('/pedidos/${p.idBackend}', {
      'estado_pago': 'Pagado',
      if (cobraEnPuerta(p)) 'pagado_en_local': true,
    });
