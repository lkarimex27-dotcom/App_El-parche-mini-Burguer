import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:parche_mini_burger/admin/data/admin_repository.dart';
import 'package:parche_mini_burger/services/comprobante_pdf.dart';

void main() {
  test('el comprobante de una venta es un PDF', () async {
    final venta = AdminRegistro(
      id: 'ven-1',
      idBackend: 1,
      titulo: 'VEN-0001 · Camila Ruiz',
      detalle: '',
      estado: 'Pagada',
      valor: 24000,
      datos: {
        'fila': [
          'VEN-0001', 'Admin', 'Camila Ruiz', '2026-11-29', 'Domicilio', 'Efectivo', 24000, 24000, 'Pagada',
          'PED-0010', 'Entregado',
          jsonEncode([
            {'name': 'Hamburguesa Sencilla', 'quantity': 2, 'price': 12000},
          ]),
        ],
      },
    );
    final bytes = await comprobanteVentaPdf(venta, emitido: DateTime(2026, 11, 29, 20, 30));
    expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
    expect(bytes.length, greaterThan(1000));
  });
}
