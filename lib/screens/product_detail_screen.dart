import 'package:flutter/material.dart';
import '../models/extras.dart';
import '../models/precio.dart';
import '../models/product.dart';
import '../state/app_scope.dart';
import '../state/cart_model.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../widgets/app_form_field.dart';
import '../widgets/app_image.dart';
import '../widgets/cantidad_editable.dart';

/// Ficha del producto, como la de la página web: foto grande y, debajo, una
/// sección desplegable por cada cosa que se elige (salsas, adiciones, gaseosa
/// e indicaciones). Solo una abierta a la vez; cerrada, cada una dice lo que
/// se eligió. La cantidad se puede escribir tocando el número, y lo que tiene
/// stock (adiciones y gaseosas) no deja pedir más de lo que hay.
class ProductDetailScreen extends StatefulWidget {
  final Product product;
  /// Una línea del carrito para editarla (salsas, adiciones, cantidad…), como
  /// el «Editar» del carrito de la web. Al guardar la reemplaza.
  final CartLine? editar;
  const ProductDetailScreen({super.key, required this.product, this.editar});

  @override
  State<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

enum _Seccion { salsas, adiciones, gaseosa, indicaciones }

class _ProductDetailScreenState extends State<ProductDetailScreen> {
  int _cantidad = 1;
  final Set<Extra> _salsas = {};

  /// Adiciones y gaseosas elegidas: id → cuántas por unidad.
  final Map<String, int> _unidades = {};

  /// Ingredientes que el cliente no quiere y lo que escribe para cocina.
  final Set<String> _sin = {};
  final _nota = TextEditingController();

  /// La opción elegida de cada variante (solo el menú de respaldo las tiene).
  late final Map<String, String> _opciones = {...widget.product.opcionesPorDefecto, ...?widget.editar?.opciones};

  @override
  void initState() {
    super.initState();
    final l = widget.editar;
    if (l == null) return;
    // Lo que ya tenía la línea del carrito
    _cantidad = l.cantidad;
    _salsas.addAll(l.salsas);
    for (final a in l.adiciones) {
      _unidades[a.id] = l.cantidadDe(a);
    }
    final (sin, texto) = partesNota(l.nota);
    _sin.addAll(widget.product.ingredientes.where((i) => sin.contains(i.toLowerCase())));
    _nota.text = texto;
  }

  late _Seccion? _abierta = widget.product.permiteSalsas && kSalsas.isNotEmpty
      ? _Seccion.salsas
      : widget.product.permiteAdiciones
          ? _Seccion.adiciones
          : null;
  String? _sabor;

  Product get _producto => widget.product;

  /// Gaseosas para acompañar: las del menú con sabor y tamaño.
  List<Product> get _gaseosas => [
        for (final p in demoProducts)
          if (p.category == kCategoriaBebidas && p.marca.isNotEmpty && p.tamano.isNotEmpty) p
      ];

  Extra _extraDeGaseosa(Product g) => Extra('g_${g.id}', g.name, precio: g.price);

  /// Todo lo elegido con su precio (adiciones y gaseosas).
  List<(Extra, int)> get _elegidas => [
        for (final a in kAdiciones)
          if ((_unidades[a.id] ?? 0) > 0) (a, _unidades[a.id]!),
        for (final g in _gaseosas)
          if ((_unidades['g_${g.id}'] ?? 0) > 0) (_extraDeGaseosa(g), _unidades['g_${g.id}']!),
      ];

  int get _precioUnitario =>
      _producto.precioCon(_opciones) +
      _elegidas.fold(0, (s, e) => s + e.$1.precio * e.$2);

  int get _total => _precioUnitario * _cantidad;

  @override
  void dispose() {
    _nota.dispose();
    super.dispose();
  }

  /// Cuántas de [nombre] se pueden poner por unidad del producto (null = sin
  /// límite conocido): lo que queda, menos lo que ya va en el carrito.
  int? _maximoPorUnidad(String nombre) {
    final hay = stockDe(nombre);
    if (hay == null) return null;
    final enCarrito = AppScope.carritoSinEscuchar(context).unidadesEnCarrito(nombre, sinLinea: widget.editar);
    final libres = hay - enCarrito;
    return libres <= 0 ? 0 : libres ~/ _cantidad;
  }

