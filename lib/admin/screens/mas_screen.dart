import 'package:flutter/material.dart';
import '../../models/rol.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_text_styles.dart';
import '../models/permisos.dart';
import '../widgets/admin_states.dart';

/// Los módulos que no caben en el bottom nav. Solo se listan los que el
/// rol puede ver: lo que no tiene permiso, no aparece.
class MasScreen extends StatelessWidget {
  final Rol rol;
  final void Function(ModuloAdmin modulo) onAbrirModulo;

  const MasScreen({super.key, required this.rol, required this.onAbrirModulo});

  static const List<ModuloAdmin> _enLaBarra = [
    ModuloAdmin.dashboard,
    ModuloAdmin.pedidos,
    ModuloAdmin.produccion,
    ModuloAdmin.inventario,
  ];

  static const List<_Grupo> _grupos = [
    _Grupo('Abastecimiento', [
      ModuloAdmin.categoriasInsumos,
      ModuloAdmin.compras,
      ModuloAdmin.proveedores,
      ModuloAdmin.perdidas,
    ]),
    _Grupo('Catálogo', [
      ModuloAdmin.productos,
      ModuloAdmin.categorias,
      ModuloAdmin.fichasTecnicas,
      ModuloAdmin.noConformes,
    ]),
    _Grupo('Comercial', [
      ModuloAdmin.ventas,
      ModuloAdmin.clientes,
      ModuloAdmin.devoluciones,
    ]),
    // Usuarios y Roles se administran en la web (fuera del alcance de la móvil)
    _Grupo('Administración', [
      ModuloAdmin.perfil,
    ]),
  ];

  @override
  Widget build(BuildContext context) {
    final grupos = [
      for (final g in _grupos)
        _Grupo(
          g.titulo,
          g.modulos
              .where((m) => !_enLaBarra.contains(m) && puedeVer(rol, m))
              .toList(),
        )
    ].where((g) => g.modulos.isNotEmpty).toList();

    return Container(
      color: AppColors.crema,
      child: grupos.isEmpty
          ? const Center(
              child: AdminEmptyState(
                icono: Icons.lock_outline_rounded,
                titulo: 'No tienes más módulos',
                detalle: 'Tu rol solo trabaja con las pestañas de abajo.',
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
              children: [
                Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Color(0xFFB68C1C), Color(0xFFD29A42)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.only(
                      bottomLeft: Radius.circular(28),
                      bottomRight: Radius.circular(28),
                    ),
                  ),
                  padding: const EdgeInsets.fromLTRB(18, 18, 18, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.grid_view_rounded,
                              color: Colors.white, size: 20),
                          const SizedBox(width: 8),
                          Text('Más',
                              style: AppTextStyles.heading(
                                  size: 22, color: Colors.white)),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.white.withAlpha(28),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'Panel de servicios ${rol.label}',
                          style: AppTextStyles.body(
                              size: 12,
                              color: Colors.white,
                              weight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                for (final grupo in grupos) ...[
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(grupo.titulo.toUpperCase(),
                        style: AppTextStyles.body(
                            size: 11,
                            color: AppColors.muted,
                            weight: FontWeight.w700)),
                  ),
                  _ModuloGrid(
                    modulos: grupo.modulos,
                    onAbrirModulo: onAbrirModulo,
                  ),
                  const SizedBox(height: 20),
                ],
              ],
            ),
    );
  }
}

class _ModuloGrid extends StatelessWidget {
  final List<ModuloAdmin> modulos;
  final void Function(ModuloAdmin modulo) onAbrirModulo;

  const _ModuloGrid({
    required this.modulos,
    required this.onAbrirModulo,
  });

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      // Sin esto, la cuadrícula suma arriba y abajo el alto de las barras
      // del sistema (el hueco grande entre cada sección)
      padding: EdgeInsets.zero,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: modulos.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 12,
        crossAxisSpacing: 10,
        // Alto fijo: el círculo y un nombre de dos líneas ("Fichas técnicas",
        // "Roles y permisos"). Con una proporción, en pantallas anchas
        // quedaba un hueco grande entre fila y fila.
        mainAxisExtent: 108,
      ),
      itemBuilder: (context, index) {
        final modulo = modulos[index];
        return _ModuloCard(
          modulo: modulo,
          onTap: () => onAbrirModulo(modulo),
        );
      },
    );
  }
}

class _ModuloCard extends StatelessWidget {
  final ModuloAdmin modulo;
  final VoidCallback onTap;

  const _ModuloCard({required this.modulo, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(34),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: AppColors.superficie(context),
                  shape: BoxShape.circle,
                ),
                child: Icon(modulo.icono, color: AppColors.mostaza, size: 22),
              ),
              const SizedBox(height: 8),
              Flexible(child: _Nombre(label: modulo.label)),
            ],
          ),
        ),
      ),
    );
  }
}

/// El nombre debajo del círculo.
///
/// Los de dos palabras ("Fichas técnicas", "Roles y permisos") se parten
/// por el espacio, que es donde se lee bien. Los de una sola palabra no se
/// parten nunca: "Devoluciones" quedaba como "Devolucione" y una "s" sola
/// debajo. Si no cabe, se ve un punto más pequeño.
class _Nombre extends StatelessWidget {
  final String label;
  const _Nombre({required this.label});

  @override
  Widget build(BuildContext context) {
    final estilo = AppTextStyles.body(
      size: 10.5,
      weight: FontWeight.w700,
      color: AppColors.texto(context),
    );

    if (label.contains(' ')) {
      return Text(
        label,
        textAlign: TextAlign.center,
        maxLines: 2,
        style: estilo,
      );
    }

    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(label, maxLines: 1, style: estilo),
    );
  }
}

class _Grupo {
  final String titulo;
  final List<ModuloAdmin> modulos;
  const _Grupo(this.titulo, this.modulos);
}
