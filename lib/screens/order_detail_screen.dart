import 'package:flutter/material.dart';
import '../models/business_info.dart';
import '../models/order.dart';
import '../models/product.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../widgets/app_image.dart';
import '../widgets/order_progress.dart';
import '../widgets/order_status_badge.dart';
import '../models/precio.dart';
import '../services/enlaces.dart';
import '../state/app_scope.dart';
import '../widgets/logo_pago.dart';

/// Detalle completo del pedido: en qué va, cada producto con sus salsas,
/// adiciones y nota, la entrega, el pago (con lo abonado y lo que falta) y el
/// historial con sus horas. Se lee siempre la versión más nueva del pedido
/// (la lista se actualiza sola desde el backend).
class OrderDetailScreen extends StatelessWidget {
  final Order order;
  const OrderDetailScreen({super.key, required this.order});

  @override
  Widget build(BuildContext context) {
    final pedido = AppScope.pedidos(context).porId(order.id) ?? order;
    final recoge = pedido.direccion == null;
    final pagado = pedido.estadoPago == 'Pagado';
    return Scaffold(
      backgroundColor: AppColors.crema,
      appBar: AppBar(
        backgroundColor: AppColors.crema,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.carbon),
        title: Text('Pedido ${pedido.codigo}', style: AppTextStyles.heading(size: 16)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: [
          // ── Encabezado: estado, fecha y total ──
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.carbon,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(child: OrderStatusBadge(status: pedido.status)),
                const Spacer(),
                Text(pedido.fechaTexto, style: AppTextStyles.body(size: 11.5, color: Colors.white70)),
              ]),
              const SizedBox(height: 14),
              Text('Total', style: AppTextStyles.body(size: 12, color: Colors.white70)),
              Text(formatoPesos(pedido.total), style: AppTextStyles.heading(size: 28, color: AppColors.ambar)),
              const SizedBox(height: 4),
              Row(children: [
                LogoPago(metodo: pedido.metodoPago, tamano: 26),
                const SizedBox(width: 8),
                Text(
                  '${pedido.metodoPago}${pedido.estadoPago == null ? '' : ' · ${_estadoPago(pedido)}'}',
                  style: AppTextStyles.body(size: 12.5, color: Colors.white),
                ),
              ]),
            ]),
          ),
          if (pedido.note != null) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: pedido.status.background,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(pedido.note!, style: AppTextStyles.body(size: 12, color: pedido.status.color)),
            ),
          ],
          const SizedBox(height: 14),
          _Tarjeta(titulo: '¿En qué va?', hijos: [OrderProgress(order: pedido)]),
          const SizedBox(height: 12),
          Text('Lo que pediste', style: AppTextStyles.heading(size: 14)),
          const SizedBox(height: 10),
          ...pedido.lineas.map((linea) => _LineaPedido(linea: linea)),
          const SizedBox(height: 2),
          _Tarjeta(
            titulo: recoge ? 'Recoges en el local' : 'Entrega a domicilio',
            hijos: [
              _ConIcono(
                icono: recoge ? Icons.storefront_rounded : Icons.location_on_rounded,
                texto: pedido.direccion ?? BusinessInfo.direccion,
              ),
              if (pedido.cliente.isNotEmpty)
                _ConIcono(
                  icono: Icons.person_rounded,
                  texto: 'Recibe ${pedido.cliente}${pedido.telefonoCliente == null ? '' : ' · ${pedido.telefonoCliente}'}',
                ),
            ],
          ),
          const SizedBox(height: 12),
          _Tarjeta(
            titulo: 'Pago',
            hijos: [
              _Fila(label: '${pedido.itemCount} productos', value: formatoPesos(pedido.subtotal)),
              const SizedBox(height: 6),
              _Fila(label: 'Domicilio', value: recoge ? 'Sin costo' : formatoPesos(pedido.domicilio)),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 10),
                child: Divider(height: 1, color: AppColors.borde),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Total', style: AppTextStyles.heading(size: 14)),
                  Text(formatoPesos(pedido.total), style: AppTextStyles.heading(size: 16, color: AppColors.verde)),
                ],
              ),
              if (pedido.comprobante != null) ...[
                const SizedBox(height: 8),
                _Fila(label: 'Comprobante', value: pedido.comprobante!),
              ],
              if (pedido.estadoPago != null) ...[
                const SizedBox(height: 10),
                if (pedido.abono > 0 && !pagado) ...[
                  _Fila(label: 'Abonaste', value: formatoPesos(pedido.abono)),
                  const SizedBox(height: 6),
                ],
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: (pagado ? AppColors.verde : AppColors.mostaza).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    pagado
                        ? 'Pago completo. ¡Gracias!'
                        : pedido.estadoPago == 'Pendiente de verificación'
                            ? 'Estamos revisando tu comprobante.'
                            : 'Por pagar al recibir: ${formatoPesos(pedido.porCobrar)}',
                    style: AppTextStyles.body(
                        size: 12.5, weight: FontWeight.w600, color: pagado ? AppColors.verde : AppColors.carbon),
                  ),
                ),
              ],
            ],
          ),
          if (pedido.historial.isNotEmpty) ...[
            const SizedBox(height: 12),
            _Tarjeta(titulo: 'Historial', hijos: [
              for (final (i, e) in pedido.historial.reversed.indexed)
                _EventoHistorial(evento: e, primero: i == 0, ultimo: i == pedido.historial.length - 1),
            ]),
          ],
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () => Enlaces.whatsApp(context),
            icon: const Icon(Icons.chat_rounded, color: AppColors.verde),
            label: Text('¿Alguna duda? Escríbenos por WhatsApp',
                style: AppTextStyles.heading(size: 12.5, color: AppColors.verde)),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              side: const BorderSide(color: AppColors.verde),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
        ],
      ),
    );
  }

  static String _estadoPago(Order p) => switch (p.estadoPago) {
        'Pagado' => 'pagado',
        'Abonado' => 'abonado',
        'Pendiente de verificación' => 'revisando el comprobante',
        'Rechazado' => 'comprobante rechazado',
        _ => 'por pagar',
      };
}

