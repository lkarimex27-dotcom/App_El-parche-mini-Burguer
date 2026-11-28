import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../models/order.dart';
import '../models/precio.dart';
import '../services/api.dart';
import '../services/pedidos_api.dart';
import '../services/validar_comprobante.dart';
import '../state/app_scope.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../widgets/logo_pago.dart';
import '../widgets/primary_button.dart';

enum _MetodoPago { efectivo, nequi, bancolombia }

extension on _MetodoPago {
  String get nombre => switch (this) {
        _MetodoPago.efectivo => 'Efectivo',
        _MetodoPago.nequi => 'Nequi',
        _MetodoPago.bancolombia => 'Bancolombia',
      };
  bool get esTransferencia => this != _MetodoPago.efectivo;
}

/// Las cuentas del negocio (las mismas de la página web).
const _cuentas = [
  ('Bancolombia · ahorros', '02177586911', 'Zuleima Ochoa Ochoa'),
  ('Llave 1', '1044501637', 'Ron Bedoya P'),
  ('Llave 2', '1035222927', 'Zuleima Ochoa'),
];

/// El comprobante viaja dentro del pedido como imagen en texto: el backend
/// acepta hasta 900.000 caracteres.
const _maxComprobante = 900000;

/// Finalizar pedido: cómo se recibe, quién lo recibe, cómo se paga y el
/// total real (con la tarifa del barrio). El pedido se crea en el backend,
/// que vuelve a calcular todo y aplica las reglas del negocio.
class PaymentScreen extends StatefulWidget {
  /// Subtotal del carrito (sin domicilio): el domicilio sale del barrio.
  final int total;
  const PaymentScreen({super.key, required this.total});

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  bool _aDomicilio = true;
  _MetodoPago _metodo = _MetodoPago.efectivo;

  final _nombre = TextEditingController();
  final _telefono = TextEditingController();
  final _direccion = TextEditingController();
  final _notas = TextEditingController();
  final _valor = TextEditingController();

  List<Barrio>? _barrios;
  String? _errorBarrios;
  Barrio? _barrio;

  String? _comprobanteNombre;
  Uint8List? _comprobanteBytes;
  bool _cargando = false;
  bool _enviando = false;

  /// Paso del pedido, como en la web: 0 Entrega, 1 Pago, 2 Revisión.
  int _paso = 0;

  /// El pedido lo recibe otra persona: se escriben su nombre y su teléfono.
  bool _otraPersona = false;

  /// Revisando si la imagen parece un comprobante; y si se usó una que no.
  bool _revisando = false;
  bool _dudoso = false;

  bool get _tieneComprobante => _comprobanteBytes != null;

  int get _subtotal => AppScope.carritoSinEscuchar(context).subtotal;
  int get _domicilio => _aDomicilio ? (_barrio?.costo ?? 0) : 0;
  int get _total => _subtotal + _domicilio;

