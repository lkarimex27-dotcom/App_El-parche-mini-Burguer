import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../models/order.dart';
import '../../models/precio.dart';
import '../../models/product.dart';
import '../../state/app_scope.dart';
import '../../state/orders_model.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_form_field.dart';
import '../../widgets/app_image.dart';
import '../../widgets/logo_pago.dart';
import '../../services/api.dart';
import '../../services/pedidos_api.dart';
import '../../services/enlaces.dart';
import '../../widgets/order_status_badge.dart';
import '../../widgets/primary_button.dart';
import '../models/permisos.dart';
import '../widgets/admin_card.dart';

/// Detalle administrativo del pedido: todo lo que el cliente eligió, más
/// las acciones del negocio (aprobar, rechazar, avanzar el estado).
class AdminPedidoDetalleScreen extends StatelessWidget {
  final Order pedido;
  const AdminPedidoDetalleScreen({super.key, required this.pedido});

  @override
  Widget build(BuildContext context) {
    // Escucha al modelo: al cambiar el estado, la pantalla se repinta. Con
    // datos reales se lee la versión más nueva (la lista se recarga sola).
    final pedidos = AppScope.pedidos(context);
    final pedido = pedidos.porId(this.pedido.id) ?? this.pedido;
    final rol = AppScope.usuario(context).rol;
    // Avanzar el pedido (ponerlo en preparación, marcarlo listo) es del
    // día a día y lo hace quien cocina. Aprobar o rechazar uno grande es
    // decisión de plata, así que se pide el permiso de editar, que solo
    // tiene el administrador.
    final puedeMover = puede(rol, ModuloAdmin.pedidos, Permiso.cambiarEstado);
    final puedeAprobar = puede(rol, ModuloAdmin.pedidos, Permiso.editar);

    return Scaffold(
      backgroundColor: AppColors.crema,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.carbon),
        title: Text('Pedido ${pedido.codigo}',
            style: AppTextStyles.heading(size: 16)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          // ── Estado y aprobación ──
          AdminCard(
            borde: pedido.requiereAprobacion ? AppColors.mostaza : null,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(child: OrderStatusBadge(status: pedido.status)),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        pedido.fechaTexto,
                        textAlign: TextAlign.right,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.body(
                            size: 11.5, color: AppColors.muted),
                      ),
                    ),
                  ],
                ),
                if (pedido.note != null) ...[
                  const SizedBox(height: 10),
                  Text(pedido.note!,
                      style: AppTextStyles.body(
                          size: 12, color: pedido.status.color)),
                ],
                if (pedido.idBackend != null) ...[
                  // Pedido real: se mueve en el backend, con las reglas del panel web
                  const SizedBox(height: 12),
                  AccionesPedidoReal(pedido: pedido),
                ] else if (pedido.requiereAprobacion) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Supera los ${formatoPesos(kMontoAprobacion)}, así que necesita tu visto '
                    'bueno antes de pasar a producción.',
                    style: AppTextStyles.body(size: 12, color: AppColors.muted),
                  ),
                  const SizedBox(height: 12),
                  if (puedeAprobar)
                    Row(
                      children: [
                        Expanded(
                          child: PrimaryButton(
                            label: 'Aprobar',
                            color: AppColors.verde,
                            onPressed: () => _aprobar(context, pedidos),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: PrimaryButton(
                            label: 'Rechazar',
                            color: Colors.white,
                            colorTexto: AppColors.tomate,
                            onPressed: () => _rechazar(context, pedidos),
                          ),
                        ),
                      ],
                    )
                  else
                    Text('Tu rol no puede aprobar pedidos.',
                        style: AppTextStyles.body(
                            size: 12, color: AppColors.tomate)),
                ] else if (puedeMover && !pedido.estaCerrado) ...[
                  const SizedBox(height: 12),
                  _SiguientePaso(pedido: pedido, pedidos: pedidos),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),

          // ── Cliente y entrega ──
          const TituloSeccion(titulo: 'Cliente y entrega'),
          AdminCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Fila(
                  etiqueta: 'Recibe',
                  valor: pedido.cliente.isEmpty ? '—' : pedido.cliente,
                ),
                if (pedido.telefonoCliente != null && pedido.telefonoCliente!.isNotEmpty)
                  _Fila(etiqueta: 'Teléfono', valor: pedido.telefonoCliente!),
                _Fila(
                  etiqueta: 'Entrega',
                  valor: pedido.direccion ?? 'Recoge en el local',
                ),
                const SizedBox(height: 6),
                // Contactar al cliente o ubicar la dirección sin copiar nada
                Wrap(spacing: 8, runSpacing: 8, children: [
                  if (pedido.telefonoCliente != null && pedido.telefonoCliente!.isNotEmpty)
                    _BotonContacto(
                      icono: Icons.call_rounded,
                      texto: 'Llamar',
                      onTap: () => Enlaces.llamarNumero(context, pedido.telefonoCliente!),
                    ),
                  if (pedido.direccion != null)
                    _BotonContacto(
                      icono: Icons.map_outlined,
                      texto: 'Ver en el mapa',
                      onTap: () => Enlaces.abrirMaps(context, pedido.direccion!),
                    ),
                ]),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // ── Pago ──
          const TituloSeccion(titulo: 'Pago'),
          AdminCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  LogoPago(metodo: pedido.metodoPago, tamano: 38),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(pedido.metodoPago, style: AppTextStyles.heading(size: 14)),
                      if (pedido.estadoPago != null)
                        Text(pedido.estadoPago!, style: AppTextStyles.body(size: 12, color: AppColors.muted)),
                    ]),
                  ),
                  if (pedido.estadoPago != null)
                    Text(
                      pedido.porCobrar == 0 ? 'Pagado' : 'Falta ${formatoPesos(pedido.porCobrar)}',
                      style: AppTextStyles.heading(
                          size: 13, color: pedido.porCobrar == 0 ? AppColors.verde : AppColors.tomate),
                    ),
                ]),
                if (pedido.abono > 0) ...[
                  const SizedBox(height: 8),
                  _Fila(etiqueta: 'Abonado', valor: formatoPesos(pedido.abono)),
                ],
                if (pedido.comprobante != null)
                  _Fila(etiqueta: 'Comprobante', valor: pedido.comprobante!),
                if (pedido.idBackend != null && pedido.comprobantes.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text('Comprobantes (${pedido.comprobantes.length})', style: AppTextStyles.heading(size: 12.5)),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 150,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: pedido.comprobantes.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 10),
                      itemBuilder: (context, i) => _Comprobante(
                        idPedido: pedido.idBackend!,
                        datos: pedido.comprobantes[i],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),

          // ── Productos ──
          TituloSeccion(titulo: 'Productos (${pedido.itemCount})'),
          ...pedido.lineas.map((l) => _LineaPedido(linea: l)),

          const SizedBox(height: 6),
          AdminCard(
            child: Column(
              children: [
                _Fila(
                    etiqueta: '${pedido.itemCount} productos',
                    valor: formatoPesos(pedido.subtotal)),
                _Fila(
                    etiqueta: 'Domicilio',
                    valor: formatoPesos(pedido.domicilio)),
                const Divider(height: 18, color: AppColors.borde),
                Row(
                  children: [
                    Text('Total', style: AppTextStyles.heading(size: 14)),
                    const Spacer(),
                    Text(formatoPesos(pedido.total),
                  style: AppTextStyles.heading(size: 17, color: AppColors.verde)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // ── Historial ──
          const TituloSeccion(titulo: 'Historial'),
          AdminCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < pedido.historial.length; i++)
                  _PasoHistorial(
                    evento: pedido.historial[i],
                    esUltimo: i == pedido.historial.length - 1,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _aprobar(BuildContext context, OrdersModel pedidos) {
    final messenger = ScaffoldMessenger.of(context);
    pedidos.cambiarEstado(pedido, OrderStatus.aprobado);
    avisarExitoEn(messenger,
        'Pedido ${pedido.codigo} aprobado. Ya puede pasar a producción.');
  }

  Future<void> _rechazar(BuildContext context, OrdersModel pedidos) async {
    final motivo = await _pedirMotivo(context);
    if (motivo == null) return;
    if (!context.mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    pedidos.cambiarEstado(pedido, OrderStatus.rechazado, nota: motivo);
    avisarExitoEn(messenger, 'Pedido ${pedido.codigo} rechazado.');
  }

  /// Rechazar sin decir por qué deja al cliente sin explicación, así que
  /// el motivo es obligatorio.
  Future<String?> _pedirMotivo(BuildContext context) {
    final controller = TextEditingController();

    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        title: Text('¿Por qué se rechaza?',
            style: AppTextStyles.heading(size: 15)),
        content: TextField(
          controller: controller,
          autofocus: true,
          style: AppTextStyles.body(size: 13),
          decoration: campoDecoration(
            hint: 'Motivo (ej: comprobante no válido)',
            obligatorio: true,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text('Cancelar', style: AppTextStyles.body(size: 12.5)),
          ),
          TextButton(
            onPressed: () {
              final texto = controller.text.trim();
              if (texto.isEmpty) {
                avisarCamposIncompletos(context, 'Escribe el motivo');
                return;
              }
              Navigator.of(context).pop(texto);
            },
            child: Text('Rechazar',
                style:
                    AppTextStyles.heading(size: 12.5, color: AppColors.tomate)),
          ),
        ],
      ),
    );
  }
}

/// Botón que mueve el pedido al siguiente estado lógico.
class _SiguientePaso extends StatelessWidget {
  final Order pedido;
  final OrdersModel pedidos;

  const _SiguientePaso({required this.pedido, required this.pedidos});

  /// A dónde sigue cada estado. `null` = no hay siguiente automático.
  OrderStatus? get _siguiente {
    switch (pedido.status) {
      case OrderStatus.pendiente:
        return OrderStatus.aprobado;
      case OrderStatus.aprobado:
        return OrderStatus.preparacion;
      case OrderStatus.preparacion:
        return OrderStatus.listo;
      case OrderStatus.listo:
        return OrderStatus.enLocal;
      case OrderStatus.enLocal:
        return OrderStatus.enCamino;
      case OrderStatus.enCamino:
        return OrderStatus.entregado;
      case OrderStatus.entregado:
      case OrderStatus.rechazado:
      case OrderStatus.cancelado:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final siguiente = _siguiente;
    if (siguiente == null) return const SizedBox.shrink();

    return PrimaryButton(
      label: 'Marcar como ${siguiente.label.toLowerCase()}',
      onPressed: () {
        final messenger = ScaffoldMessenger.of(context);
        pedidos.cambiarEstado(pedido, siguiente);
        avisarExitoEn(messenger, 'Pedido ${pedido.codigo}: ${siguiente.label}');
      },
    );
  }
}

class _LineaPedido extends StatelessWidget {
  final OrderLine linea;
  const _LineaPedido({required this.linea});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AdminCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppImage(
                  linea.imageAsset,
                  fallbackUrl: linea.imageUrl,
                  placeholderIcon: iconoDeCategoria(linea.categoria),
                  width: 48,
                  height: 48,
                  borderRadius: BorderRadius.circular(11),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${linea.cantidad} × ${linea.nombre}',
                          style: AppTextStyles.heading(size: 13)),
                      Text(linea.categoria,
                          style: AppTextStyles.body(
                              size: 11, color: AppColors.muted)),
                    ],
                  ),
                ),
                Text(formatoPesos(linea.total),
                  style: AppTextStyles.heading(size: 13, color: AppColors.verde)),
              ],
            ),
            if (linea.opciones.isNotEmpty ||
                linea.salsas.isNotEmpty ||
                linea.adiciones.isNotEmpty ||
                linea.nota.isNotEmpty) ...[
              const Divider(height: 18, color: AppColors.borde),
              for (final o in linea.opciones.entries)
                _Detalle(etiqueta: o.key, texto: o.value),
              if (linea.nota.isNotEmpty) _Detalle(etiqueta: 'Para cocina', texto: linea.nota),
              if (linea.salsas.isNotEmpty)
                _Detalle(
                  etiqueta: 'Salsas',
                  texto: linea.salsas.map((e) => e.nombre).join(', '),
                ),
              if (linea.adiciones.isNotEmpty)
                _Detalle(
                  etiqueta: 'Adiciones',
                  texto: linea.adiciones
                      .map((e) => '${e.nombre} +${formatoPesos(e.precio)}')
                      .join(', '),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Detalle extends StatelessWidget {
  final String etiqueta;
  final String texto;
  const _Detalle({required this.etiqueta, required this.texto});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 74,
            child: Text(etiqueta,
                style: AppTextStyles.body(size: 11.5, color: AppColors.muted)),
          ),
          Expanded(
            child: Text(texto, style: AppTextStyles.body(size: 11.5)),
          ),
        ],
      ),
    );
  }
}

