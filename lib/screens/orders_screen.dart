import 'dart:async';

import 'package:flutter/material.dart';
import '../services/api.dart';
import '../models/order.dart';
import '../models/product.dart';
import '../state/app_scope.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../widgets/app_image.dart';
import '../widgets/order_progress.dart';
import '../widgets/order_status_badge.dart';
import 'order_detail_screen.dart';
import '../models/precio.dart';

/// Pestaña "Mis pedidos" del bottom nav.
class OrdersScreen extends StatelessWidget {
  final VoidCallback? onVerMenu;

  const OrdersScreen({super.key, this.onVerMenu});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.crema,
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
            color: Colors.white,
            child: Text('Mis pedidos', style: AppTextStyles.heading(size: 17)),
          ),
          Expanded(child: OrdersList(onVerMenu: onVerMenu)),
        ],
      ),
    );
  }
}

/// La misma lista, pero como pantalla propia con botón de volver.
/// Es la que abre "Historial de pedidos" desde el Perfil.
class OrdersHistoryPage extends StatelessWidget {
  const OrdersHistoryPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.crema,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.carbon),
        title: Text('Historial de pedidos',
            style: AppTextStyles.heading(size: 15)),
      ),
      body: const OrdersList(),
    );
  }
}

/// Los pedidos de la cuenta con su estado real: se traen del backend al
/// abrir, cada 20 segundos mientras se ve la lista y al deslizar hacia abajo.
class OrdersList extends StatefulWidget {
  final VoidCallback? onVerMenu;

  const OrdersList({super.key, this.onVerMenu});

  @override
  State<OrdersList> createState() => _OrdersListState();
}

class _OrdersListState extends State<OrdersList> {
  Timer? _reloj;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _actualizar());
    _reloj = Timer.periodic(const Duration(seconds: 20), (_) => _actualizar());
  }

  @override
  void dispose() {
    _reloj?.cancel();
    super.dispose();
  }

  Future<void> _actualizar() async {
    if (!mounted || !Api.tieneSesion) return;
    try {
      await AppScope.pedidosSinEscuchar(context).cargarDelBackend();
      if (mounted && _error != null) setState(() => _error = null);
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pedidos = AppScope.pedidos(context).pedidos;
    final onVerMenu = widget.onVerMenu;

    final aviso = _error == null
        ? null
        : Container(
            margin: const EdgeInsets.fromLTRB(18, 12, 18, 0),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
                color: AppColors.tomate.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              const Icon(Icons.wifi_off_rounded, size: 16, color: AppColors.tomate),
              const SizedBox(width: 8),
              Expanded(
                  child: Text('$_error Mostramos lo último que se guardó.',
                      style: AppTextStyles.body(size: 11.5))),
            ]),
          );

    if (pedidos.isEmpty) {
      return RefreshIndicator(
        color: AppColors.mostaza,
        onRefresh: _actualizar,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            if (aviso != null) aviso,
            Padding(
          padding: const EdgeInsets.fromLTRB(32, 80, 32, 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.receipt_long_outlined,
                  size: 46, color: AppColors.borde),
              const SizedBox(height: 12),
              Text('Todavía no tienes pedidos',
                  style: AppTextStyles.heading(size: 14)),
              const SizedBox(height: 4),
              Text(
                'Cuando hagas tu primer pedido aparece aquí\ncon todo el detalle.',
                textAlign: TextAlign.center,
                style: AppTextStyles.body(size: 12, color: AppColors.muted),
              ),
              if (onVerMenu != null) ...[
                const SizedBox(height: 18),
                TextButton(
                  onPressed: onVerMenu,
                  child: Text('Ver el menú',
                      style: AppTextStyles.heading(
                          size: 12.5, color: AppColors.mostaza)),
                ),
              ],
            ],
          ),
        ),
          ],
        ),
      );
    }

    // Lo que está en curso va arriba, con su progreso; lo cerrado, debajo
    final enCurso = pedidos.where((p) => !p.estaCerrado).toList();
    final anteriores = pedidos.where((p) => p.estaCerrado).toList();
    Widget titulo(String texto, int cuantos) => Padding(
          padding: const EdgeInsets.fromLTRB(2, 6, 2, 0),
          child: Text('$texto · $cuantos', style: AppTextStyles.heading(size: 14)),
        );
    return RefreshIndicator(
      color: AppColors.mostaza,
      onRefresh: _actualizar,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(18),
        children: [
          if (aviso != null) ...[aviso, const SizedBox(height: 10)],
          if (enCurso.isNotEmpty) ...[
            titulo('En curso', enCurso.length),
            for (final p in enCurso) ...[
              const SizedBox(height: 10),
              _TarjetaPedido(order: p, conProgreso: true),
            ],
            const SizedBox(height: 18),
          ],
          if (anteriores.isNotEmpty) ...[
            if (enCurso.isNotEmpty) titulo('Anteriores', anteriores.length),
            for (final p in anteriores) ...[
              const SizedBox(height: 10),
              _TarjetaPedido(order: p),
            ],
          ],
        ],
      ),
    );
  }
}

