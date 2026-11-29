import 'package:flutter/material.dart';
import '../models/extras.dart';
import '../models/product.dart';
import '../state/app_scope.dart';
import '../state/cart_model.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../widgets/cantidad_editable.dart';
import '../widgets/app_image.dart';
import '../widgets/bebidas_sheet.dart';
import '../widgets/primary_button.dart';
import 'payment_screen.dart';
import 'product_detail_screen.dart';
import '../models/precio.dart';

class CartScreen extends StatelessWidget {
  /// Para el botón del carrito vacío.
  final VoidCallback? onVerMenu;

  /// Se llama cuando el pago sale bien, para saltar a "Mis pedidos".
  final VoidCallback? onPedidoEnviado;

  const CartScreen({super.key, this.onVerMenu, this.onPedidoEnviado});

  @override
  Widget build(BuildContext context) {
    final carrito = AppScope.carrito(context);

    return Container(
      color: AppColors.crema,
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
            color: Colors.white,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                    child: Text('Tu carrito',
                        style: AppTextStyles.heading(size: 19))),
                if (!carrito.estaVacio)
                  GestureDetector(
                    onTap: () => _confirmarVaciar(context, carrito),
                    child: Text('Vaciar',
                        style: AppTextStyles.body(
                            size: 11.5, color: AppColors.tomate)),
                  ),
              ],
            ),
          ),
          Expanded(
            child: carrito.estaVacio
                ? _CarritoVacio(onVerMenu: onVerMenu)
                : ListView(
                    padding: const EdgeInsets.all(18),
                    children: [
                      ...carrito.lineas.map(
                        (linea) =>
                            _LineaCarrito(linea: linea, carrito: carrito),
                      ),
                      // Las bebidas se escogen aquí, no en el menú.
                      _SeccionBebidas(carrito: carrito),
                      const SizedBox(height: 12),
                      _Resumen(carrito: carrito),
                    ],
                  ),
          ),
          if (!carrito.estaVacio)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
              child: PrimaryButton(
                label: 'Continuar al pago · ${formatoPesos(carrito.subtotal)}',
                onPressed: () => _irAPagar(context, carrito),
              ),
            ),
        ],
      ),
    );
  }

  /// Lleva al pago y, si el comprobante se envió, vacía el carrito y
  /// manda al cliente a "Mis pedidos".
  Future<void> _irAPagar(BuildContext context, CartModel carrito) async {
    final enviado = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => PaymentScreen(total: carrito.subtotal)),
    );

    if (enviado == true) {
      carrito.vaciar();
      onPedidoEnviado?.call();
    }
  }

  Future<void> _confirmarVaciar(BuildContext context, CartModel carrito) async {
    final confirmado = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        title:
            Text('¿Vaciar el carrito?', style: AppTextStyles.heading(size: 15)),
        content: Text('Se quitan todos los productos que agregaste.',
            style: AppTextStyles.body(size: 12.5)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text('No', style: AppTextStyles.body(size: 12.5)),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text('Sí, vaciar',
                style:
                    AppTextStyles.heading(size: 12.5, color: AppColors.tomate)),
          ),
        ],
      ),
    );
    if (confirmado == true) carrito.vaciar();
  }
}

/// Un producto del carrito, como en la web: foto, nombre, lo que lleva, nota
/// en rojo y su total; cantidad, Editar y borrar. «Detalles +» despliega
/// salsas, adiciones, quitar ingredientes, indicaciones para cocina y
/// «Separar 1 unidad».
class _LineaCarrito extends StatefulWidget {
  final CartLine linea;
  final CartModel carrito;

  const _LineaCarrito({required this.linea, required this.carrito});

  @override
  State<_LineaCarrito> createState() => _LineaCarritoState();
}

class _LineaCarritoState extends State<_LineaCarrito> {
  bool _abierta = false;

  CartLine get linea => widget.linea;
  CartModel get carrito => widget.carrito;

  /// Lo que lleva stock en esta línea: el producto (si es bebida) y cada adición,
  /// con cuántas lleva por unidad.
  List<(String, int)> _conStock() => [
        if (stockDe(linea.product.name) != null) (linea.product.name, 1),
        for (final a in linea.adiciones)
          if (stockDe(a.nombre) != null) (a.nombre, linea.cantidadDe(a)),
      ];

  /// Cuántas unidades de la línea alcanzan con lo que hay (null = sin límite)
  /// y el insumo que pone ese límite (para el aviso «No hay tanto…»).
  (int?, String?) _limite() {
    int? maximo;
    String? nombre;
    for (final (n, porUnidad) in _conStock()) {
      final libres = stockDe(n)! - carrito.unidadesEnCarrito(n, sinLinea: linea);
      final alcanza = libres <= 0 ? 0 : libres ~/ porUnidad;
      if (maximo == null || alcanza < maximo) {
        maximo = alcanza;
        nombre = n;
      }
    }
    return (maximo, nombre);
  }

