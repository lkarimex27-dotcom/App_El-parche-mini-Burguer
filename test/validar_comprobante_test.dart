import 'package:flutter_test/flutter_test.dart';
import 'package:parche_mini_burger/services/validar_comprobante.dart';

/// Misma regla que la web: dos palabras de comprobante, o una y un valor.
void main() {
  test('un comprobante de Nequi o Bancolombia pasa', () {
    expect(pareceComprobante('¡Envío exitoso! Nequi\nValor \$25.000\nReferencia M123'), isTrue);
    expect(pareceComprobante('Transferencia exitosa Bancolombia cuenta de ahorros'), isTrue);
    expect(pareceComprobante('PAGO \$ 18000'), isTrue); // una palabra y un valor
  });

  test('una foto cualquiera no', () {
    expect(pareceComprobante('Hamburguesa con queso y tocineta'), isFalse);
    expect(pareceComprobante(''), isFalse);
    expect(pareceComprobante('Nequi'), isFalse); // una sola palabra, sin valor
  });
}
