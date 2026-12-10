import 'package:flutter/foundation.dart';
import '../models/documento.dart';
import '../models/product.dart';
import '../models/rol.dart';
import '../services/api.dart';

class Direccion {
  final String id;
  final String alias;
  final String detalle;
  final String? indicaciones;

  const Direccion({
    required this.id,
    required this.alias,
    required this.detalle,
    this.indicaciones,
  });

  Direccion copyWith({String? alias, String? detalle, String? indicaciones}) =>
      Direccion(
        id: id,
        alias: alias ?? this.alias,
        detalle: detalle ?? this.detalle,
        indicaciones: indicaciones ?? this.indicaciones,
      );
}

/// Datos de la cuenta del cliente. Arranca vacío: se llena con lo que la
/// persona escribe al registrarse o al iniciar sesión, nunca con datos
/// inventados. Cuando conectes el backend, estos métodos son los que
/// llamarían a la API.
class UserModel extends ChangeNotifier {
  String nombre;
  String email;
  String telefono;
  String? tipoDocumento;
  String documento;

  /// Decide si entra a la app del cliente o al panel administrativo.
  Rol rol;

  /// Lo que dice el backend de la cuenta: su id, sus roles (ADMINISTRADOR,
  /// DOMICILIARIO, CLIENTE…) y qué puede hacer en cada módulo.
  int? idUsuario;
  List<String> rolesBackend = const [];
  Map<String, Set<String>> permisos = const {};

  /// Si el rol puede [privilegio] (VER, CREAR, EDITAR…) en [modulo] (PEDIDOS…).
  bool puede(String modulo, String privilegio) =>
      rolesBackend.contains('ADMINISTRADOR') ||
      (permisos[modulo]?.contains(privilegio) ?? false);

  final List<Direccion> _direcciones = [];
  String? _direccionPrincipalId;
  final Set<String> _favoritos = {};

  UserModel({
    this.nombre = '',
    this.email = '',
    this.telefono = '',
    this.tipoDocumento,
    this.documento = '',
    this.rol = Rol.cliente,
  });

  bool get tieneSesion => nombre.isNotEmpty || email.isNotEmpty;

  /// Primer nombre, para saludar sin que quede larguísimo.
  String get primerNombre {
    final partes = nombre.trim().split(RegExp(r'\s+'));
    return partes.first.isEmpty ? '' : partes.first;
  }

  /// Iniciales para el círculo del perfil en el encabezado.
  String get iniciales {
    final partes =
        nombre.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (partes.isEmpty) {
      return email.isEmpty ? '?' : email[0].toUpperCase();
    }
    if (partes.length == 1) return partes.first[0].toUpperCase();
    return (partes[0][0] + partes[1][0]).toUpperCase();
  }

  // ───────────────────────── Sesión y datos ─────────────────────────

  /// Entra con la cuenta real: el backend valida la clave y dice el rol.
  Future<void> iniciarSesion(String correo, String contrasena) async {
    final data = await Api.post('/auth/login', {
      'correo': correo.trim().toLowerCase(),
      'contrasena': contrasena,
    }) as Map<String, dynamic>;
    if (data['requiere_cambio_contrasena'] == true) {
      throw const ApiError(403,
          'Tu cuenta tiene una contraseña provisional. Cámbiala primero en la página web y vuelve a entrar.');
    }
    await Api.guardarToken(data['token'] as String?);
    _llenarDesde(data);
  }

  /// Crear cuenta, paso 1: el backend guarda los datos y envía un código de
  /// 6 dígitos al correo (la cuenta aún no existe).
  Future<void> solicitarRegistro({
    required String nombre,
    required String email,
    required String telefono,
    required String contrasena,
    String? tipoDocumento,
    String documento = '',
  }) =>
      Api.post('/auth/registro/solicitar', {
        'correo': email.trim().toLowerCase(),
        'contrasena': contrasena,
        'nombre': nombre.trim(),
        if (tipoDocumentoParaBackend(tipoDocumento) != null)
          'tipo_documento': tipoDocumentoParaBackend(tipoDocumento),
        if (documento.trim().isNotEmpty) 'documento': documento.trim(),
        if (telefono.trim().isNotEmpty) 'telefono': telefono.trim(),
      });

  /// Paso 2: con el código del correo se crea la cuenta y queda la sesión abierta.
  Future<void> confirmarRegistro(String email, String codigo) async {
    final data = await Api.post('/auth/registro/verificar', {
      'correo': email.trim().toLowerCase(),
      'codigo': codigo.trim(),
      // La pantalla de registro no deja seguir sin aceptar la política (Ley 1581)
      'acepta_datos': true,
    }) as Map<String, dynamic>;
    await Api.guardarToken(data['token'] as String?);
    _llenarDesde(data);
  }

  /// Al abrir la app: si quedó una sesión guardada, la retoma con los datos
  /// del backend. false = hay que iniciar sesión (o no hay conexión).
  Future<bool> restaurarSesion() async {
    await Api.cargarToken();
    if (!Api.tieneSesion) return false;
    try {
      _llenarDesde(await Api.get('/auth/me') as Map<String, dynamic>);
      return true;
    } on ApiError {
      return false;
    }
  }