/// Un paso del historial, con su hora (lo más reciente arriba).
class _EventoHistorial extends StatelessWidget {
  final OrderEvento evento;
  final bool primero;
  final bool ultimo;
  const _EventoHistorial({required this.evento, required this.primero, required this.ultimo});

  @override
  Widget build(BuildContext context) {
    final f = evento.fecha;
    final hora = '${f.hour % 12 == 0 ? 12 : f.hour % 12}:${f.minute.toString().padLeft(2, '0')} ${f.hour < 12 ? 'a.m.' : 'p.m.'}';
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          width: 18,
          child: Column(children: [
            Container(
              width: 10,
              height: 10,
              margin: const EdgeInsets.only(top: 4),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: primero ? AppColors.mostaza : AppColors.borde,
              ),
            ),
            if (!ultimo) Expanded(child: Container(width: 2, color: AppColors.borde)),
          ]),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(evento.texto,
                style: AppTextStyles.body(size: 12.5, weight: primero ? FontWeight.w700 : FontWeight.w400)),
          ),
        ),
        Text('${f.day}/${f.month} $hora', style: AppTextStyles.body(size: 11, color: AppColors.muted)),
      ]),
    );
  }
}

class _ConIcono extends StatelessWidget {
  final IconData icono;
  final String texto;
  const _ConIcono({required this.icono, required this.texto});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icono, size: 17, color: AppColors.mostaza),
          const SizedBox(width: 8),
          Expanded(child: Text(texto, style: AppTextStyles.body(size: 13))),
        ]),
      );
}

