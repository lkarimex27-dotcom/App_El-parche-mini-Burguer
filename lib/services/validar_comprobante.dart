import 'dart:io';
import 'dart:typed_data';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

/// Palabras que trae un comprobante de transferencia (las mismas que revisa la
/// página web), sin tildes para que los errores de lectura no importen.
const _palabrasDeComprobante = [
  'nequi', 'bancolombia', 'daviplata', 'davivienda', 'bre-b', 'transferencia', 'transaccion', 'comprobante',
  'referencia', 'aprobacion', 'exitos', 'envio', 'enviaste', 'pagaste', 'pasaste', 'recibiste', 'valor', 'monto',
  'cuenta', 'destino', 'llave', 'ahorros', 'fecha', 'pago',
];

String _sinTildes(String s) => s
    .toLowerCase()
    .replaceAll(RegExp('[áà]'), 'a')
    .replaceAll(RegExp('[éè]'), 'e')
    .replaceAll(RegExp('[íì]'), 'i')
    .replaceAll(RegExp('[óò]'), 'o')
    .replaceAll(RegExp('[úù]'), 'u');

/// Si el texto leído parece un comprobante: dos palabras de comprobante, o una
/// y un valor en pesos (igual que la web).
bool pareceComprobante(String texto) {
  final t = _sinTildes(texto);
  final palabras = _palabrasDeComprobante.where(t.contains).length;
  final hayValor = RegExp(r'\$\s?\d{1,3}([.,]\d{3})+|\$\s?\d{4,}').hasMatch(t);
  return palabras >= 2 || (palabras == 1 && hayValor);
}

/// Lee la imagen en el celular (sin internet, con ML Kit) y dice si parece un
/// comprobante. Si no la puede leer, la deja pasar: el personal revisa todos
/// los comprobantes de todas formas.
Future<bool> revisarComprobante(Uint8List imagen) async {
  TextRecognizer? lector;
  File? archivo;
  try {
    archivo = File('${Directory.systemTemp.path}/comprobante_${DateTime.now().microsecondsSinceEpoch}.jpg');
    await archivo.writeAsBytes(imagen);
    lector = TextRecognizer(script: TextRecognitionScript.latin);
    final leido = await lector.processImage(InputImage.fromFilePath(archivo.path));
    return pareceComprobante(leido.text);
  } catch (_) {
    return true;
  } finally {
    await lector?.close().catchError((_) {});
    archivo?.delete().catchError((_) => archivo!);
  }
}