class _Fila extends StatelessWidget {
  final String etiqueta;
  final String valor;
  const _Fila({required this.etiqueta, required this.valor});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(etiqueta,
              style: AppTextStyles.body(size: 12.5, color: AppColors.muted)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(valor,
                textAlign: TextAlign.right,
                style: AppTextStyles.body(size: 12.5)),
          ),
        ],
      ),
    );
  }
}

class _PasoHistorial extends StatelessWidget {
  final OrderEvento evento;
  final bool esUltimo;

  const _PasoHistorial({required this.evento, required this.esUltimo});

  @override
  Widget build(BuildContext context) {
    final color = evento.estado?.color ?? AppColors.muted;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              Container(
                width: 10,
                height: 10,
                margin: const EdgeInsets.only(top: 4),
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              if (!esUltimo)
                Expanded(
                  child: Container(width: 2, color: AppColors.borde),
                ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: esUltimo ? 0 : 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(evento.texto,
                      style: AppTextStyles.body(
                          size: 12.5, weight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(_hora(evento.fecha),
                      style:
                          AppTextStyles.body(size: 11, color: AppColors.muted)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _hora(DateTime f) => '${f.day.toString().padLeft(2, '0')}/'
      '${f.month.toString().padLeft(2, '0')} · ${horaEnPalabras(f)}';
}

class _BotonContacto extends StatelessWidget {
  final IconData icono;
  final String texto;
  final VoidCallback onTap;
  const _BotonContacto({required this.icono, required this.texto, required this.onTap});

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
        onPressed: onTap,
        icon: Icon(icono, size: 17, color: AppColors.mostaza),
        label: Text(texto, style: AppTextStyles.heading(size: 12, color: AppColors.carbon)),
        style: OutlinedButton.styleFrom(
          side: const BorderSide(color: AppColors.borde),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
}

/// Un comprobante del pedido: su imagen (se toca para verla grande), el valor
/// y si el validador dudó de que fuera un comprobante.
class _Comprobante extends StatelessWidget {
  final int idPedido;
  final Map<String, dynamic> datos;
  const _Comprobante({required this.idPedido, required this.datos});

  @override
  Widget build(BuildContext context) {
    final indice = (datos['indice'] as num? ?? 0).toInt();
    final bytes = Api.comprobante(idPedido, indice);
    final imagen = FutureBuilder<Uint8List?>(
      future: bytes,
      builder: (_, s) => s.connectionState != ConnectionState.done
          ? const Center(
              child: CircularProgressIndicator(strokeWidth: 2, valueColor: AlwaysStoppedAnimation(AppColors.mostaza)))
          : s.data == null
              ? const Center(child: Icon(Icons.broken_image_outlined, color: AppColors.muted))
              : Image.memory(s.data!, fit: BoxFit.cover),
    );
    return GestureDetector(
      onTap: () async {
        final datosImagen = await bytes;
        if (datosImagen == null || !context.mounted) return;
        showDialog<void>(
          context: context,
          builder: (_) => Dialog(
            insetPadding: const EdgeInsets.all(14),
            child: InteractiveViewer(child: Image.memory(datosImagen)),
          ),
        );
      },
      child: SizedBox(
        width: 120,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Container(color: AppColors.crema2, width: 120, child: imagen),
            ),
          ),
          const SizedBox(height: 4),
          Text(datos['valor'] is num ? formatoPesos((datos['valor'] as num).round()) : 'Comprobante',
              style: AppTextStyles.heading(size: 11.5)),
          if (datos['dudoso'] == true)
            Text('Revisar: no parecía comprobante', style: AppTextStyles.body(size: 9.5, color: AppColors.tomate)),
        ]),
      ),
    );
  }
}


/// Lo que el panel hace con un pedido real: avanzar su estado (al confirmar
/// nace su orden de producción; en cocina se descuentan los insumos) y su
/// pago (aprobar o rechazar el comprobante, marcarlo pagado). Todo lo decide
/// el backend; si algo no se puede, se muestra su motivo.
class AccionesPedidoReal extends StatefulWidget {
  final Order pedido;
  const AccionesPedidoReal({super.key, required this.pedido});

  @override
  State<AccionesPedidoReal> createState() => _AccionesPedidoRealState();
}

class _AccionesPedidoRealState extends State<AccionesPedidoReal> {
  bool _ocupado = false;

  Order get p => widget.pedido;

  Future<void> _hacer(Future<void> Function() accion, String hecho) async {
    final messenger = ScaffoldMessenger.of(context);
    final pedidos = AppScope.pedidos(context);
    setState(() => _ocupado = true);
    try {
      await accion();
      await pedidos.cargarTodos();
      messenger.showSnackBar(SnackBar(backgroundColor: AppColors.verde, content: Text(hecho)));
    } on ApiError catch (e) {
      messenger.showSnackBar(SnackBar(backgroundColor: AppColors.tomate, content: Text(e.mensaje)));
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<bool> _confirmar(String titulo, String texto, String boton) async =>
      await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: Text(titulo, style: AppTextStyles.heading(size: 15)),
          content: Text(texto, style: AppTextStyles.body(size: 13)),
          actions: [
            TextButton(onPressed: () => Navigator.of(d).pop(false), child: const Text('Cancelar')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.mostaza),
              onPressed: () => Navigator.of(d).pop(true),
              child: Text(boton),
            ),
          ],
        ),
      ) ==
      true;

  /// Escribe un valor o un motivo (null = canceló).
  Future<String?> _pedirTexto(String titulo, String etiqueta, {String inicial = '', bool numero = false}) async {
    final control = TextEditingController(text: inicial);
    // Sin dispose(): el diálogo sigue dibujando el campo mientras se cierra
    return showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(titulo, style: AppTextStyles.heading(size: 15)),
        content: TextField(
          controller: control,
          autofocus: true,
          keyboardType: numero ? TextInputType.number : TextInputType.text,
          maxLines: numero ? 1 : 3,
          decoration: InputDecoration(labelText: etiqueta, border: const OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(d).pop(), child: const Text('Cancelar')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.mostaza),
            onPressed: () => Navigator.of(d).pop(control.text.trim()),
            child: const Text('Listo'),
          ),
        ],
      ),
    );
  }

  String _etiquetaPaso(String estado) => switch (estado) {
        'Recibido' => 'Aceptar pedido',
        'Confirmado' => 'Confirmar pedido',
        'En cocina' => 'Pasar a cocina',
        'En camino' => p.direccion != null ? 'Enviar (En camino)' : 'Listo para recoger',
        _ => 'Marcar entregado',
      };

  String _ayudaPaso(String estado) => switch (estado) {
        'Confirmado' => 'Crea su orden de producción, si hay insumos para prepararlo.',
        'En cocina' => 'Se descuentan del inventario los insumos de su ficha técnica.',
        _ => '',
      };

  Future<void> _avanzar(String estado) async {
    final ayuda = _ayudaPaso(estado);
    if (ayuda.isNotEmpty && !await _confirmar('${_etiquetaPaso(estado)} ${p.codigo}', ayuda, 'Sí, continuar')) return;
    await _hacer(() => avanzarPedidoEnBackend(p, estado), '${p.codigo}: quedó «$estado».');
  }

  Future<void> _aprobarPago() async {
    final ultimo = p.comprobantes.isEmpty ? null : p.comprobantes.last['valor'];
    final sugerido = ultimo is num && ultimo > 0 ? ultimo.round() : p.porCobrar;
    final texto = await _pedirTexto('Aprobar pago de ${p.codigo}', '¿Cuánto llegó? (pesos)',
        inicial: '$sugerido', numero: true);
    if (texto == null || !mounted) return;
    final valor = int.tryParse(texto.replaceAll(RegExp(r'[^0-9]'), ''));
    if (valor == null || valor <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Escribe el valor que llegó.')));
      return;
    }
    await _hacer(() => aprobarPagoEnBackend(p, valor), 'Pago de ${p.codigo} aprobado.');
  }

  Future<void> _rechazarPago() async {
    final motivo = await _pedirTexto('Rechazar comprobante', '¿Por qué? (lo ve el cliente)');
    if (motivo == null || !mounted) return;
    if (motivo.length < 5) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Escribe el motivo (mínimo 5 caracteres).')));
      return;
    }
    await _hacer(() => rechazarPagoEnBackend(p, motivo), 'Comprobante rechazado: el cliente puede enviar otro.');
  }

  Future<void> _marcarPagado() async {
    final enPuerta = cobraEnPuerta(p);
    final ok = await _confirmar(
      enPuerta ? '¿Pagó en el local?' : 'Marcar pagado',
      enPuerta
          ? 'Este pedido lo cobra el domiciliario al entregarlo. Márcalo solo si el cliente ya pagó en el local.'
          : 'El pedido queda «Pagado» y se crea su venta.',
      enPuerta ? 'Sí, pagó en el local' : 'Marcar pagado',
    );
    if (ok) await _hacer(() => marcarPagadoEnBackend(p), '${p.codigo} quedó pagado.');
  }

  @override
  Widget build(BuildContext context) {
    final usuario = AppScope.usuario(context);
    if (!usuario.puede('PEDIDOS', 'EDITAR')) {
      return Text('Tu rol puede ver el pedido, no cambiarlo.',
          style: AppTextStyles.body(size: 12, color: AppColors.muted));
    }
    final siguiente = siguienteEstado(p);
    final cerrado = p.estadoBackend == 'Cancelado' || p.estadoBackend == 'Entregado';
    final revisar = p.estadoPago == 'Pendiente de verificación' && p.comprobantes.isNotEmpty;
    final porPagar = p.estadoPago == 'Pendiente' || p.estadoPago == 'Abonado';
    final entregaSinPago = siguiente == 'Entregado' && p.estadoPago != 'Pagado';
    if (_ocupado) {
      return const Padding(
        padding: EdgeInsets.all(12),
        child: Center(child: CircularProgressIndicator(color: AppColors.mostaza)),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (!cerrado && revisar) ...[
        Text('Revisa el comprobante (abajo, en Pago) y apruébalo con lo que llegó.',
            style: AppTextStyles.body(size: 12, color: AppColors.muted)),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: PrimaryButton(label: 'Aprobar pago', color: AppColors.verde, onPressed: _aprobarPago)),
          const SizedBox(width: 10),
          Expanded(
            child: PrimaryButton(
                label: 'Rechazar', color: Colors.white, colorTexto: AppColors.tomate, onPressed: _rechazarPago),
          ),
        ]),
        const SizedBox(height: 10),
      ] else if (!cerrado && porPagar) ...[
        OutlinedButton.icon(
          onPressed: _marcarPagado,
          icon: const Icon(Icons.payments_outlined, size: 18, color: AppColors.verde),
          label: Text(cobraEnPuerta(p) ? 'Pagó en el local' : 'Marcar pagado',
              style: AppTextStyles.heading(size: 12.5, color: AppColors.verde)),
          style: OutlinedButton.styleFrom(
            side: const BorderSide(color: AppColors.verde),
            padding: const EdgeInsets.symmetric(vertical: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
        const SizedBox(height: 10),
      ],
      if (!cerrado && siguiente != null) ...[
        PrimaryButton(
          label: _etiquetaPaso(siguiente),
          onPressed: entregaSinPago ? null : () => _avanzar(siguiente),
        ),
        if (entregaSinPago || _ayudaPaso(siguiente).isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              entregaSinPago
                  ? (cobraEnPuerta(p)
                      ? 'Lo entrega y lo cobra el domiciliario: él lo deja pagado y entregado.'
                      : 'Primero el pago debe quedar «Pagado».')
                  : _ayudaPaso(siguiente),
              style: AppTextStyles.body(size: 11.5, color: entregaSinPago ? AppColors.tomate : AppColors.muted),
            ),
          ),
      ],
      if (cerrado)
        Text('Este pedido ya está ${p.estadoBackend!.toLowerCase()}.',
            style: AppTextStyles.body(size: 12, color: AppColors.muted)),
    ]);
  }
}