  /// Desde $150.000 se confirma con un abono del 50% por transferencia.
  bool get _pideAbono => _total >= kMontoAprobacion;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final usuario = AppScope.usuarioSinEscuchar(context);
      _nombre.text = usuario.nombre;
      _telefono.text = usuario.telefono;
      _direccion.text = usuario.direccionPrincipal?.detalle ?? '';
      _ajustarValor();
      _cargarBarrios();
    });
  }

  @override
  void dispose() {
    for (final c in [_nombre, _telefono, _direccion, _notas, _valor]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _cargarBarrios() async {
    setState(() => _errorBarrios = null);
    try {
      final barrios = await cargarBarrios();
      if (!mounted) return;
      setState(() {
        _barrios = barrios;
        _barrio ??= _barrioDeLaDireccion(barrios);
        _ajustarValor();
      });
    } on ApiError catch (e) {
      if (mounted) setState(() => _errorBarrios = e.mensaje);
    }
  }

  /// El barrio que nombra la dirección guardada (el nombre más largo que
  /// aparezca, para no confundir «Cabañas» con «Cabañitas»).
  Barrio? _barrioDeLaDireccion(List<Barrio> barrios) {
    String normal(String s) => s.toLowerCase()
        .replaceAll(RegExp('[áà]'), 'a').replaceAll(RegExp('[éè]'), 'e')
        .replaceAll(RegExp('[íì]'), 'i').replaceAll(RegExp('[óò]'), 'o')
        .replaceAll(RegExp('[úù]'), 'u').replaceAll('ñ', 'n');
    final direccion = normal(_direccion.text);
    if (direccion.isEmpty) return null;
    Barrio? elegido;
    for (final b in barrios) {
      final nombre = normal(b.nombre);
      if (RegExp(r'\b' + RegExp.escape(nombre) + r'\b').hasMatch(direccion) &&
          (elegido == null || nombre.length > elegido.nombre.length)) {
        elegido = b;
      }
    }
    return elegido;
  }

  /// Lo que se transfiere: el total, o la mitad cuando el pedido pide abono.
  void _ajustarValor() {
    final valor = _pideAbono ? (_total / 2).ceil() : _total;
    _valor.text = valor.toString();
  }

  void _elegirEntrega(bool aDomicilio) {
    setState(() {
      _aDomicilio = aDomicilio;
      _ajustarValor();
    });
  }

  void _elegirBarrio(Barrio? barrio) {
    setState(() {
      _barrio = barrio;
      _ajustarValor();
    });
  }

  /// Pregunta de dónde sacar la imagen: galería o archivos.
  Future<void> _elegirOrigen() async {
    if (_cargando) return;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        decoration: const BoxDecoration(
          color: AppColors.crema,
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.borde,
                  borderRadius: BorderRadius.circular(100),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text('¿De dónde tomamos el comprobante?',
                style: AppTextStyles.heading(size: 15)),
            const SizedBox(height: 2),
            Text('Busca la captura de la transferencia',
                style: AppTextStyles.body(size: 11.5, color: AppColors.muted)),
            const SizedBox(height: 16),
            _OpcionOrigen(
              icon: Icons.photo_library_outlined,
              titulo: 'Galería',
              detalle: 'Las fotos y capturas de tu celular',
              onTap: () {
                Navigator.of(context).pop();
                _desdeGaleria();
              },
            ),
            const SizedBox(height: 10),
            _OpcionOrigen(
              icon: Icons.folder_open_outlined,
              titulo: 'Archivos',
              detalle: 'Descargas, Drive y demás carpetas',
              onTap: () {
                Navigator.of(context).pop();
                _desdeArchivos();
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _desdeGaleria() async {
    setState(() => _cargando = true);
    try {
      // Reducida para que quepa en el pedido (y suba rápido con datos móviles)
      final foto = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1000,
        maxHeight: 1600,
        imageQuality: 70,
      );
      if (foto == null) return;
      _guardarComprobante(await foto.readAsBytes(), foto.name);
    } catch (e) {
      _avisarError('No pudimos abrir la galería');
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _desdeArchivos() async {
    setState(() => _cargando = true);
    try {
      final archivo = await FilePicker.pickFile(type: FileType.image);
      if (archivo == null) return;
      _guardarComprobante(await archivo.readAsBytes(), archivo.name);
    } catch (e) {
      _avisarError('No pudimos abrir tus archivos');
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  /// Como en la web: se lee la imagen y, si no parece un comprobante (banco,
  /// valor, «transferencia exitosa»…), se avisa; el cliente puede usarla igual
  /// y el pedido llega marcado para que el personal la revise con cuidado.
  Future<void> _guardarComprobante(Uint8List bytes, String nombre) async {
    if (!mounted) return;
    if (_comoDataUrl(bytes, nombre).length > _maxComprobante) {
      _avisarError('La imagen es muy pesada. Elígela desde la Galería (se reduce sola) o toma una captura.');
      return;
    }
    setState(() => _revisando = true);
    final ok = await revisarComprobante(bytes);
    if (!mounted) return;
    setState(() => _revisando = false);
    if (!ok) {
      final usar = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          icon: const Icon(Icons.receipt_long_outlined, color: AppColors.tomate, size: 30),
          title: Text('Esta imagen no parece un comprobante',
              textAlign: TextAlign.center, style: AppTextStyles.heading(size: 16)),
          content: Text(
            'No encontramos datos de una transferencia en esta imagen (banco, valor, referencia o «transferencia exitosa»). '
            'Sube la captura que te muestra Nequi o Bancolombia al terminar el pago.',
            textAlign: TextAlign.center,
            style: AppTextStyles.body(size: 13),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Elegir otra imagen')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.mostaza),
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Es mi comprobante, usarla'),
            ),
          ],
        ),
      );
      if (usar != true || !mounted) return;
    }
    setState(() {
      _comprobanteBytes = bytes;
      _comprobanteNombre = nombre;
      _dudoso = !ok;
    });
  }

  String _comoDataUrl(Uint8List bytes, String nombre) {
    final n = nombre.toLowerCase();
    final tipo = n.endsWith('.png') ? 'png' : n.endsWith('.webp') ? 'webp' : 'jpeg';
    return 'data:image/$tipo;base64,${base64Encode(bytes)}';
  }

  void _quitarComprobante() {
    setState(() {
      _comprobanteBytes = null;
      _comprobanteNombre = null;
      _dudoso = false;
    });
  }

  /// «Lo recibe otra persona»: se borran nombre y teléfono para escribir los
  /// suyos; al quitarlo vuelven los de la cuenta (igual que en la web).
  void _alternarOtraPersona(bool otra) {
    final usuario = AppScope.usuarioSinEscuchar(context);
    setState(() {
      _otraPersona = otra;
      _nombre.text = otra ? '' : usuario.nombre;
      _telefono.text = otra ? '' : usuario.telefono;
    });
  }

  void _avisarError(String mensaje) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: AppColors.tomate,
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.all(14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          content: Text(mensaje,
              style: AppTextStyles.body(size: 12.5, color: Colors.white)),
        ),
      );
  }

  /// Lo que falta en cada paso (null = listo para seguir).
  String? _faltaEn(int paso) => switch (paso) {
        0 => _faltaEntrega(),
        1 => _faltaPago(),
        _ => _faltaEntrega() ?? _faltaPago(),
      };

  String? _faltaEntrega() {
    if (_nombre.text.trim().length < 2) return 'Escribe el nombre de quien recibe.';
    if (_telefono.text.replaceAll(RegExp(r'\D'), '').length < 7) {
      return 'Escribe un teléfono de contacto válido.';
    }
    if (_aDomicilio) {
      if (_direccion.text.trim().length < 3) return 'Escribe la dirección de entrega.';
      if (_barrio == null) return 'Elige tu barrio para calcular el domicilio.';
      if (_barrio!.costo == null) {
        return 'Todavía no tenemos la tarifa de domicilio para ${_barrio!.nombre}. Elige recoger en el local o escríbenos por WhatsApp.';
      }
    }
    return null;
  }

  String? _faltaPago() {
    if (_pideAbono && !_metodo.esTransferencia) {
      return 'Los pedidos de \$150.000 o más se confirman con un abono del 50% por transferencia.';
    }
    if (_metodo.esTransferencia) {
      if (!_tieneComprobante) return 'Sube el comprobante de la transferencia.';
      if ((int.tryParse(_valor.text) ?? 0) <= 0) return 'Escribe cuánto transferiste.';
    }
    return null;
  }

  /// Crea el pedido en el backend. Devuelve `true` al carrito para que se vacíe.
  /// Continuar al siguiente paso (revisando el actual) o, en el último, enviar.
  Future<void> _siguiente() async {
    final falta = _faltaEn(_paso);
    if (falta != null) {
      _avisarError(falta);
      return;
    }
    if (_paso < 2) {
      setState(() => _paso++);
      return;
    }
    await _confirmarPedido();
  }

  Future<void> _confirmarPedido() async {
    final falta = _faltaEn(2);
    if (falta != null) {
      _avisarError(falta);
      return;
    }
    setState(() => _enviando = true);
    try {
      final pedido = await crearPedido(
        carrito: AppScope.carritoSinEscuchar(context),
        nombre: _nombre.text,
        telefono: _telefono.text,
        aDomicilio: _aDomicilio,
        direccion: _direccion.text,
        barrio: _barrio,
        pago: _metodo.nombre,
        comprobanteDataUrl: _metodo.esTransferencia && _comprobanteBytes != null
            ? _comoDataUrl(_comprobanteBytes!, _comprobanteNombre ?? '')
            : null,
        valorTransferido: _metodo.esTransferencia ? int.tryParse(_valor.text) : null,
        comprobanteDudoso: _dudoso,
        notas: _notas.text,
      );
      if (!mounted) return;
      AppScope.pedidosSinEscuchar(context).agregarDelBackend(pedido);
      Navigator.of(context).pop(true);
    } on ApiError catch (e) {
      _avisarError(e.mensaje);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  String _peso(Uint8List bytes) {
    final kb = bytes.lengthInBytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(0)} KB';
    return '${(kb / 1024).toStringAsFixed(1)} MB';
  }

  // ───────────────────────────── Secciones ─────────────────────────────

  Widget _titulo(String texto, {String? ayuda}) => Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(texto, style: AppTextStyles.heading(size: 15)),
            if (ayuda != null) ...[
              const SizedBox(height: 2),
              Text(ayuda, style: AppTextStyles.body(size: 11.5, color: AppColors.muted)),
            ],
          ],
        ),
      );

  TextStyle get _textoCampo => AppTextStyles.body(size: 14);

  InputDecoration _campo(String hint, IconData icono) => InputDecoration(
        hintText: hint,
        hintStyle: AppTextStyles.body(size: 14, color: AppColors.muted),
        prefixIcon: Icon(icono, size: 20, color: AppColors.mostaza),
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: AppColors.borde)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: AppColors.borde)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: AppColors.mostaza, width: 1.6)),
      );

  Widget _entrega() => Row(
        children: [
          Expanded(
            child: _OpcionGrande(
              icon: Icons.delivery_dining_rounded,
              titulo: 'Domicilio',
              detalle: 'Te lo llevamos',
              selected: _aDomicilio,
              onTap: () => _elegirEntrega(true),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _OpcionGrande(
              icon: Icons.storefront_rounded,
              titulo: 'Recoger',
              detalle: 'Pasas por él',
              selected: !_aDomicilio,
              onTap: () => _elegirEntrega(false),
            ),
          ),
        ],
      );

  Widget _barrioSelector() {
    if (_barrios == null) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.borde)),
        child: Row(children: [
          if (_errorBarrios == null)
            const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                    strokeWidth: 2, valueColor: AlwaysStoppedAnimation(AppColors.mostaza)))
          else
            const Icon(Icons.wifi_off_rounded, size: 18, color: AppColors.tomate),
          const SizedBox(width: 10),
          Expanded(
            child: Text(_errorBarrios ?? 'Cargando barrios…',
                style: AppTextStyles.body(size: 12)),
          ),
          if (_errorBarrios != null)
            TextButton(onPressed: _cargarBarrios, child: const Text('Reintentar')),
        ]),
      );
    }
    return DropdownButtonFormField<Barrio>(
      initialValue: _barrio,
      isExpanded: true,
      decoration: _campo('Elige tu barrio', Icons.location_city_rounded),
      borderRadius: BorderRadius.circular(14),
      menuMaxHeight: 360,
      items: [
        for (final b in _barrios!)
          DropdownMenuItem(
            value: b,
            child: Row(
              children: [
                Expanded(
                    child: Text(b.nombre,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.body(size: 13.5))),
                Text(b.costo == null ? 'Sin tarifa' : formatoPesos(b.costo!),
                    style: AppTextStyles.heading(
                        size: 12, color: b.costo == null ? AppColors.muted : AppColors.verde)),
              ],
            ),
          ),
      ],
      onChanged: _elegirBarrio,
    );
  }

  Widget _cuentasDelNegocio() => Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 6, 6),
        decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.borde)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Transfiere a cualquiera de estas cuentas',
                style: AppTextStyles.body(size: 11.5, color: AppColors.muted)),
            for (final (etiqueta, numero, titular) in _cuentas)
              Row(
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(etiqueta, style: AppTextStyles.body(size: 11, color: AppColors.muted)),
                          Text(numero, style: AppTextStyles.heading(size: 15)),
                          Text(titular, style: AppTextStyles.body(size: 11)),
                        ],
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Copiar número',
                    icon: const Icon(Icons.copy_rounded, size: 18, color: AppColors.mostaza),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: numero));
                      ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(SnackBar(
                            behavior: SnackBarBehavior.floating,
                            content: Text('Número copiado: $numero')));
                    },
                  ),
                ],
              ),
          ],
        ),
      );

  Widget _resumen() {
    Widget fila(String a, String b, {bool fuerte = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            Expanded(
                child: Text(a,
                    style: fuerte
                        ? AppTextStyles.heading(size: 14, color: Colors.white)
                        : AppTextStyles.body(size: 12.5, color: Colors.white70))),
            Text(b,
                style: fuerte
                    ? AppTextStyles.heading(size: 22, color: AppColors.ambar)
                    : AppTextStyles.body(size: 12.5, color: Colors.white)),
          ]),
        );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: AppColors.carbon, borderRadius: BorderRadius.circular(16)),
      child: Column(children: [
        fila('Productos', formatoPesos(_subtotal)),
        fila(
            'Domicilio',
            !_aDomicilio
                ? 'Sin costo'
                : _barrio == null
                    ? 'Elige tu barrio'
                    : _barrio!.costo == null
                        ? 'Por confirmar'
                        : formatoPesos(_barrio!.costo!)),
        const Divider(color: Colors.white24, height: 18),
        fila('Total', formatoPesos(_total), fuerte: true),
        if (_pideAbono)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
                'Pedido de \$150.000 o más: se confirma con un abono del 50% (${formatoPesos((_total / 2).ceil())}) por transferencia; el resto lo pagas al recibir.',
                style: AppTextStyles.body(size: 11, color: Colors.white70)),
          ),
      ]),
    );
  }

  /// Recuadro para tocar cuando todavía no hay comprobante.
  Widget _zonaDeSubida() {
    return GestureDetector(
      onTap: _elegirOrigen,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 22),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.mostaza, width: 1.6),
        ),
        child: Column(
          children: [
            if (_cargando)
              const SizedBox(
                width: 26,
                height: 26,
                child: CircularProgressIndicator(
                  strokeWidth: 2.4,
                  valueColor: AlwaysStoppedAnimation(AppColors.mostaza),
                ),
              )
            else
              const Icon(Icons.upload_rounded, color: AppColors.mostaza, size: 26),
            const SizedBox(height: 10),
            Text(
              _cargando ? 'Abriendo…' : 'Toca para subir tu comprobante',
              style: AppTextStyles.body(size: 12.5, weight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const _Pista(icon: Icons.photo_library_outlined, texto: 'Galería'),
                const SizedBox(width: 8),
                Text('o', style: AppTextStyles.body(size: 11, color: AppColors.muted)),
                const SizedBox(width: 8),
                const _Pista(icon: Icons.folder_open_outlined, texto: 'Archivos'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Ya hay imagen: se ve, y se puede cambiar o quitar.
  Widget _vistaPrevia() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.verde, width: 1.6),
      ),
      child: Column(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.memory(
              _comprobanteBytes!,
              width: double.infinity,
              height: 180,
              fit: BoxFit.contain,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(Icons.check_circle_rounded, size: 18, color: AppColors.verde),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _comprobanteNombre ?? 'comprobante',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.body(size: 12, weight: FontWeight.w600),
                    ),
                    Text(_peso(_comprobanteBytes!),
                        style: AppTextStyles.body(size: 10.5, color: AppColors.muted)),
                  ],
                ),
              ),
              TextButton(
                onPressed: _elegirOrigen,
                child: Text('Cambiar',
                    style: AppTextStyles.heading(size: 11.5, color: AppColors.mostaza)),
              ),
              TextButton(
                onPressed: _quitarComprobante,
                child: Text('Quitar',
                    style: AppTextStyles.heading(size: 11.5, color: AppColors.tomate)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const pasos = ['Entrega', 'Pago', 'Revisión'];
    return PopScope(
      // La flecha atrás vuelve al paso anterior; desde Entrega, al carrito
      canPop: _paso == 0,
      onPopInvokedWithResult: (salio, _) {
        if (!salio && _paso > 0) setState(() => _paso--);
      },
      child: Scaffold(
        backgroundColor: AppColors.crema,
        appBar: AppBar(
          backgroundColor: AppColors.crema,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          iconTheme: const IconThemeData(color: AppColors.carbon),
          title: Text('Finalizar pedido', style: AppTextStyles.heading(size: 17)),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(58),
            child: _Pasos(pasos: pasos, actual: _paso, onIr: (p) {
              if (p < _paso) setState(() => _paso = p);
            }),
          ),
        ),
        body: Column(
          children: [
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: ListView(
                  key: ValueKey(_paso),
                  padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
                  children: switch (_paso) {
                    0 => _pasoEntrega(),
                    1 => _pasoPago(),
                    _ => _pasoRevision(),
                  },
                ),
              ),
            ),
            Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                boxShadow: [BoxShadow(color: Color(0x14000000), blurRadius: 16, offset: Offset(0, -4))],
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
                  child: Row(children: [
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Total', style: AppTextStyles.body(size: 11.5, color: AppColors.muted)),
                        Text(formatoPesos(_total), style: AppTextStyles.heading(size: 19, color: AppColors.verde)),
                      ],
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: PrimaryButton(
                        label: _enviando
                            ? 'Enviando pedido…'
                            : _paso < 2
                                ? 'Continuar'
                                : 'Hacer pedido',
                        onPressed: _enviando || _revisando ? null : _siguiente,
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _pasoEntrega() => [
        _titulo('¿Cómo lo recibes?'),
        _entrega(),
        if (_aDomicilio) ...[
          const SizedBox(height: 12),
          TextField(
            controller: _direccion,
            style: _textoCampo,
            minLines: 1,
            maxLines: 2,
            textCapitalization: TextCapitalization.sentences,
            decoration: _campo('Dirección (calle, número, apto…)', Icons.home_rounded),
          ),
          const SizedBox(height: 10),
          _barrioSelector(),
          if (_barrio?.minutos != null && _barrio?.costo != null)
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 4),
              child: Text('Llega en unos ${_barrio!.minutos} min después de salir de cocina.',
                  style: AppTextStyles.body(size: 11.5, color: AppColors.muted)),
            ),
        ],
        _titulo('¿Quién lo recibe?'),
        // Como en la web: si lo recibe otra persona se escriben sus datos
        Material(
          color: _otraPersona ? AppColors.mostaza.withValues(alpha: 0.08) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: _otraPersona ? AppColors.mostaza : AppColors.borde),
          ),
          child: SwitchListTile(
            value: _otraPersona,
            onChanged: _alternarOtraPersona,
            activeThumbColor: AppColors.mostaza,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            title: Text('El pedido lo recibe otra persona', style: AppTextStyles.body(size: 13.5, weight: FontWeight.w600)),
            subtitle: Text('Escribe el nombre y el teléfono de quien lo recibe',
                style: AppTextStyles.body(size: 11.5, color: AppColors.muted)),
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _nombre,
          style: _textoCampo,
          textCapitalization: TextCapitalization.words,
          decoration: _campo(_otraPersona ? 'Nombre de quien recibe' : 'Nombre', Icons.person_rounded),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _telefono,
          style: _textoCampo,
          keyboardType: TextInputType.phone,
          decoration: _campo(_otraPersona ? 'Teléfono de quien recibe' : 'Teléfono', Icons.phone_rounded),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _notas,
          style: _textoCampo,
          maxLength: 300,
          textCapitalization: TextCapitalization.sentences,
          decoration: _campo('Indicaciones para la entrega (opcional)', Icons.sticky_note_2_rounded)
              .copyWith(counterText: ''),
        ),
      ];

  List<Widget> _pasoPago() => [
        _titulo('¿Cómo pagas?'),
        for (final metodo in _MetodoPago.values) ...[
          _MetodoTile(
            metodo: metodo.nombre,
            subtitle: switch (metodo) {
              _MetodoPago.efectivo => _pideAbono ? 'No disponible desde \$150.000' : 'Pagas al recibir tu pedido',
              _ => 'Transferencia con código QR o llave',
            },
            selected: _metodo == metodo,
            onTap: () => setState(() => _metodo = metodo),
          ),
          const SizedBox(height: 10),
        ],
        if (_metodo.esTransferencia) ...[
          _cuentasDelNegocio(),
          if (_metodo == _MetodoPago.bancolombia) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.borde),
              ),
              child: Column(children: [
                Text('O escanea el QR desde la app de Bancolombia',
                    textAlign: TextAlign.center, style: AppTextStyles.body(size: 12, color: AppColors.muted)),
                const SizedBox(height: 10),
                Image.asset('assets/images/qr-bancolombia.png', height: 190),
              ]),
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: _valor,
            style: _textoCampo,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: _campo(_pideAbono ? 'Valor transferido (mínimo el 50%)' : 'Valor transferido',
                Icons.attach_money_rounded),
          ),
          const SizedBox(height: 12),
          Text('Comprobante de la transferencia', style: AppTextStyles.heading(size: 13)),
          const SizedBox(height: 8),
          if (_revisando)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 26),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
              child: Column(children: [
                const CircularProgressIndicator(valueColor: AlwaysStoppedAnimation(AppColors.mostaza)),
                const SizedBox(height: 12),
                Text('Revisando el comprobante…', style: AppTextStyles.body(size: 12.5)),
              ]),
            )
          else if (_tieneComprobante)
            _vistaPrevia()
          else
            _zonaDeSubida(),
          if (_dudoso && _tieneComprobante)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('Lo revisaremos con cuidado: no parecía un comprobante.',
                  style: AppTextStyles.body(size: 11.5, color: AppColors.tomate)),
            ),
        ],
        const SizedBox(height: 18),
        _resumen(),
      ];

  List<Widget> _pasoRevision() {
    final carrito = AppScope.carritoSinEscuchar(context);
    Widget tarjeta(IconData icono, String titulo, List<Widget> hijos, {int volverA = -1}) => Container(
          margin: const EdgeInsets.only(top: 12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.borde),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(icono, size: 18, color: AppColors.mostaza),
              const SizedBox(width: 8),
              Expanded(child: Text(titulo, style: AppTextStyles.heading(size: 14))),
              if (volverA >= 0)
                TextButton(
                  onPressed: () => setState(() => _paso = volverA),
                  child: Text('Cambiar', style: AppTextStyles.heading(size: 12, color: AppColors.mostaza)),
                ),
            ]),
            const SizedBox(height: 6),
            ...hijos,
          ]),
        );
    Text dato(String texto, {bool suave = false}) =>
        Text(texto, style: AppTextStyles.body(size: 13, color: suave ? AppColors.muted : AppColors.carbon));
    return [
      _titulo('Revisa tu pedido', ayuda: 'Así llega a la cocina. Si algo no está bien, cámbialo.'),
      tarjeta(Icons.receipt_long_rounded, 'Productos', [
        for (final l in carrito.lineas)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${l.cantidad} × ${l.product.name}', style: AppTextStyles.body(size: 13.5, weight: FontWeight.w600)),
                  if (l.salsas.isNotEmpty) dato('Salsas: ${l.salsas.map((s) => s.nombre).join(', ')}', suave: true),
                  if (l.adiciones.isNotEmpty)
                    dato('Con: ${l.adiciones.map((a) => l.cantidadDe(a) > 1 ? '${l.cantidadDe(a)}× ${a.nombre}' : a.nombre).join(', ')}',
                        suave: true),
                  if (l.nota.isNotEmpty) dato('Para cocina: ${l.nota}', suave: true),
                ]),
              ),
              Text(formatoPesos(l.total), style: AppTextStyles.body(size: 13, weight: FontWeight.w600)),
            ]),
          ),
      ]),
      tarjeta(_aDomicilio ? Icons.delivery_dining_rounded : Icons.storefront_rounded,
          _aDomicilio ? 'Domicilio' : 'Recoges en el local', [
        if (_aDomicilio) ...[
          dato(_direccion.text.trim()),
          dato('Barrio ${_barrio?.nombre ?? ''} · ${formatoPesos(_domicilio)}', suave: true),
        ],
        dato('Recibe: ${_nombre.text.trim()} · ${_telefono.text.trim()}${_otraPersona ? ' (otra persona)' : ''}'),
        if (_notas.text.trim().isNotEmpty) dato(_notas.text.trim(), suave: true),
      ], volverA: 0),
      tarjeta(Icons.payments_outlined, 'Pago', [
        Row(children: [
          LogoPago(metodo: _metodo.nombre, tamano: 36),
          const SizedBox(width: 10),
          Expanded(
            child: dato(_metodo.esTransferencia
                ? '${_metodo.nombre} · transferiste ${formatoPesos(int.tryParse(_valor.text) ?? 0)}'
                : 'Efectivo al recibir'),
          ),
        ]),
        if (_metodo.esTransferencia && _tieneComprobante)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.memory(_comprobanteBytes!, height: 120, fit: BoxFit.contain),
            ),
          ),
      ], volverA: 1),
      const SizedBox(height: 14),
      _resumen(),
    ];
  }
}