  void _editar() => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => ProductDetailScreen(product: linea.product, editar: linea)),
      );

  @override
  Widget build(BuildContext context) {
    final (sin, texto) = partesNota(linea.nota);
    final (maximo, limitante) = _limite();
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.borde),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => setState(() => _abierta = !_abierta),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppImage(
                  linea.product.imageAsset,
                  fallbackUrl: linea.product.imageUrl,
                  placeholderIcon: iconoDeCategoria(linea.product.category),
                  width: 58,
                  height: 58,
                  borderRadius: BorderRadius.circular(12),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(linea.product.name, style: AppTextStyles.heading(size: 13.5)),
                      if (linea.adiciones.isNotEmpty)
                        Text(
                          '+${linea.adiciones.map((a) => linea.cantidadDe(a) > 1 ? '${a.nombre} ×${linea.cantidadDe(a)}' : a.nombre).join(', ')}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.body(size: 11.5, color: AppColors.muted),
                        ),
                      if (sin.isNotEmpty)
                        Text('Sin ${sin.join(', ')}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.body(size: 11.5, weight: FontWeight.w600, color: AppColors.tomate)),
                      if (texto.isNotEmpty)
                        Text('Nota: $texto',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.body(size: 11.5, weight: FontWeight.w600, color: AppColors.tomate)),
                      const SizedBox(height: 3),
                      Text(formatoPesos(linea.total),
                          style: AppTextStyles.heading(size: 14, color: AppColors.mostaza)),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 6, top: 2),
                  child: Text(_abierta ? 'Menos −' : 'Detalles +',
                      style: AppTextStyles.body(size: 11.5, weight: FontWeight.w600, color: AppColors.muted)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              // El número se toca para escribir la cantidad; no deja pasar de lo
              // que hay de las adiciones o bebidas que lleva
              CantidadStepper(
                compacto: true,
                valor: linea.cantidad,
                minimo: 1,
                maximo: maximo,
                nombre: limitante ?? linea.product.name,
                onCambiar: (n) => carrito.fijarCantidad(linea, n),
              ),
              const Spacer(),
              // En un celular angosto solo el ícono (como la web en pantallas chicas)
              Builder(builder: (context) {
                final angosto = MediaQuery.sizeOf(context).width < 360;
                final estilo = TextButton.styleFrom(
                  backgroundColor: AppColors.mostaza.withValues(alpha: 0.1),
                  padding: EdgeInsets.symmetric(horizontal: angosto ? 8 : 12),
                  minimumSize: const Size(36, 36),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                );
                const icono = Icon(Icons.edit_outlined, size: 16, color: AppColors.mostaza);
                return angosto
                    ? Tooltip(message: 'Editar', child: TextButton(onPressed: _editar, style: estilo, child: icono))
                    : TextButton.icon(
                        onPressed: _editar,
                        icon: icono,
                        label: Text('Editar',
                            style: AppTextStyles.body(size: 12, weight: FontWeight.w600, color: AppColors.mostaza)),
                        style: estilo,
                      );
              }),
              const SizedBox(width: 6),
              IconButton(
                tooltip: 'Eliminar del carrito',
                onPressed: () => carrito.eliminar(linea),
                icon: const Icon(Icons.delete_outline_rounded, size: 20, color: AppColors.tomate),
                style: IconButton.styleFrom(
                  backgroundColor: AppColors.tomate.withValues(alpha: 0.08),
                  minimumSize: const Size(36, 36),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          ),
          if (_abierta) _Detalles(linea: linea, carrito: carrito, sin: sin, texto: texto),
        ],
      ),
    );
  }
}

/// Lo que se despliega con «Detalles +» (igual que la web).
class _Detalles extends StatelessWidget {
  final CartLine linea;
  final CartModel carrito;
  final Set<String> sin;
  final String texto;
  const _Detalles({required this.linea, required this.carrito, required this.sin, required this.texto});

  Widget _titulo(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(t.toUpperCase(), style: AppTextStyles.heading(size: 10.5, color: AppColors.carbon)),
      );