  void _llenarDesde(Map<String, dynamic> data) {
    final u = (data['usuario'] as Map?)?.cast<String, dynamic>() ?? const {};
    idUsuario = (u['id_usuario'] as num?)?.toInt();
    nombre = (u['nombre'] as String?)?.trim() ?? '';
    email = (u['correo'] as String?) ?? '';
    telefono = (u['telefono'] as String?) ?? '';
    tipoDocumento = codigoDeTipoBackend(u['tipo_documento'] as String?);
    documento = (u['documento'] as String?) ?? '';
    if (nombre.isEmpty) nombre = _nombreDesdeCorreo(email);
    rolesBackend = [
      for (final r in (u['roles'] as List? ?? const [])) r.toString().toUpperCase()
    ];
    rol = rolDesdeBackend(rolesBackend);
    permisos = {
      for (final p in (data['permisos'] as List? ?? const []))
        if (p is Map)
          p['modulo'].toString(): {
            for (final x in (p['privilegios'] as List? ?? const [])) x.toString()
          },
    };
    // Las direcciones guardadas en la cuenta (textos) pasan a la libreta
    _direcciones
      ..clear()
      ..addAll([
        for (final (i, d) in (u['direcciones'] as List? ?? const []).indexed)
          if (d.toString().trim().isNotEmpty)
            Direccion(
                id: 'b$i',
                alias: i == 0 ? 'Principal' : 'Dirección ${i + 1}',
                detalle: d.toString().trim()),
      ]);
    _direccionPrincipalId = _direcciones.isEmpty ? null : _direcciones.first.id;
    notifyListeners();
  }

  /// Al crear la cuenta: guarda todo lo que la persona escribió.
  void registrar({
    required String nombre,
    required String email,
    required String telefono,
    String? tipoDocumento,
    String documento = '',
    Rol rol = Rol.cliente,
  }) {
    this.nombre = nombre.trim();
    this.email = email.trim();
    this.telefono = telefono.trim();
    this.tipoDocumento = tipoDocumento;
    this.documento = documento.trim();
    this.rol = rol;
    notifyListeners();
  }

  void cerrarSesion() {
    Api.guardarToken(null);
    idUsuario = null;
    rolesBackend = const [];
    permisos = const {};
    nombre = '';
    email = '';
    telefono = '';
    tipoDocumento = null;
    documento = '';
    rol = Rol.cliente;
    _direcciones.clear();
    _direccionPrincipalId = null;
    _favoritos.clear();
    notifyListeners();
  }

  static String _nombreDesdeCorreo(String email) {
    final local = email.split('@').first;
    final palabras = local
        .split(RegExp(r'[._\-]+'))
        .where((p) => p.isNotEmpty)
        .map((p) => p[0].toUpperCase() + p.substring(1).toLowerCase());
    return palabras.join(' ');
  }

  void actualizarDatos({
    String? nombre,
    String? email,
    String? telefono,
    String? tipoDocumento,
    String? documento,
  }) {
    if (nombre != null && nombre.trim().isNotEmpty) this.nombre = nombre.trim();
    if (email != null && email.trim().isNotEmpty) this.email = email.trim();
    if (telefono != null && telefono.trim().isNotEmpty) {
      this.telefono = telefono.trim();
    }
    if (tipoDocumento != null) this.tipoDocumento = tipoDocumento;
    if (documento != null) this.documento = documento.trim();
    notifyListeners();
  }

  // ─────────────────────────── Direcciones ──────────────────────────

  List<Direccion> get direcciones => List.unmodifiable(_direcciones);

  Direccion? get direccionPrincipal {
    for (final d in _direcciones) {
      if (d.id == _direccionPrincipalId) return d;
    }
    return _direcciones.isEmpty ? null : _direcciones.first;
  }

  bool esPrincipal(Direccion direccion) =>
      direccion.id == _direccionPrincipalId;

  void agregarDireccion({
    required String alias,
    required String detalle,
    String? indicaciones,
  }) {
    final direccion = Direccion(
      id: 'd${DateTime.now().microsecondsSinceEpoch}',
      alias: alias.trim(),
      detalle: detalle.trim(),
      indicaciones: indicaciones?.trim(),
    );
    _direcciones.add(direccion);
    _direccionPrincipalId ??= direccion.id;
    notifyListeners();
  }

  void actualizarDireccion(Direccion direccion) {
    final i = _direcciones.indexWhere((d) => d.id == direccion.id);
    if (i == -1) return;
    _direcciones[i] = direccion;
    notifyListeners();
  }

  void eliminarDireccion(Direccion direccion) {
    _direcciones.removeWhere((d) => d.id == direccion.id);
    if (_direccionPrincipalId == direccion.id) {
      _direccionPrincipalId =
          _direcciones.isEmpty ? null : _direcciones.first.id;
    }
    notifyListeners();
  }

  void marcarPrincipal(Direccion direccion) {
    _direccionPrincipalId = direccion.id;
    notifyListeners();
  }

  // ──────────────────────────── Favoritos ───────────────────────────

  Set<String> get favoritos => Set.unmodifiable(_favoritos);

  bool esFavorito(Product product) => _favoritos.contains(product.id);

  void alternarFavorito(Product product) {
    if (!_favoritos.remove(product.id)) _favoritos.add(product.id);
    notifyListeners();
  }

  List<Product> get productosFavoritos =>
      demoProducts.where((p) => _favoritos.contains(p.id)).toList();
}