  /// Unidades del producto: si es una bebida con stock, no más de las que hay.
  int? get _maximoProducto {
    final hay = stockDe(_producto.name);
    if (hay == null) return null;
    return hay - AppScope.carritoSinEscuchar(context).unidadesEnCarrito(_producto.name, sinLinea: widget.editar);
  }

  /// Al subir la cantidad del producto, cada adición se multiplica: si alguna
  /// ya no alcanza, avisa y la deja en lo que alcanza.
  Future<void> _cambiarCantidad(int nueva) async {
    setState(() => _cantidad = nueva);
    for (final (extra, porUnidad) in _elegidas) {
      final maximo = _maximoPorUnidad(extra.nombre);
      if (maximo != null && porUnidad > maximo) {
        await avisarSinStock(context, extra.nombre, stockDe(extra.nombre) ?? 0);
        if (!mounted) return;
        setState(() => _unidades[extra.id] = maximo);
      }
    }
  }

  String get _notaParaCocina => armarNota(_sin, _nota.text);

  void _agregarAlCarrito() {
    final messenger = ScaffoldMessenger.of(context);
    final elegidas = _elegidas;
    final carrito = AppScope.carritoSinEscuchar(context);
    final nota = _notaParaCocina.length > 200 ? _notaParaCocina.substring(0, 200) : _notaParaCocina;
    final adiciones = {for (final e in elegidas) e.$1};
    final cantidades = {for (final e in elegidas) e.$1.id: e.$2};
    if (widget.editar != null) {
      carrito.reemplazar(widget.editar!,
          opciones: _opciones, salsas: _salsas, adiciones: adiciones, cantidades: cantidades,
          nota: nota, cantidad: _cantidad);
      Navigator.of(context).pop();
      avisarExitoEn(messenger, '${_producto.name}: cambios guardados');
      return;
    }
    carrito.agregar(
      product: _producto,
      opciones: _opciones,
      salsas: _salsas,
      adiciones: adiciones,
      cantidades: cantidades,
      nota: nota,
      cantidad: _cantidad,
    );
    Navigator.of(context).pop();
    avisarExitoEn(messenger, '$_cantidad × ${_producto.name} al carrito');
  }

  void _alternar(_Seccion s) => setState(() => _abierta = _abierta == s ? null : s);