  Widget _chip(String t) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: AppColors.crema, borderRadius: BorderRadius.circular(100)),
        child: Text(t, style: AppTextStyles.body(size: 11.5, color: AppColors.carbon)),
      );

  Widget _quitar(String ingrediente) {
    final quitado = sin.contains(ingrediente.toLowerCase());
    return FilterChip(
      label: Text(ingrediente),
      selected: quitado,
      showCheckmark: false,
      visualDensity: VisualDensity.compact,
      selectedColor: AppColors.tomate.withValues(alpha: 0.1),
      side: BorderSide(color: quitado ? AppColors.tomate : AppColors.borde),
      labelStyle: AppTextStyles.body(size: 11.5, color: quitado ? AppColors.tomate : AppColors.carbon)
          .copyWith(decoration: quitado ? TextDecoration.lineThrough : null),
      onSelected: (_) {
        final nuevo = {...sin};
        quitado ? nuevo.remove(ingrediente.toLowerCase()) : nuevo.add(ingrediente.toLowerCase());
        carrito.actualizarNota(linea, armarNota(nuevo, texto));
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final ingredientes = linea.product.ingredientes;
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.only(top: 12),
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.borde))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (linea.product.description.isNotEmpty) ...[
            Text(linea.product.description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.body(size: 12, color: AppColors.muted)),
            const SizedBox(height: 12),
          ],
          _titulo('Salsas'),
          if (linea.salsas.isEmpty)
            Text('Sin salsas', style: AppTextStyles.body(size: 12, color: AppColors.muted))
          else
            Wrap(spacing: 6, runSpacing: 6, children: [for (final s in linea.salsas) _chip(s.nombre)]),
          const SizedBox(height: 12),
          _titulo('Adiciones'),
          if (linea.adiciones.isEmpty)
            Text('Sin adiciones', style: AppTextStyles.body(size: 12, color: AppColors.muted))
          else
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final a in linea.adiciones)
                _chip('${a.nombre} ×${linea.cantidadDe(a)} · ${formatoPesos(a.precio * linea.cantidadDe(a))}'),
            ]),
          if (ingredientes.isNotEmpty) ...[
            const SizedBox(height: 12),
            _titulo('Quitar ingredientes'),
            Wrap(spacing: 6, runSpacing: 6, children: [for (final i in ingredientes) _quitar(i)]),
          ],
          const SizedBox(height: 12),
          _titulo('Especificaciones para la cocina'),
          TextFormField(
            key: ValueKey('nota-${linea.id}'),
            initialValue: texto,
            maxLength: 200,
            style: AppTextStyles.body(size: 12.5),
            decoration: InputDecoration(
              hintText: 'Ej: carne bien asada, salsas aparte',
              counterText: '',
              isDense: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onChanged: (t) => carrito.actualizarNota(linea, armarNota(sin, t)),
          ),
          if (linea.cantidad > 1)
            TextButton(
              onPressed: () => carrito.separarUna(linea),
              style: TextButton.styleFrom(padding: EdgeInsets.zero, alignment: Alignment.centerLeft),
              child: Text('Separar 1 unidad con otras especificaciones',
                  style: AppTextStyles.body(size: 12, weight: FontWeight.w600, color: AppColors.mostaza)),
            ),
        ],
      ),
    );
  }
}

class _Resumen extends StatelessWidget {
  final CartModel carrito;
  const _Resumen({required this.carrito});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          _SummaryRow(
            label: 'Subtotal · ${carrito.cantidadTotal} '
                '${carrito.cantidadTotal == 1 ? "producto" : "productos"}',
            value: carrito.subtotal,
          ),
          const SizedBox(height: 6),
          // El domicilio depende del barrio: se elige y se suma en el pago
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Domicilio',
                  style: AppTextStyles.body(size: 12.5, color: AppColors.muted)),
              const SizedBox(width: 12),
              Flexible(
                child: Text('Según tu barrio, en el pago',
                    textAlign: TextAlign.end,
                    style: AppTextStyles.body(size: 12, color: AppColors.muted)),
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Divider(height: 1),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Total', style: AppTextStyles.heading(size: 15)),
              Text(formatoPesos(carrito.subtotal),
                  style: AppTextStyles.heading(size: 17, color: AppColors.mostaza)),
            ],
          ),
        ],
      ),
    );
  }
}

class _CarritoVacio extends StatelessWidget {
  final VoidCallback? onVerMenu;
  const _CarritoVacio({this.onVerMenu});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.shopping_cart_outlined,
                size: 48, color: AppColors.borde),
            const SizedBox(height: 12),
            Text('Tu carrito está vacío',
                style: AppTextStyles.heading(size: 15)),
            const SizedBox(height: 4),
            Text(
              'Agrega algo rico del menú y aquí lo ves',
              textAlign: TextAlign.center,
              style: AppTextStyles.body(size: 12.5, color: AppColors.muted),
            ),
            if (onVerMenu != null) ...[
              const SizedBox(height: 20),
              SizedBox(
                width: 180,
                child:
                    PrimaryButton(label: 'Ver el menú', onPressed: onVerMenu),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final int value;
  const _SummaryRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Text(label,
              style: AppTextStyles.body(size: 12.5, color: AppColors.muted)),
        ),
        const SizedBox(width: 12),
        Text(formatoPesos(value), style: AppTextStyles.body(size: 12.5)),
      ],
    );
  }
}

/// Hoja para cambiar una opción del producto desde el carrito.
class _SeccionBebidas extends StatelessWidget {
  final CartModel carrito;
  const _SeccionBebidas({required this.carrito});

  @override
  Widget build(BuildContext context) {
    final enElCarrito = carrito.lineas
        .where((l) => l.product.category == kCategoriaBebidas)
        .toList();

    return GestureDetector(
      onTap: () => mostrarBebidas(context),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.borde),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: AppColors.crema2,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.local_drink_outlined,
                  size: 19, color: AppColors.mostaza),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Bebidas', style: AppTextStyles.heading(size: 13)),
                  const SizedBox(height: 2),
                  Text(
                    enElCarrito.isEmpty
                        ? 'Agrégale algo de tomar'
                        : enElCarrito
                            .map((l) => '${l.cantidad} × ${l.product.name}')
                            .join(' · '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.body(size: 11, color: AppColors.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: AppColors.mostaza,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.add, color: Colors.white, size: 18),
            ),
          ],
        ),
      ),
    );
  }
}
