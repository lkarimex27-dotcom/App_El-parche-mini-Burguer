import 'package:flutter_test/flutter_test.dart';
import 'package:parche_mini_burger/admin/data/admin_mock.dart';
import 'package:parche_mini_burger/admin/data/admin_repository.dart';
import 'package:parche_mini_burger/admin/data/indicadores.dart';
import 'package:parche_mini_burger/admin/models/permisos.dart';
import 'package:parche_mini_burger/models/order.dart';
import 'package:parche_mini_burger/models/precio.dart';

/// Con datos del backend el dashboard cuenta las ventas, el inventario y los
/// pedidos reales (nada de las cifras de ejemplo).
void main() {
  final hoy = DateTime(2026, 11, 28, 15);
  AdminRegistro venta(int id, String fecha, int total, [String estado = 'Activa']) => AdminRegistro(
      id: 'v$id', titulo: '', detalle: '', estado: estado, idBackend: id,
      datos: {'fila': ['VEN-$id', 'Ana', 'Carlos', fecha, '', '', total, total, estado]});

  test('ventas de hoy, ticket, insumos bajos y gráfica salen de los datos reales', () {
    final repo = AdminRepository()
      ..reemplazarConServidor({
        ModuloAdmin.ventas: [
          venta(1, '2026-11-28', 30000),
          venta(2, '2026-11-28', 20000),
          venta(3, '2026-11-28', 99000, 'Anulada'), // no cuenta
          venta(4, '2026-11-25', 10000),
        ],
        ModuloAdmin.inventario: [
          AdminRegistro(id: 'i1', titulo: 'Pan', detalle: '', estado: 'Stock bajo',
              datos: {'stock': 3, 'minimo': 10, 'medida': 'und', 'estado': 'ACTIVO'}),
          AdminRegistro(id: 'i2', titulo: 'Queso', detalle: '', estado: 'Disponible',
              datos: {'stock': 50, 'minimo': 10, 'medida': 'und', 'estado': 'ACTIVO'}),
        ],
      });
    final pedido = Order(
      id: 'PED-0001', fecha: hoy, status: OrderStatus.entregado, subtotal: 0, domicilio: 0, metodoPago: 'Efectivo',
      lineas: const [
        OrderLine(productId: '', nombre: 'Hamburguesa Mini', categoria: 'Hamburguesas', imageAsset: '', imageUrl: '',
            cantidad: 3, precioBase: 13000),
      ],
    );

    final ind = Indicadores.de(repo, [pedido], hoy: hoy);
    expect(ind.reales, isTrue);
    expect(ind.ventasHoy, 50000);
    expect(ind.numVentasHoy, 2);
    expect(ind.ticketPromedio, 20000); // (30+20+10)/3
    expect(ind.insumosBajos.single.nombre, 'Pan');
    expect(ind.masVendidos.single.unidades, 3);
    final semana = ind.series[PeriodoVentas.semana]!;
    expect(semana.valores.last, 50000);
    expect(semana.total, 60000);
  });

  test('sin sesión del backend se usan los datos de ejemplo', () {
    expect(Indicadores.de(AdminRepository(), const []).reales, isFalse);
  });

  test('las cantidades se escriben como en Colombia', () {
    expect(formatoCantidad(7000.0), '7.000');
    expect(formatoCantidad(11850), '11.850');
    expect(formatoCantidad(1.5), '1,5');
    expect(formatoCantidad(0), '0');
    expect(formatoCantidad(0.25), '0,25');
  });
}