  @override
  Widget build(BuildContext context) {
    final usuario = AppScope.usuario(context);
    final esFavorito = usuario.esFavorito(_producto);
    final esBebida = _producto.category == kCategoriaBebidas;
    final agotado = _maximoProducto == 0;

    return Scaffold(
      backgroundColor: AppColors.crema,
      body: CustomScrollView(
        slivers: [
          // Foto grande arriba, con cerrar y favorito encima
          SliverToBoxAdapter(
            child: Stack(children: [
              ClipRRect(
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
                child: Container(
                  color: esBebida ? Colors.white : AppColors.carbon,
                  child: AppImage(
                    _producto.imageAsset,
                    fallbackUrl: _producto.imageUrl,
                    placeholderIcon: iconoDeCategoria(_producto.category),
                    height: 300,
                    width: double.infinity,
                    enVitrina: esBebida,
                  ),
                ),
              ),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(children: [
                    _CircleButton(
                        icon: Icons.close_rounded, onTap: () => Navigator.of(context).pop()),
                    const Spacer(),
                    _CircleButton(
                      icon: esFavorito ? Icons.favorite : Icons.favorite_border,
                      color: esFavorito ? AppColors.tomate : AppColors.carbon,
                      onTap: () => usuario.alternarFavorito(_producto),
                    ),
                  ]),
                ),
              ),
            ]),
          ),
          SliverToBoxAdapter(child: _info()),
          SliverToBoxAdapter(
            child: Container(
              margin: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.borde),
              ),
              child: Column(children: [
                if (_producto.permiteSalsas && kSalsas.isNotEmpty) _seccionSalsas(),
                if (_producto.permiteAdiciones && kAdiciones.isNotEmpty) _seccionAdiciones(),
                if (_producto.permiteAdiciones && _gaseosas.isNotEmpty) _seccionGaseosa(),
                if (!esBebida) _seccionIndicaciones(),
                if (esBebida)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      agotado
                          ? 'Esta bebida se agotó por ahora.'
                          : stockDe(_producto.name) != null
                              ? 'Quedan ${_maximoProducto ?? 0} disponibles.'
                              : 'Elige cuántas quieres abajo.',
                      style: AppTextStyles.body(size: 13, color: AppColors.muted),
                    ),
                  ),
              ]),
            ),
          ),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          boxShadow: [BoxShadow(color: Color(0x14000000), blurRadius: 16, offset: Offset(0, -4))],
        ),
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        child: SafeArea(
          top: false,
          child: Row(children: [
            CantidadStepper(
              valor: _cantidad,
              minimo: 1,
              maximo: _maximoProducto ?? 99,
              nombre: _producto.name,
              onCambiar: _cambiarCantidad,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: SizedBox(
                height: 52,
                child: ElevatedButton(
                  onPressed: agotado ? null : _agregarAlCarrito,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.mostaza,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(agotado ? 'Agotado' : '${widget.editar != null ? 'Guardar' : 'Agregar'} · ${formatoPesos(_total)}',
                        style: AppTextStyles.heading(size: 15, color: Colors.white)),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _info() => Padding(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.mostaza.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(100),
              ),
              child: Text(_producto.category,
                  style: AppTextStyles.heading(size: 11, color: AppColors.mostaza)),
            ),
            const SizedBox(height: 10),
            Text(_producto.name, style: AppTextStyles.heading(size: 22)),
            const SizedBox(height: 4),
            Text(formatoPesos(_producto.precioCon(_opciones)),
                style: AppTextStyles.heading(size: 22, color: AppColors.verde)),
            if (_producto.description.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(_producto.description,
                  style: AppTextStyles.body(size: 13.5, color: AppColors.muted)),
            ],
            if (_producto.ingredientes.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text('Lleva', style: AppTextStyles.heading(size: 12.5)),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final i in _producto.ingredientes)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(100),
                      border: Border.all(color: AppColors.borde),
                    ),
                    child: Text(i, style: AppTextStyles.body(size: 11.5)),
                  ),
              ]),
            ],
          ],
        ),
      );

  Widget _seccionSalsas() => _Desplegable(
        icono: Icons.water_drop_outlined,
        titulo: 'Salsas',
        ayuda: '${kSalsas.length} opciones · elige las que quieras, son gratis',
        resumen: _salsas.isEmpty ? null : _salsas.map((s) => s.nombre).join(', '),
        cuenta: _salsas.length,
        abierta: _abierta == _Seccion.salsas,
        onTap: () => _alternar(_Seccion.salsas),
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          for (final s in kSalsas)
            FilterChip(
              label: Text(s.nombre),
              selected: _salsas.contains(s),
              showCheckmark: true,
              checkmarkColor: Colors.white,
              selectedColor: AppColors.mostaza,
              backgroundColor: AppColors.crema,
              side: BorderSide(color: _salsas.contains(s) ? AppColors.mostaza : AppColors.borde),
              labelStyle: AppTextStyles.body(
                  size: 12.5,
                  weight: FontWeight.w600,
                  color: _salsas.contains(s) ? Colors.white : AppColors.carbon),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(100)),
              onSelected: (_) => setState(() => _salsas.contains(s) ? _salsas.remove(s) : _salsas.add(s)),
            ),
        ]),
      );

  Widget _filaConStock({
    required String id,
    required String nombre,
    required int precio,
    Widget? foto,
  }) {
    final hay = stockDe(nombre);
    final agotada = hay != null && hay <= 0;
    final elegidas = _unidades[id] ?? 0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        if (foto != null) ...[foto, const SizedBox(width: 10)],
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(nombre,
                style: AppTextStyles.body(
                    size: 13.5,
                    weight: FontWeight.w600,
                    color: agotada ? AppColors.muted : AppColors.carbon)),
            Text(
              agotada
                  ? 'Agotada'
                  : '+${formatoPesos(precio)}${hay != null && hay <= 10 ? ' · quedan $hay' : ''}',
              style: AppTextStyles.body(size: 11.5, color: agotada ? AppColors.tomate : AppColors.verde),
            ),
          ]),
        ),
        if (agotada)
          const SizedBox.shrink()
        else
          CantidadStepper(
            compacto: true,
            valor: elegidas,
            maximo: _maximoPorUnidad(nombre),
            nombre: nombre,
            onCambiar: (n) => setState(() => n == 0 ? _unidades.remove(id) : _unidades[id] = n),
          ),
      ]),
    );
  }

  Widget _seccionAdiciones() {
    final elegidas = _elegidas.where((e) => !e.$1.id.startsWith('g_')).toList();
    final suma = elegidas.fold(0, (s, e) => s + e.$1.precio * e.$2);
    final cuantas = elegidas.fold(0, (s, e) => s + e.$2);
    return _Desplegable(
      icono: Icons.layers_outlined,
      titulo: 'Adiciones',
      ayuda: '${kAdiciones.length} opciones · desde +${formatoPesos(kAdiciones.map((a) => a.precio).reduce((a, b) => a < b ? a : b))}',
      resumen: cuantas == 0 ? null : '$cuantas ${cuantas == 1 ? 'adición' : 'adiciones'} · +${formatoPesos(suma)}',
      cuenta: cuantas,
      abierta: _abierta == _Seccion.adiciones,
      onTap: () => _alternar(_Seccion.adiciones),
      child: Column(children: [
        for (final a in kAdiciones) _filaConStock(id: a.id, nombre: a.nombre, precio: a.precio),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text('Toca el número para escribir la cantidad.',
              style: AppTextStyles.body(size: 11, color: AppColors.muted)),
        ),
      ]),
    );
  }

  Widget _seccionGaseosa() {
    final sabores = <String>{for (final g in _gaseosas) g.marca}.toList();
    final sabor = _sabor ?? sabores.first;
    final delSabor = _gaseosas.where((g) => g.marca == sabor).toList();
    final elegidas = _elegidas.where((e) => e.$1.id.startsWith('g_')).toList();
    final cuantas = elegidas.fold(0, (s, e) => s + e.$2);
    return _Desplegable(
      icono: Icons.local_drink_outlined,
      titulo: 'Gaseosa',
      ayuda: 'Acompáñalo con una bien fría',
      resumen: cuantas == 0
          ? null
          : elegidas.map((e) => '${e.$2}× ${e.$1.nombre.replaceFirst('Gaseosa ', '')}').join(', '),
      cuenta: cuantas,
      abierta: _abierta == _Seccion.gaseosa,
      onTap: () => _alternar(_Seccion.gaseosa),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          height: 40,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final s in sabores)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(s),
                  selected: s == sabor,
                  showCheckmark: false,
                  selectedColor: AppColors.carbon,
                  backgroundColor: AppColors.crema,
                  side: BorderSide(color: s == sabor ? AppColors.carbon : AppColors.borde),
                  labelStyle: AppTextStyles.body(
                      size: 12.5, weight: FontWeight.w600, color: s == sabor ? Colors.white : AppColors.carbon),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(100)),
                  onSelected: (_) => setState(() => _sabor = s),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 8),
        for (final g in delSabor)
          _filaConStock(
            id: 'g_${g.id}',
            nombre: g.name,
            precio: g.price,
            foto: AppImage(
              g.imageAsset,
              fallbackUrl: g.imageUrl,
              placeholderIcon: Icons.local_drink_outlined,
              width: 44,
              height: 44,
              enVitrina: true,
              borderRadius: BorderRadius.circular(10),
            ),
          ),
      ]),
    );
  }

  Widget _seccionIndicaciones() => _Desplegable(
        icono: Icons.edit_note_rounded,
        titulo: 'Indicaciones para cocina',
        ayuda: 'Quita ingredientes o escribe cómo lo quieres',
        resumen: _notaParaCocina.isEmpty ? null : _notaParaCocina,
        cuenta: _sin.length + (_nota.text.trim().isEmpty ? 0 : 1),
        abierta: _abierta == _Seccion.indicaciones,
        onTap: () => _alternar(_Seccion.indicaciones),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (_producto.ingredientes.isNotEmpty) ...[
            Text('Sin…', style: AppTextStyles.heading(size: 12)),
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final i in _producto.ingredientes)
                FilterChip(
                  label: Text(i),
                  selected: _sin.contains(i),
                  selectedColor: AppColors.tomate.withValues(alpha: 0.15),
                  checkmarkColor: AppColors.tomate,
                  backgroundColor: AppColors.crema,
                  side: BorderSide(color: _sin.contains(i) ? AppColors.tomate : AppColors.borde),
                  labelStyle: AppTextStyles.body(
                      size: 12.5,
                      color: _sin.contains(i) ? AppColors.tomate : AppColors.carbon).copyWith(
                      decoration: _sin.contains(i) ? TextDecoration.lineThrough : null),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(100)),
                  onSelected: (_) => setState(() => _sin.contains(i) ? _sin.remove(i) : _sin.add(i)),
                ),
            ]),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _nota,
            maxLength: 150,
            minLines: 1,
            maxLines: 3,
            onChanged: (_) => setState(() {}),
            style: AppTextStyles.body(size: 13.5),
            decoration: InputDecoration(
              hintText: 'Ej.: bien asada, salsas aparte…',
              hintStyle: AppTextStyles.body(size: 13, color: AppColors.muted),
              filled: true,
              fillColor: AppColors.crema,
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
            ),
          ),
        ]),
      );
}

