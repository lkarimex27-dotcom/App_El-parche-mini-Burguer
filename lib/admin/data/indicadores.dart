import '../../models/order.dart';
import '../../services/admin_api.dart' show colaPeps;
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

/// Una orden en la cola de producción con su turno y cuándo estaría lista.
class EnCola {
  final String codigo;
  final String producto;
  final int turno;
  final int minutos;
  const EnCola(this.codigo, this.producto, this.turno, this.minutos);

  /// shortcut: 45 min fijo como «tiempo crítico»; pasarlo a configuración si el negocio lo pide.
  static const minutosCriticos = 45;
  bool get critico => minutos >= minutosCriticos;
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
  final List<Vendido> menosVendidos;
  final Map<ejemplo.PeriodoVentas, SerieVentas> series;
  /// Lo devuelto en cada período (mismos cortes que [series]).
  final Map<ejemplo.PeriodoVentas, int> devoluciones;
  /// Órdenes activas en orden PEPS.
  final List<EnCola> cola;
  final bool reales;

  const Indicadores({
    required this.insumosBajos,
    required this.ventasHoy,
    required this.numVentasHoy,
    required this.ticketPromedio,
    required this.masVendidos,
    this.menosVendidos = const [],
    required this.series,
    this.devoluciones = const {},
    this.cola = const [],
    required this.reales,
  });

  factory Indicadores.de(AdminRepository repo, List<Order> pedidos, {DateTime? hoy}) {
    final ahora = hoy ?? DateTime.now();
    final ranking = _ranking(pedidos);
    final masVendidos = ranking.take(5).toList();
    // Los de abajo del ranking (sin repetir los del top), del que menos se vendió
    final menosVendidos = ranking.skip(5).toList().reversed.take(5).toList();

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

    // Devoluciones: fila del panel [5 fecha, 8 total, 9 estado]; las anuladas no cuentan
    final devueltas = <(DateTime, int)>[];
    for (final r in repo.registros(ModuloAdmin.devoluciones)) {
      final f = r.datos['fila'];
      if (f is! List || f.length < 9) continue;
      if (f.length > 9 && '${f[9]}'.toLowerCase().startsWith('anulad')) continue;
      final fecha = DateTime.tryParse('${f[5]}'.length >= 10 ? '${f[5]}'.substring(0, 10) : '');
      final total = f[8] is num ? (f[8] as num).round() : int.tryParse('${f[8]}') ?? 0;
      if (fecha != null) devueltas.add((fecha, total));
    }
    int devuelto(bool Function(DateTime) cual) => devueltas.where((v) => cual(v.$1)).fold(0, (s, v) => s + v.$2);
    final inicioSemanas = semanas.first;

    final cola = [
      for (final (_, f, turno, minutos) in colaPeps([
        for (final r in repo.registros(ModuloAdmin.produccion))
          if (r.datos['fila'] case final List f) (r.datos, f)
      ], ahora: ahora))
        if (turno != null) EnCola('${f.elementAtOrNull(0) ?? ''}', '${f.elementAtOrNull(1) ?? ''}', turno, minutos ?? 0),
    ];

    return Indicadores(
      insumosBajos: bajos.take(5).toList(),
      ventasHoy: deHoy.fold(0, (s, v) => s + v.$2),
      numVentasHoy: deHoy.length,
      ticketPromedio: ultimos30.isEmpty ? 0 : (ultimos30.fold(0, (s, v) => s + v.$2) / ultimos30.length).round(),
      masVendidos: masVendidos,
      menosVendidos: menosVendidos,
      devoluciones: {
        ejemplo.PeriodoVentas.semana: devuelto((f) => !f.isBefore(dias.first) && !f.isAfter(dia)),
        ejemplo.PeriodoVentas.mes: devuelto((f) => !f.isBefore(inicioSemanas) && !f.isAfter(dia)),
        ejemplo.PeriodoVentas.ano: devuelto((f) => f.year == ahora.year),
      },
      cola: cola,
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

  /// Los productos del más al menos pedido (sin contar los cancelados ni rechazados).
  static List<Vendido> _ranking(List<Order> pedidos) {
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
      for (final e in orden)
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
