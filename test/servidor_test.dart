import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:parche_mini_burger/services/api.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() async {
    Api.cliente = http.Client();
    await Api.cargarToken();
  });

  test('normaliza lo que se escribe a http(s)://host/api', () {
    expect(Api.normalizarUrl('192.168.0.5:3000'), 'http://192.168.0.5:3000/api');
    expect(Api.normalizarUrl('https://abc.trycloudflare.com/'), 'https://abc.trycloudflare.com/api');
    expect(Api.normalizarUrl('http://10.0.0.2:3000/api'), 'http://10.0.0.2:3000/api');
  });

  test('solo guarda el servidor si responde /health, y queda tras reabrir', () async {
    final pedidas = <Uri>[];
    Api.cliente = MockClient((r) async {
      pedidas.add(r.url);
      return r.url.host == 'bueno.test' ? http.Response('{"ok":true}', 200) : http.Response('no', 404);
    });

    await expectLater(Api.cambiarServidor('malo.test'), throwsA(isA<ApiError>()));
    expect(Api.url, isNot(contains('malo.test')));

    await Api.cambiarServidor('https://bueno.test');
    expect(Api.url, 'https://bueno.test/api');
    expect(pedidas.last.toString(), 'https://bueno.test/api/health');

    await Api.cargarToken();
    expect(Api.url, 'https://bueno.test/api');
  });
}