/// Tarjeta de un pedido: lo que manda es el producto principal con su foto,
/// no el número del pedido. Todo sale de lo que el cliente realmente pidió.
class _TarjetaPedido extends StatelessWidget {
  final Order order;
  /// Pedido en curso: muestra en qué va (recibido, en cocina, en camino…).
  final bool conProgreso;
  const _TarjetaPedido({required this.order, this.conProgreso = false});

  @override
  Widget build(BuildContext context) {
    final principal = order.lineaPrincipal;
    final otros = order.lineas.length - 1;

    return GestureDetector(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => OrderDetailScreen(order: order)),
      ),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: conProgreso ? Border.all(color: AppColors.mostaza, width: 1.4) : null,
          boxShadow: [
            BoxShadow(
              color: AppColors.carbon.withAlpha(conProgreso ? 22 : 10),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Foto del producto principal del pedido.
                if (principal != null)
                  AppImage(
                    principal.imageAsset,
                    fallbackUrl: principal.imageUrl,
                    placeholderIcon: iconoDeCategoria(principal.categoria),
                    width: 58,
                    height: 58,
                    borderRadius: BorderRadius.circular(12),
                  ),
                if (principal != null) const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        principal == null
                            ? 'Pedido ${order.codigo}'
                            : '${principal.cantidad} × ${principal.nombre}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.heading(size: 12.5),
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          if (otros > 0) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppColors.crema2,
                                borderRadius: BorderRadius.circular(100),
                              ),
                              child: Text(
                                '+$otros ${otros == 1 ? "producto" : "productos"}',
                                style: AppTextStyles.heading(
                                    size: 9.5, color: AppColors.mostaza),
                              ),
                            ),
                            const SizedBox(width: 6),
                          ],
                          Flexible(
                            child: Text(
                              '${order.itemCount} en total · ${order.fechaTexto}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.body(
                                  size: 10.5, color: AppColors.muted),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(formatoPesos(order.total),
                  style: AppTextStyles.heading(size: 13, color: AppColors.verde)),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                // En curso, el paso actual ya se ve en la barra de progreso
                if (!conProgreso) Flexible(child: OrderStatusBadge(status: order.status)),
                const Spacer(),
                Text('Pedido ${order.codigo}',
                    style:
                        AppTextStyles.body(size: 10, color: AppColors.muted)),
                const Icon(Icons.chevron_right_rounded,
                    size: 18, color: AppColors.muted),
              ],
            ),
            if (conProgreso) ...[
              const SizedBox(height: 12),
              OrderProgress(order: order),
            ],
            if (order.note != null) ...[
              const SizedBox(height: 6),
              Text(order.note!,
                  style: AppTextStyles.body(size: 11, color: AppColors.tomate)),
            ],
          ],
        ),
      ),
    );
  }
}
