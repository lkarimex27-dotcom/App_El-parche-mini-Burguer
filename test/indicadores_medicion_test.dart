import 'package:flutter_test/flutter_test.dart';
import 'package:parche_mini_burger/admin/data/admin_mock.dart';
import 'package:parche_mini_burger/admin/data/admin_repository.dart';
import 'package:parche_mini_burger/admin/data/indicadores.dart';
import 'package:parche_mini_burger/admin/models/permisos.dart';

AdminRegistro fila(String id, List<dynamic> f) =>
    AdminRegistro(id: id, titulo: id, detalle: '', estado: '', datos: {'fila': f});

void main() {
  test('ventas vs devoluciones por período y cola con tiempo crítico', () {
    final hoy = DateTime(2026, 11, 29, 20);
    final repo = AdminRepository()
      ..reemplazarConServidor({
        // ventas: [3 fecha, 7 total, 8 estado]
        ModuloAdmin.ventas: [
          fila('v1', ['VEN-1', '', '', '2026-11-29', '', '', 0, 50000, 'Pagada']),
          fila('v2', ['VEN-2', '', '', '2026-03-10', '', '', 0, 30000, 'Pagada']),
        ],
        // devoluciones: [5 fecha, 8 total, 9 estado]; la anulada no cuenta
        ModuloAdmin.devoluciones: [
          fila('d1', ['DEV-1', '', '', '', '', '2026-11-28', '[]', 1, 8000, 'Activa']),
          fila('d2', ['DEV-2', '', '', '', '', '2026-02-01', '[]', 2, 5000, 'Activa']),
          fila('d3', ['DEV-3', '', '', '', '', '2026-11-29', '[]', 3, 9999, 'Anulada']),
        ],
        // producción: 4 unidades = 60 min → crítica; 1 unidad = 15 min
        ModuloAdmin.produccion: [
          fila('o1', ['OP-1', 'Combo grande', 4, 1, '2026-11-29', '19:50', '', '', 'Confirmado', '', 0, '', '[]', '[]', '', '', '']),
          fila('o2', ['OP-2', 'Mini', 1, 2, '2026-11-29', '19:55', '', '', 'Recibido', '', 0, '', '[]', '[]', '', '', '']),
          fila('o3', ['OP-3', 'Ya salió', 1, 3, '2026-11-29', '19:00', '', '', 'Entregado', '', 0, '', '[]', '[]', '', '', '']),
        ],
      });

    final ind = Indicadores.de(repo, const [], hoy: hoy);

    expect(ind.devoluciones[PeriodoVentas.semana], 8000);
    expect(ind.devoluciones[PeriodoVentas.ano], 13000);
    expect(ind.series[PeriodoVentas.ano]!.total, 80000);

    expect([for (final o in ind.cola) o.codigo], ['OP-1', 'OP-2']);
    expect([for (final o in ind.cola) o.minutos], [60, 15]);
    expect([for (final o in ind.cola) o.critico], [true, false]);
  });
}