/// Los pasos del pedido arriba (como en la web): hecho, actual y pendiente.
class _Pasos extends StatelessWidget {
  final List<String> pasos;
  final int actual;
  final ValueChanged<int> onIr;
  const _Pasos({required this.pasos, required this.actual, required this.onIr});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
      child: Row(children: [
        for (var i = 0; i < pasos.length; i++) ...[
          InkWell(
            borderRadius: BorderRadius.circular(100),
            onTap: () => onIr(i),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: i <= actual ? AppColors.mostaza : Colors.white,
                  border: Border.all(color: i <= actual ? AppColors.mostaza : AppColors.borde, width: 1.5),
                ),
                child: i < actual
                    ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
                    : Text('${i + 1}',
                        style: AppTextStyles.heading(size: 12, color: i == actual ? Colors.white : AppColors.muted)),
              ),
              const SizedBox(width: 6),
              Text(pasos[i],
                  style: AppTextStyles.heading(
                      size: 12, color: i <= actual ? AppColors.carbon : AppColors.muted)),
            ]),
          ),
          if (i < pasos.length - 1)
            Expanded(
              child: Container(
                height: 2,
                margin: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: i < actual ? AppColors.mostaza : AppColors.borde,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
        ],
      ]),
    );
  }
}

/// Domicilio o Recoger: dos tarjetas grandes, fáciles de tocar.
class _OpcionGrande extends StatelessWidget {
  final IconData icon;
  final String titulo;
  final String detalle;
  final bool selected;
  final VoidCallback onTap;