class _LineaPedido extends StatelessWidget {
  final OrderLine linea;
  const _LineaPedido({required this.linea});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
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
                width: 54,
                height: 54,
                borderRadius: BorderRadius.circular(12),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${linea.cantidad} × ${linea.nombre}',
                        style: AppTextStyles.heading(size: 12.5)),
                    const SizedBox(height: 2),
                    Text(linea.categoria,
                        style: AppTextStyles.body(
                            size: 10.5, color: AppColors.muted)),
                  ],
                ),
              ),
              Text(formatoPesos(linea.total),
                  style:
                      AppTextStyles.heading(size: 13, color: AppColors.carbon)),
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Divider(height: 1, color: AppColors.borde),
          ),

          // Desglose de lo que se cobró en esta línea.
          _Desglose(label: 'Producto', valor: formatoPesos(linea.precioBase)),
          if (linea.salsas.isNotEmpty)
            _Detalle(
              icono: Icons.water_drop_outlined,
              etiqueta: 'Salsas',
              texto: linea.salsas
                  .map((e) => e.esGratis
                      ? e.nombre
                      : '${e.nombre} +${formatoPesos(e.precio)}')
                  .join(', '),
            ),
          if (linea.adiciones.isNotEmpty)
            _Detalle(
              icono: Icons.add_circle_outline,
              etiqueta: 'Adiciones',
              texto: linea.adiciones
                  .map((e) => '${e.nombre} +${formatoPesos(e.precio)}')
                  .join(', '),
            ),
          for (final o in linea.opciones.entries)
            _Detalle(
              icono: Icons.tune_rounded,
              etiqueta: o.key,
              texto: o.value,
            ),
          if (linea.nota.isNotEmpty)
            _Detalle(icono: Icons.edit_note_rounded, etiqueta: 'Para cocina', texto: linea.nota),
          if (linea.precioExtras > 0)
            _Desglose(label: 'Extras', valor: formatoPesos(linea.precioExtras)),
          const SizedBox(height: 4),
          Row(
            children: [
              Text(
                'Subtotal · ${linea.cantidad} × ${formatoPesos(linea.precioUnitario)}',
                style: AppTextStyles.body(size: 11, color: AppColors.muted),
              ),
              const Spacer(),
              Text(formatoPesos(linea.total),
                  style: AppTextStyles.heading(size: 12)),
            ],
          ),
        ],
      ),
    );
  }
}

class _Desglose extends StatelessWidget {
  final String label;
  final String valor;
  const _Desglose({required this.label, required this.valor});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Text(label,
              style: AppTextStyles.body(size: 11, color: AppColors.muted)),
          const Spacer(),
          Text(valor, style: AppTextStyles.body(size: 11)),
        ],
      ),
    );
  }
}

class _Detalle extends StatelessWidget {
  final IconData icono;
  final String etiqueta;
  final String texto;

  const _Detalle({
    required this.icono,
    required this.etiqueta,
    required this.texto,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icono, size: 13, color: AppColors.mostaza),
          const SizedBox(width: 6),
          Expanded(
            child: RichText(
              text: TextSpan(
                style: AppTextStyles.body(size: 11, color: AppColors.muted),
                children: [
                  TextSpan(
                    text: '$etiqueta: ',
                    style: AppTextStyles.heading(
                        size: 10.5, color: AppColors.carbon),
                  ),
                  TextSpan(text: texto),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Tarjeta extends StatelessWidget {
  final String titulo;
  final List<Widget> hijos;

  const _Tarjeta({required this.titulo, required this.hijos});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.borde),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(titulo, style: AppTextStyles.heading(size: 14)),
          const SizedBox(height: 10),
          ...hijos,
        ],
      ),
    );
  }
}

class _Fila extends StatelessWidget {
  final String label;
  final String value;
  const _Fila({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: AppTextStyles.body(size: 12, color: AppColors.muted)),
        const SizedBox(width: 12),
        Expanded(
          child: Text(value,
              textAlign: TextAlign.right, style: AppTextStyles.body(size: 12)),
        ),
      ],
    );
  }
}
