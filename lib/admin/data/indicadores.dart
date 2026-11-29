import '../../models/order.dart';
import '../../models/product.dart';
import '../models/permisos.dart';
import 'admin_mock.dart' as ejemplo;
import 'admin_repository.dart';

/// Un insumo por debajo de su mínimo (alerta del dashboard).
class AlertaInsumo {
  final String nombre;
  final String unidad;
  final double stock;
  final double minimo;
  const AlertaInsumo(this.nombre, this.unidad, this.stock, this.minimo);

  bool get esCritico => stock <= minimo / 2;
}

/// Un producto en «Más vendidos», con su foto.
class Vendido {
  final String nombre;
  final String categoria;
  final String imageAsset;
  final String imageUrl;
  final int unidades;
  const Vendido(this.nombre, this.categoria, this.imageAsset, this.imageUrl, this.unidades);
}

/// Una serie de la gráfica de ventas.
class SerieVentas {
  final List<int> valores;
  final List<String> etiquetas;
  final String detalle;
  const SerieVentas(this.valores, this.etiquetas, this.detalle);
  int get total => valores.fold(0, (t, v) => t + v);
}

/// Los números del dashboard. Con sesión del backend salen de las ventas,
/// el inventario y los pedidos reales; sin ella (pruebas, demostración),
/// de los datos de ejemplo.
class Indicadores {
  final List<AlertaInsumo> insumosBajos;
  final int ventasHoy;
  final int numVentasHoy;
  final int ticketPromedio;
  final List<Vendido> masVendidos;
  final Map<ejemplo.PeriodoVentas, SerieVentas> series;
  final bool reales;

  const Indicadores({
    required this.insumosBajos,
    required this.ventasHoy,
    required this.numVentasHoy,
    required this.ticketPromedio,
    required this.masVendidos,
    required this.series,
    required this.reales,
  });