  const _OpcionGrande({
    required this.icon,
    required this.titulo,
    required this.detalle,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
        decoration: BoxDecoration(
          color: selected ? AppColors.carbon : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: selected ? AppColors.carbon : AppColors.borde, width: 1.6),
        ),
        child: Column(
          children: [
            Icon(icon, size: 28, color: selected ? AppColors.ambar : AppColors.mostaza),
            const SizedBox(height: 6),
            Text(titulo,
                style: AppTextStyles.heading(
                    size: 14, color: selected ? Colors.white : AppColors.carbon)),
            Text(detalle,
                style: AppTextStyles.body(
                    size: 11, color: selected ? Colors.white70 : AppColors.muted)),
          ],
        ),
      ),
    );
  }
}

/// Una de las dos opciones de la hoja: Galería o Archivos.
class _OpcionOrigen extends StatelessWidget {
  final IconData icon;
  final String titulo;
  final String detalle;
  final VoidCallback onTap;

  const _OpcionOrigen({
    required this.icon,
    required this.titulo,
    required this.detalle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.borde),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppColors.crema2,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: AppColors.mostaza, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(titulo, style: AppTextStyles.heading(size: 13.5)),
                  const SizedBox(height: 2),
                  Text(detalle,
                      style:
                          AppTextStyles.body(size: 11, color: AppColors.muted)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
          ],
        ),
      ),
    );
  }
}

/// Los dos atajos que se ven dentro del recuadro de subida.
class _Pista extends StatelessWidget {
  final IconData icon;
  final String texto;
  const _Pista({required this.icon, required this.texto});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: AppColors.mostaza),
        const SizedBox(width: 4),
        Text(texto,
            style: AppTextStyles.body(size: 11.5, color: AppColors.carbon)),
      ],
    );
  }
}

class _MetodoTile extends StatelessWidget {
  final String metodo;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  const _MetodoTile({
    required this.metodo,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected ? AppColors.mostaza.withValues(alpha: 0.06) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: selected ? AppColors.mostaza : AppColors.borde, width: 1.6),
        ),
        child: Row(
          children: [
            LogoPago(metodo: metodo),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(metodo, style: AppTextStyles.heading(size: 14)),
                  Text(subtitle, style: AppTextStyles.body(size: 11.5, color: AppColors.muted)),
                ],
              ),
            ),
            Icon(selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                color: selected ? AppColors.mostaza : AppColors.borde),
          ],
        ),
      ),
    );
  }
}
