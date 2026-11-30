import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Dirección del backend.
/// - Celular por USB: `adb reverse tcp:3000 tcp:3000` y basta con localhost.
/// - Misma red WiFi: `flutter run --dart-define=API_URL=http://<IP del PC>:3000/api`.
/// - Producción: la URL pública del backend con el mismo --dart-define.
const String kApiUrl =
    String.fromEnvironment('API_URL', defaultValue: 'http://localhost:3000/api');

/// Error con el mensaje que manda el backend (ya en español) y su código.
class ApiError implements Exception {
  final int status;
  final String mensaje;

  const ApiError(this.status, this.mensaje);

  /// 0 = no hubo respuesta (sin internet, servidor apagado o lento).
  bool get sinConexion => status == 0;

  @override
  String toString() => mensaje;
}

/// Habla con el backend del Parche: guarda el token de la sesión y convierte
/// cada respuesta `{ ok, data, mensaje }` en `data` o en un [ApiError].
class Api {
  Api._();

  static const _claveToken = 'token_sesion';
  static const _claveUrl = 'url_servidor';

  /// Las pruebas lo cambian por un MockClient (package:http/testing.dart).
  static http.Client cliente = http.Client();
  static String? _token;

  static bool get tieneSesion => _token != null;

  static String _url = kApiUrl;

  /// La dirección del backend en uso: la que se eligió en la app (Servidor,
  /// en el inicio de sesión) o, si no, la de la compilación.
  static String get url => _url;

  /// Lee el token y el servidor guardados al abrir la app (sobreviven al cierre).
  static Future<void> cargarToken() async {
    final prefs = await SharedPreferences.getInstance();
    _token = prefs.getString(_claveToken);
    _url = prefs.getString(_claveUrl) ?? kApiUrl;
  }

  /// «192.168.0.5:3000», «https://algo.trycloudflare.com» o la URL completa
  /// con /api: todo queda como `http(s)://host[:puerto]/api`.
  static String normalizarUrl(String texto) {
    var u = texto.trim().replaceAll(RegExp(r'/+$'), '');
    if (u.isEmpty) return kApiUrl;
    if (!RegExp(r'^https?://', caseSensitive: false).hasMatch(u)) u = 'http://$u';
    if (!u.endsWith('/api')) u = '$u/api';
    return u;
  }

  /// Prueba el servidor (GET /health) y, si responde, lo deja guardado.
  /// null o vacío vuelve al de la compilación.
  static Future<void> cambiarServidor(String? texto) async {
    final nueva = normalizarUrl(texto ?? '');
    final http.Response r;
    try {
      r = await cliente.get(Uri.parse('$nueva/health')).timeout(const Duration(seconds: 60));
    } catch (_) {
      throw ApiError(0, 'No se pudo conectar con $nueva. Revisa la dirección y que el servidor esté encendido.');
    }
    if (r.statusCode != 200) throw ApiError(r.statusCode, 'En $nueva no responde el backend del Parche.');
    _url = nueva;
    final prefs = await SharedPreferences.getInstance();
    if (nueva == kApiUrl) {
      await prefs.remove(_claveUrl);
    } else {
      await prefs.setString(_claveUrl, nueva);
    }
  }

  static Future<void> guardarToken(String? token) async {
    _token = token;
    final prefs = await SharedPreferences.getInstance();
    if (token == null) {
      await prefs.remove(_claveToken);
    } else {
      await prefs.setString(_claveToken, token);
    }
  }

  static Future<dynamic> get(String ruta) => _enviar('GET', ruta);

  /// GET de una lista: si el servidor responde otra cosa, es un error con
  /// aviso (no un cierre de la app).
  static Future<List<Map<String, dynamic>>> lista(String ruta) async {
    final datos = await get(ruta);
    if (datos is! List) throw const ApiError(0, 'El servidor respondió algo inesperado.');
    return [for (final d in datos.whereType<Map>()) d.cast<String, dynamic>()];
  }
  static Future<dynamic> post(String ruta, [Object? cuerpo]) =>
      _enviar('POST', ruta, cuerpo);
  static Future<dynamic> patch(String ruta, [Object? cuerpo]) =>
      _enviar('PATCH', ruta, cuerpo);
  static Future<dynamic> put(String ruta, [Object? cuerpo]) =>
      _enviar('PUT', ruta, cuerpo);
  static Future<dynamic> borrar(String ruta) => _enviar('DELETE', ruta);

  static Future<dynamic> _enviar(String metodo, String ruta,
      [Object? cuerpo]) async {
    final uri = Uri.parse('$_url$ruta');
    final headers = {
      'Content-Type': 'application/json',
      if (_token != null) 'Authorization': 'Bearer $_token',
    };
    final request = http.Request(metodo, uri)..headers.addAll(headers);
    if (metodo != 'GET' && metodo != 'DELETE') request.body = jsonEncode(cuerpo ?? const {});

    final http.Response respuesta;
    try {
      // 60 s: el plan gratis de Render tarda ~1 min en despertar tras estar inactivo
      respuesta = await http.Response.fromStream(
          await cliente.send(request).timeout(const Duration(seconds: 60)));
    } on TimeoutException {
      throw const ApiError(0, 'El servidor tardó demasiado. Intenta de nuevo.');
    } catch (_) {
      throw const ApiError(
          0, 'No hay conexión con el servidor. Revisa tu internet.');
    }

    Object? json;
    try {
      json = jsonDecode(utf8.decode(respuesta.bodyBytes));
    } catch (_) {
      json = null;
    }
    final mapa = json is Map<String, dynamic> ? json : const <String, dynamic>{};

    if (respuesta.statusCode == 401 && _token != null) {
      // Token vencido o inválido: la sesión se cierra sola
      await guardarToken(null);
    }
    if (respuesta.statusCode >= 400) {
      throw ApiError(respuesta.statusCode,
          mapa['mensaje']?.toString() ?? 'Error ${respuesta.statusCode}');
    }
    return mapa['data'];
  }

  static final Map<String, Future<Uint8List?>> _comprobantes = {};

  /// La imagen de un comprobante (el backend la manda como data URL dentro de
  /// `data.imagen`, igual que a la web). Se guarda en memoria: no se repite.
  static Future<Uint8List?> comprobante(int idPedido, int indice) =>
      _comprobantes.putIfAbsent('$idPedido/$indice', () async {
        try {
          final data = await get('/pedidos/$idPedido/comprobantes/$indice');
          final url = data is Map ? data['imagen']?.toString() ?? '' : '';
          final coma = url.indexOf(',');
          return coma < 0 ? null : base64Decode(url.substring(coma + 1));
        } catch (_) {
          _comprobantes.remove('$idPedido/$indice');
          return null;
        }
      });

  /// Las imágenes que el backend guarda en la base llegan como
  /// "/imagenes/12": se les pone delante el servidor.
  static String imagen(String? url) {
    if (url == null || url.isEmpty) return '';
    if (url.startsWith('http')) return url;
    // Las fotos guardadas en la base se sirven en /api/imagenes/:id (como en la web)
    if (url.startsWith('/imagenes/')) return '$_url$url';
    return _url.replaceFirst(RegExp(r'/api$'), '') + url;
  }
}