  factory Indicadores.de(AdminRepository repo, List<Order> pedidos, {DateTime? hoy}) {
    final ahora = hoy ?? DateTime.now();
    final masVendidos = _masVendidos(pedidos);

    if (!repo.esDelServidor(ModuloAdmin.ventas)) {
      return Indicadores(
        insumosBajos: [
          for (final i in ejemplo.insumosBajos) AlertaInsumo(i.nombre, i.unidad, i.stock, i.minimo)
        ],
        ventasHoy: ejemplo.ventasHoy,
        numVentasHoy: pedidos.where((p) => p.status == OrderStatus.entregado).length,
        ticketPromedio: pedidos.isEmpty
            ? 0
            : (pedidos.fold<int>(0, (s, p) => s + p.total) / pedidos.length).round(),
        masVendidos: masVendidos.isNotEmpty
            ? masVendidos
            : [
                for (final v in ejemplo.masVendidos)
                  if (v.producto != null)
                    Vendido(v.producto!.name, v.producto!.category, v.producto!.imageAsset,
                        v.producto!.imageUrl, v.unidades)
              ],
        series: {
          for (final p in ejemplo.PeriodoVentas.values) p: SerieVentas(p.valores, p.etiquetas, p.detalle)
        },
        reales: false,
      );
    }

    // Ventas reales: fila del panel [3 fecha AAAA-MM-DD, 7 total, 8 estado]; las anuladas no cuentan
    final ventas = <(DateTime, int)>[];
    for (final r in repo.registros(ModuloAdmin.ventas)) {
      final f = r.datos['fila'];
      if (f is! List || f.length < 9) continue;
      if ('${f[8]}'.toLowerCase().startsWith('anulad')) continue;
      final fecha = DateTime.tryParse('${f[3]}'.length >= 10 ? '${f[3]}'.substring(0, 10) : '');
      final total = f[7] is num ? (f[7] as num).round() : int.tryParse('${f[7]}') ?? 0;
      if (fecha != null) ventas.add((fecha, total));
    }
    final dia = DateTime(ahora.year, ahora.month, ahora.day);
    bool mismoDia(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;
    final deHoy = ventas.where((v) => mismoDia(v.$1, dia)).toList();
    final ultimos30 = ventas.where((v) => !v.$1.isBefore(dia.subtract(const Duration(days: 29)))).toList();

    // Insumos reales bajo su mínimo
    final bajos = <AlertaInsumo>[];
    for (final r in repo.registros(ModuloAdmin.inventario)) {
      final d = r.datos;
      if (d['estado'] != 'ACTIVO') continue;
      final stock = (d['stock'] as num?)?.toDouble() ?? 0;
      final minimo = (d['minimo'] as num?)?.toDouble() ?? 0;
      if (minimo > 0 && stock <= minimo) {
        bajos.add(AlertaInsumo(r.titulo, '${d['medida'] ?? 'und'}', stock, minimo));
      }
    }
    bajos.sort((a, b) => (a.stock / a.minimo).compareTo(b.stock / b.minimo));

    const letras = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];
    const meses = ['E', 'F', 'M', 'A', 'M', 'J', 'J', 'A', 'S', 'O', 'N', 'D'];
    final dias = [for (var i = 6; i >= 0; i--) dia.subtract(Duration(days: i))];
    final semanas = [for (var i = 3; i >= 0; i--) dia.subtract(Duration(days: 7 * i + 6))];
    int suma(bool Function(DateTime) cual) => ventas.where((v) => cual(v.$1)).fold(0, (s, v) => s + v.$2);

    return Indicadores(
      insumosBajos: bajos.take(5).toList(),
      ventasHoy: deHoy.fold(0, (s, v) => s + v.$2),
      numVentasHoy: deHoy.length,
      ticketPromedio: ultimos30.isEmpty ? 0 : (ultimos30.fold(0, (s, v) => s + v.$2) / ultimos30.length).round(),
      masVendidos: masVendidos,
      series: {
        ejemplo.PeriodoVentas.semana: SerieVentas(
          [for (final d in dias) suma((f) => mismoDia(f, d))],
          [for (final d in dias) letras[d.weekday - 1]],
          'Cada barra es un día',
        ),
        ejemplo.PeriodoVentas.mes: SerieVentas(
          [for (final s in semanas) suma((f) => !f.isBefore(s) && f.isBefore(s.add(const Duration(days: 7))))],
          ['S1', 'S2', 'S3', 'S4'],
          'Últimas 4 semanas',
        ),
        ejemplo.PeriodoVentas.ano: SerieVentas(
          [for (var m = 1; m <= 12; m++) suma((f) => f.year == ahora.year && f.month == m)],
          meses,
          'Cada barra es un mes de ${ahora.year}',
        ),
      },
      reales: true,
    );
  }

  /// Los 5 productos más pedidos (sin contar los cancelados ni rechazados).
  static List<Vendido> _masVendidos(List<Order> pedidos) {
    final unidades = <String, int>{};
    final linea = <String, OrderLine>{};
    for (final p in pedidos) {
      if (p.status == OrderStatus.cancelado || p.status == OrderStatus.rechazado) continue;
      for (final l in p.lineas) {
        unidades[l.nombre] = (unidades[l.nombre] ?? 0) + l.cantidad;
        linea.putIfAbsent(l.nombre, () => l);
      }
    }
    final orden = unidades.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return [
      for (final e in orden.take(5))
        () {
          final l = linea[e.key]!;
          // La foto del menú actual si la línea no la trae
          Product? m;
          for (final x in demoProducts) {
            if (x.name.toLowerCase() == e.key.toLowerCase()) m = x;
          }
          return Vendido(e.key, l.categoria.isNotEmpty ? l.categoria : m?.category ?? '',
              l.imageAsset.isNotEmpty ? l.imageAsset : m?.imageAsset ?? '',
              l.imageUrl.isNotEmpty ? l.imageUrl : m?.imageUrl ?? '', e.value);
        }(),
    ];
  }
}