/// Una sección plegable de la ficha: ícono, título y, cerrada, lo elegido.
class _Desplegable extends StatelessWidget {
  final IconData icono;
  final String titulo;
  final String ayuda;
  final String? resumen;
  final int cuenta;
  final bool abierta;
  final VoidCallback onTap;
  final Widget child;

  const _Desplegable({
    required this.icono,
    required this.titulo,
    required this.ayuda,
    required this.resumen,
    required this.cuenta,
    required this.abierta,
    required this.onTap,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final activa = abierta || resumen != null;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        color: abierta ? AppColors.mostaza.withValues(alpha: 0.04) : Colors.transparent,
        border: const Border(bottom: BorderSide(color: AppColors.borde)),
      ),
      child: Column(children: [
        InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
            child: Row(children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: activa ? AppColors.mostaza : AppColors.mostaza.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icono, size: 21, color: activa ? Colors.white : AppColors.mostaza),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Flexible(child: Text(titulo, style: AppTextStyles.heading(size: 14.5))),
                    if (cuenta > 0) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                        decoration: BoxDecoration(
                            color: AppColors.mostaza, borderRadius: BorderRadius.circular(100)),
                        child: Text('$cuenta',
                            style: AppTextStyles.heading(size: 10.5, color: Colors.white)),
                      ),
                    ],
                  ]),
                  const SizedBox(height: 2),
                  Text(
                    !abierta && resumen != null ? resumen! : ayuda,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.body(
                      size: 11.5,
                      weight: !abierta && resumen != null ? FontWeight.w600 : FontWeight.w400,
                      color: !abierta && resumen != null ? AppColors.mostaza : AppColors.muted,
                    ),
                  ),
                ]),
              ),
              AnimatedRotation(
                turns: abierta ? 0.5 : 0,
                duration: const Duration(milliseconds: 200),
                child: Icon(Icons.keyboard_arrow_down_rounded,
                    color: abierta ? AppColors.mostaza : AppColors.muted),
              ),
            ]),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: abierta
              ? Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), child: child)
              : const SizedBox(width: double.infinity),
        ),
      ]),
    );
  }
}

class _CircleButton extends StatelessWidget {
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _CircleButton({
    required this.icon,
    required this.onTap,
    this.color = AppColors.carbon,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.94),
          shape: BoxShape.circle,
          boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 8)],
        ),
        child: Icon(icon, size: 19, color: color),
      ),
    );
  }
}
