import 'package:flutter/material.dart';
import '../admin/screens/admin_nav_screen.dart';
import '../domiciliario/screens/domiciliario_nav_screen.dart';
import '../empleado/screens/empleado_nav_screen.dart';
import '../models/business_info.dart';
import '../models/rol.dart';
import '../services/api.dart';
import '../state/app_scope.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../widgets/aparicion.dart';
import '../widgets/app_form_field.dart';
import '../widgets/app_image.dart';
import '../widgets/app_logo.dart';
import '../widgets/primary_button.dart';
import '../widgets/social_button.dart';
import 'forgot_password_screen.dart';
import 'register_screen.dart';
import 'main_nav_screen.dart';

/// La pantalla con la que arranca cada rol (al entrar o al retomar la sesión).
Widget pantallaDeInicio(Rol rol) {
  if (rol.esDomiciliario) return const DomiciliarioNavScreen();
  if (rol.esEmpleado) return const EmpleadoNavScreen();
  if (rol.esDelPanel) return const AdminNavScreen();
  return const MainNavScreen();
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _intentoEntrar = false;
  bool _entrando = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  /// El backend valida el correo y la clave y dice el rol: cada quien entra
  /// a lo suyo (ya no hay claves fijas de panel dentro de la app).
  Future<void> _entrar() async {
    setState(() => _intentoEntrar = true);

    if (!_formKey.currentState!.validate()) {
      avisarCamposIncompletos(context);
      return;
    }
    if (_entrando) return;

    setState(() => _entrando = true);
    try {
      await AppScope.usuarioSinEscuchar(context)
          .iniciarSesion(_emailController.text, _passwordController.text);
      if (mounted) _abrirApp();
    } on ApiError catch (e) {
      if (mounted) avisarCamposIncompletos(context, e.mensaje);
    } finally {
      if (mounted) setState(() => _entrando = false);
    }
  }

  void _entrarCon(String proveedor) {
    // El backend todavía no tiene inicio de sesión con Google ni Apple
    avisarCamposIncompletos(context,
        'Entrar con $proveedor estará disponible pronto. Por ahora entra con tu correo.');
  }

  /// Cada rol a lo suyo: el repartidor a sus entregas, el empleado a su
  /// panel de operación, el administrador al panel completo y el cliente a
  /// la app de siempre.
  void _abrirApp() {
    final rol = AppScope.usuarioSinEscuchar(context).rol;
    Navigator.of(context).pushReplacement(rutaConFundido(pantallaDeInicio(rol)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const AppImage(
            '',
            fallbackUrl: BusinessInfo.fotoAmbiente,
            fit: BoxFit.cover,
          ),
          Container(color: Colors.black.withValues(alpha: 0.55)),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 24, 18, 20),
              child: Column(
                children: [
                  const AppLogo(height: 92, colorNombre: Colors.white),
                  const SizedBox(height: 26),
                  Container(
                    padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.95),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Form(
                      key: _formKey,
                      autovalidateMode: _intentoEntrar
                          ? AutovalidateMode.onUserInteraction
                          : AutovalidateMode.disabled,
                      child: Column(
                        children: [
                          Text('Inicia sesión',
                              textAlign: TextAlign.center,
                              style: AppTextStyles.heading(size: 15)),
                          const SizedBox(height: 16),
                          AppTextField(
                            controller: _emailController,
                            hint: 'Correo electrónico',
                            icon: Icons.mail_outline_rounded,
                            teclado: TextInputType.emailAddress,
                            obligatorio: true,
                            validarAdemas: (v) =>
                                !v.contains('@') || !v.contains('.')
                                    ? 'Correo no válido'
                                    : null,
                          ),
                          const SizedBox(height: 10),
                          AppTextField(
                            controller: _passwordController,
                            hint: 'Contraseña',
                            icon: Icons.lock_outline_rounded,
                            obscure: _obscurePassword,
                            obligatorio: true,
                            suffix: IconButton(
                              icon: Icon(
                                _obscurePassword
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined,
                                color: AppColors.muted,
                                size: 18,
                              ),
                              onPressed: () => setState(
                                  () => _obscurePassword = !_obscurePassword),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Align(
                            alignment: Alignment.centerRight,
                            child: GestureDetector(
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(
                                    builder: (_) =>
                                        const ForgotPasswordScreen()),
                              ),
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 4),
                                child: Text(
                                  '¿Olvidaste tu contraseña?',
                                  style: AppTextStyles.heading(
                                      size: 11, color: AppColors.mostaza),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          PrimaryButton(
                              label: _entrando ? 'Entrando…' : 'Iniciar sesión',
                              onPressed: _entrando ? null : _entrar),
                          Center(
                            child: TextButton.icon(
                              onPressed: () async {
                                await elegirServidor(context);
                                if (mounted) setState(() {});
                              },
                              icon: const Icon(Icons.dns_outlined, size: 16),
                              label: Text('Servidor: ${Api.url.replaceFirst(RegExp(r'^https?://'), '').replaceFirst(RegExp(r'/api$'), '')}',
                                  style: AppTextStyles.body(size: 11, color: AppColors.muted)),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              const Expanded(
                                  child: Divider(color: AppColors.borde)),
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 10),
                                child: Text('o continúa con',
                                    style: AppTextStyles.body(
                                        size: 10.5, color: AppColors.muted)),
                              ),
                              const Expanded(
                                  child: Divider(color: AppColors.borde)),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: SocialButton.google(
                                  onPressed: () => _entrarCon('Google'),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: SocialButton.apple(
                                  onPressed: () => _entrarCon('Apple'),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          GestureDetector(
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                  builder: (_) => const RegisterScreen()),
                            ),
                            child: RichText(
                              text: TextSpan(
                                style: AppTextStyles.body(
                                    size: 11.5, color: AppColors.carbon),
                                children: [
                                  const TextSpan(text: '¿No tienes cuenta? '),
                                  TextSpan(
                                    text: 'Crear una cuenta',
                                    style: AppTextStyles.heading(
                                        size: 11.5, color: AppColors.mostaza),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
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
}


/// Cambiar la dirección del backend sin reinstalar (otra red, un túnel o el
/// servidor en internet). Se prueba antes de guardarla.
Future<void> elegirServidor(BuildContext context) async {
  final campo = TextEditingController(text: Api.url);
  String? error;
  var probando = false;
  await showDialog<void>(
    context: context,
    builder: (dialogo) => StatefulBuilder(
      builder: (dialogo, set) => AlertDialog(
        title: const Text('Servidor'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Dirección del backend. Ej.: 192.168.0.5:3000 o https://…trycloudflare.com'),
          const SizedBox(height: 10),
          TextField(
            controller: campo,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: InputDecoration(errorText: error, errorMaxLines: 3),
          ),
        ]),
        actions: [
          TextButton(
            onPressed: probando
                ? null
                : () async {
                    set(() => probando = true);
                    await Api.cambiarServidor(null).catchError((_) {});
                    if (dialogo.mounted) Navigator.of(dialogo).pop();
                  },
            child: const Text('Predeterminado'),
          ),
          FilledButton(
            onPressed: probando
                ? null
                : () async {
                    set(() {
                      probando = true;
                      error = null;
                    });
                    try {
                      await Api.cambiarServidor(campo.text);
                      if (dialogo.mounted) Navigator.of(dialogo).pop();
                    } on ApiError catch (e) {
                      set(() {
                        probando = false;
                        error = e.mensaje;
                      });
                    }
                  },
            child: Text(probando ? 'Probando…' : 'Probar y guardar'),
          ),
        ],
      ),
    ),
  );
}
