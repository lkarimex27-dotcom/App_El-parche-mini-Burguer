import 'package:flutter_test/flutter_test.dart';
import 'package:parche_mini_burger/services/admin_api.dart';

/// Fila de producción: [0] código, [2] cantidad, [3] turno, [4] fecha, [5] hora, [8] estado, [12] historial.
List<dynamic> orden(String codigo, int cantidad, int turno, String estado, [String historial = '[]']) =>
    [codigo, 'Hamburguesa', cantidad, turno, '2026-11-29', '12:00', '', '', estado, '', 0, '', historial, '[]', '', '', ''];

void main() {
  test('PEPS: primero lo que está en cocina, luego por turno; las terminadas al final sin turno', () {
    final ahora = DateTime(2026, 11, 29, 12, 10);
    final cola = colaPeps([
      ({'id': 1}, orden('OP-3', 1, 3, 'Confirmado')),
      ({'id': 2}, orden('OP-9', 1, 9, 'Entregado')),
      ({'id': 3}, orden('OP-2', 2, 2, 'Recibido')),
      ({'id': 4}, orden('OP-5', 1, 5, 'En cocina', '[{"status":"En cocina","date":"2026-11-29","time":"12:00"}]')),
      ({'id': 5}, orden('OP-4', 1, 4, 'Confirmado')),
    ], ahora: ahora);

    expect([for (final c in cola) c.$2[0]], ['OP-5', 'OP-2', 'OP-3', 'OP-4', 'OP-9']);
    expect([for (final c in cola) c.$3], [1, 2, 3, 4, null]);
    // Dos fogones, 15 min por unidad: OP-5 lleva 10 de 15 → 5; OP-2 (2 und) → 30;
    // OP-3 va al fogón de OP-5 → 5+15=20; OP-4 al mismo → 35.
    expect([for (final c in cola) c.$4], [5, 30, 20, 35, null]);
  });

  test('la hora con AM/PM del historial también cuenta', () {
    final cola = colaPeps([
      ({'id': 1}, orden('OP-1', 1, 1, 'En cocina', '[{"status":"En cocina","date":"2026-11-29","time":"10:05:03 PM"}]')),
    ], ahora: DateTime(2026, 11, 29, 22, 15));
    expect(cola.single.$4, 5);
  });
}
