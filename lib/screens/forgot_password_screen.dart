import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/business_info.dart';
import '../services/api.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../widgets/app_image.dart';
import '../widgets/app_logo.dart';
import '../widgets/primary_button.dart';

enum _Paso { correo, codigo, nueva }

/// Recuperar la contraseña en tres pasos:
/// 1. El cliente escribe su correo.
/// 2. Le llega un código de 6 dígitos y lo escribe.
/// 3. Crea su contraseña nueva.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  _Paso _paso = _Paso.correo;

  final _correo = TextEditingController();
  final _codigo = TextEditingController();
  final _nueva = TextEditingController();
  final _confirmar = TextEditingController();

  /// El backend manda el código al correo y, al verificarlo, entrega una
  /// llave de un solo uso para poner la contraseña nueva.
  String? _token;
  bool _ocupado = false;

  String? _error;
  bool _ocultarNueva = true;

  int _segundosParaReenviar = 0;
  Timer? _contador;

  @override
  void dispose() {
    _contador?.cancel();
    _correo.dispose();
    _codigo.dispose();
    _nueva.dispose();
    _confirmar.dispose();
    super.dispose();
  }

  // ───────────────────────────── Pasos ─────────────────────────────

  Future<void> _enviarCodigo({bool reenvio = false}) async {
    final correo = _correo.text.trim();
    if (!correo.contains('@') || !correo.contains('.')) {
      setState(() => _error = 'Escribe un correo válido');
      return;
    }
    setState(() => _ocupado = true);
    try {
      // El backend responde igual exista o no la cuenta (no dice qué correos están registrados)
      await Api.post('/auth/recuperar', {'correo': correo});
    } on ApiError catch (e) {
      if (mounted) setState(() { _error = e.mensaje; _ocupado = false; });
      return;
    }
    if (!mounted) return;
    setState(() {
      _ocupado = false;
      _error = null;
      _paso = _Paso.codigo;
      _codigo.clear();
    });
    _iniciarContador();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        backgroundColor: AppColors.carbon,
        content: Text(
          reenvio ? 'Te reenviamos el código a $correo.' : 'Si $correo tiene cuenta, te llegó un código de 6 dígitos.',
          style: AppTextStyles.body(size: 12.5, color: Colors.white),
        ),
      ));
  }

  void _iniciarContador() {
    _contador?.cancel();
    setState(() => _segundosParaReenviar = 30);
    _contador = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        _segundosParaReenviar--;
        if (_segundosParaReenviar <= 0) timer.cancel();
      });
    });
  }

  Future<void> _verificarCodigo() async {
    final codigo = _codigo.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(codigo)) {
      setState(() => _error = 'El código tiene 6 dígitos');
      return;
    }
    setState(() => _ocupado = true);
    try {
      final data = await Api.post('/auth/recuperar/verificar', {'correo': _correo.text.trim(), 'codigo': codigo});
      _token = data is Map ? data['token']?.toString() : null;
    } on ApiError catch (e) {
      if (mounted) setState(() { _error = e.mensaje; _ocupado = false; });
      return;
    }
    if (!mounted) return;
    setState(() {
      _ocupado = false;
      _error = null;
      _paso = _Paso.nueva;
    });
  }

  /// Las mismas reglas que el backend: 8 o más, mayúscula, minúscula y número.
  static String? reglaContrasena(String c) {
    if (c.length < 8) return 'La contraseña debe tener al menos 8 caracteres';
    if (!RegExp('[A-Z]').hasMatch(c)) return 'La contraseña debe incluir una mayúscula';
    if (!RegExp('[a-z]').hasMatch(c)) return 'La contraseña debe incluir una minúscula';
    if (!RegExp(r'\d').hasMatch(c)) return 'La contraseña debe incluir un número';
    return null;
  }

  Future<void> _guardarContrasena() async {
    final regla = reglaContrasena(_nueva.text);
    if (regla != null) {
      setState(() => _error = regla);
      return;
    }
    if (_nueva.text != _confirmar.text) {
      setState(() => _error = 'Las dos contraseñas no son iguales');
      return;
    }
    setState(() => _ocupado = true);
    try {
      await Api.post('/auth/restablecer', {'correo': _correo.text.trim(), 'token': _token ?? '', 'nueva': _nueva.text});
    } on ApiError catch (e) {
      if (mounted) setState(() { _error = e.mensaje; _ocupado = false; });
      return;
    }
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: AppColors.verde,
          content: Text('Tu contraseña quedó actualizada. Ya puedes entrar.',
              style: AppTextStyles.body(size: 12.5, color: Colors.white)),
        ),
      );
  }

  void _volverAtras() {
    if (_paso == _Paso.correo) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _error = null;
      _paso = _paso == _Paso.nueva ? _Paso.codigo : _Paso.correo;
    });
  }

  // ───────────────────────────── Interfaz ────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const AppImage(
            'assets/images/logo parche miniburguer.jpeg',
            fallbackUrl: BusinessInfo.fotoAmbiente,
            fit: BoxFit.cover,
          ),
          Container(color: Colors.black.withValues(alpha: 0.6)),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
              child: Column(
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: IconButton(
                      onPressed: _volverAtras,
                      icon: const Icon(Icons.arrow_back, color: Colors.white),
                    ),
                  ),
                  const AppLogo(height: 72, colorNombre: Colors.white),
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.94),
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _Pasos(actual: _paso),
                        const SizedBox(height: 18),
                        ..._contenidoDelPaso(),
                        if (_error != null) ...[
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              const Icon(Icons.error_outline,
                                  size: 16, color: AppColors.tomate),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(_error!,
                                    style: AppTextStyles.body(
                                        size: 11.5, color: AppColors.tomate)),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _contenidoDelPaso() {
    switch (_paso) {
      case _Paso.correo:
        return [
          Text('¿Olvidaste tu contraseña?',
              textAlign: TextAlign.center,
              style: AppTextStyles.heading(size: 16)),
          const SizedBox(height: 6),
          Text(
            'Escribe el correo de tu cuenta y te mandamos\nun código de 6 dígitos.',
            textAlign: TextAlign.center,
            style: AppTextStyles.body(size: 12, color: AppColors.muted),
          ),
          const SizedBox(height: 18),
          _Campo(
            controller: _correo,
            hint: 'Correo electrónico',
            icon: Icons.mail_outline_rounded,
            teclado: TextInputType.emailAddress,
          ),
          const SizedBox(height: 18),
          PrimaryButton(label: _ocupado ? 'Enviando…' : 'Enviar código', onPressed: _ocupado ? null : _enviarCodigo),
        ];

      case _Paso.codigo:
        return [
          Text('Revisa tu correo',
              textAlign: TextAlign.center,
              style: AppTextStyles.heading(size: 16)),
          const SizedBox(height: 6),
          Text(
            'Mandamos un código de 6 dígitos a\n${_correo.text.trim()}',
            textAlign: TextAlign.center,
            style: AppTextStyles.body(size: 12, color: AppColors.muted),
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _codigo,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            maxLength: 6,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            style: AppTextStyles.heading(size: 22).copyWith(letterSpacing: 10),
            decoration: InputDecoration(
              counterText: '',
              hintText: '––––––',
              hintStyle: AppTextStyles.heading(size: 22, color: AppColors.borde)
                  .copyWith(letterSpacing: 10),
              filled: true,
              fillColor: Colors.white,
              contentPadding: const EdgeInsets.symmetric(vertical: 16),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: AppColors.borde),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide:
                    const BorderSide(color: AppColors.mostaza, width: 1.6),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Center(
            child: _segundosParaReenviar > 0
                ? Text(
                    'Puedes reenviarlo en $_segundosParaReenviar s',
                    style:
                        AppTextStyles.body(size: 11.5, color: AppColors.muted),
                  )
                : GestureDetector(
                    onTap: () => _enviarCodigo(reenvio: true),
                    child: Text('Reenviar código',
                        style: AppTextStyles.heading(
                            size: 12, color: AppColors.mostaza)),
                  ),
          ),
          const SizedBox(height: 16),
          PrimaryButton(label: _ocupado ? 'Verificando…' : 'Verificar código', onPressed: _ocupado ? null : _verificarCodigo),
        ];

      case _Paso.nueva:
        return [
          Text('Crea tu contraseña nueva',
              textAlign: TextAlign.center,
              style: AppTextStyles.heading(size: 16)),
          const SizedBox(height: 6),
          Text(
            'Mínimo 6 caracteres.',
            textAlign: TextAlign.center,
            style: AppTextStyles.body(size: 12, color: AppColors.muted),
          ),
          const SizedBox(height: 18),
          _Campo(
            controller: _nueva,
            hint: 'Contraseña nueva',
            icon: Icons.lock_outline_rounded,
            oculto: _ocultarNueva,
            onVerOcultar: () => setState(() => _ocultarNueva = !_ocultarNueva),
          ),
          const SizedBox(height: 12),
          _Campo(
            controller: _confirmar,
            hint: 'Confirmar contraseña',
            icon: Icons.lock_outline_rounded,
            oculto: _ocultarNueva,
          ),
          const SizedBox(height: 18),
          PrimaryButton(
              label: _ocupado ? 'Guardando…' : 'Guardar contraseña', onPressed: _ocupado ? null : _guardarContrasena),
        ];
    }
  }
}

/// Los tres puntitos que muestran en qué paso va.
class _Pasos extends StatelessWidget {
  final _Paso actual;
  const _Pasos({required this.actual});

  @override
  Widget build(BuildContext context) {
    final indice = _Paso.values.indexOf(actual);

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(_Paso.values.length * 2 - 1, (i) {
        if (i.isOdd) {
          return Container(
            width: 26,
            height: 2,
            color: i ~/ 2 < indice ? AppColors.mostaza : AppColors.borde,
          );
        }
        final paso = i ~/ 2;
        final hecho = paso <= indice;
        return Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: hecho ? AppColors.mostaza : Colors.white,
            shape: BoxShape.circle,
            border: Border.all(
              color: hecho ? AppColors.mostaza : AppColors.borde,
              width: 1.6,
            ),
          ),
          child: Text(
            '${paso + 1}',
            style: AppTextStyles.heading(
              size: 11,
              color: hecho ? Colors.white : AppColors.muted,
            ),
          ),
        );
      }),
    );
  }
}

class _Campo extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final IconData icon;
  final TextInputType? teclado;
  final bool oculto;
  final VoidCallback? onVerOcultar;

  const _Campo({
    required this.controller,
    required this.hint,
    required this.icon,
    this.teclado,
    this.oculto = false,
    this.onVerOcultar,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: teclado,
      obscureText: oculto,
      style: AppTextStyles.body(size: 13),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: AppTextStyles.body(size: 12.5, color: AppColors.muted),
        prefixIcon: Icon(icon, color: AppColors.mostaza, size: 20),
        suffixIcon: onVerOcultar == null
            ? null
            : IconButton(
                onPressed: onVerOcultar,
                icon: Icon(
                  oculto
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  size: 19,
                  color: AppColors.muted,
                ),
              ),
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.borde),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.mostaza, width: 1.6),
        ),
      ),
    );
  }
}
