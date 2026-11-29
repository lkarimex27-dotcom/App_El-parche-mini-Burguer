import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';

/// Aviso cuando se pide más de lo que hay de una adición o bebida.
Future<void> avisarSinStock(BuildContext context, String nombre, int hay) {
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      icon: const Icon(Icons.inventory_2_outlined, color: AppColors.tomate, size: 30),
      title: Text('No hay tanto de este insumo',
          textAlign: TextAlign.center, style: AppTextStyles.heading(size: 17)),
      content: Text(
        hay <= 0 ? '«$nombre» se agotó por ahora.' : 'Solo hay $hay de «$nombre».',
        textAlign: TextAlign.center,
        style: AppTextStyles.body(size: 14),
      ),
      actions: [
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.mostaza),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Entendido'),
        ),
      ],
    ),
  );
}

/// Pide la cantidad escribiéndola (al tocar el número). null = canceló.
Future<int?> pedirCantidad(BuildContext context,
    {required String titulo, required int actual, int minimo = 0}) {
  final control = TextEditingController(text: '$actual')
    ..selection = TextSelection(baseOffset: 0, extentOffset: '$actual'.length);
  return showDialog<int>(
    context: context,
    builder: (context) {
      void listo() {
        final n = int.tryParse(control.text.trim());
        Navigator.of(context).pop(n == null ? null : (n < minimo ? minimo : n));
      }

      return AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(titulo, style: AppTextStyles.heading(size: 16)),
        content: TextField(
          controller: control,
          autofocus: true,
          keyboardType: TextInputType.number,
          textAlign: TextAlign.center,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(3),
          ],
          style: AppTextStyles.heading(size: 26),
          decoration: InputDecoration(
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          ),
          onSubmitted: (_) => listo(),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancelar')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.mostaza),
            onPressed: listo,
            child: const Text('Listo'),
          ),
        ],
      );
    },
  );
}

/// − cantidad +. El número se toca para escribirla. Si se pide más de
/// [maximo] (lo que hay en stock), avisa y deja el máximo.
class CantidadStepper extends StatelessWidget {
  final int valor;
  final int minimo;
  final int? maximo;
  final String nombre;
  final ValueChanged<int> onCambiar;
  final bool compacto;

  const CantidadStepper({
    super.key,
    required this.valor,
    required this.onCambiar,
    required this.nombre,
    this.minimo = 0,
    this.maximo,
    this.compacto = false,
  });

  Future<void> _fijar(BuildContext context, int nuevo) async {
    if (nuevo < minimo) nuevo = minimo;
    final tope = maximo;
    if (tope != null && nuevo > tope) {
      await avisarSinStock(context, nombre, tope);
      nuevo = tope < minimo ? minimo : tope;
    }
    if (nuevo != valor) onCambiar(nuevo);
  }

  @override
  Widget build(BuildContext context) {
    final lado = compacto ? 30.0 : 36.0;
    Widget boton(IconData icono, VoidCallback? onTap, {bool lleno = false}) => Material(
          color: lleno ? AppColors.mostaza : AppColors.crema2,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(
              width: lado,
              height: lado,
              child: Icon(icono,
                  size: compacto ? 16 : 18,
                  color: onTap == null
                      ? AppColors.borde
                      : lleno
                          ? Colors.white
                          : AppColors.carbon),
            ),
          ),
        );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        boton(Icons.remove_rounded, valor > minimo ? () => _fijar(context, valor - 1) : null),
        InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () async {
            final n = await pedirCantidad(context, titulo: 'Cantidad de $nombre', actual: valor, minimo: minimo);
            if (n != null && context.mounted) await _fijar(context, n);
          },
          child: Tooltip(
            message: 'Toca para escribir la cantidad',
            // Centrado sin estirarse: con alignment el número tomaba todo el alto libre
            child: Container(
              constraints: BoxConstraints(minWidth: compacto ? 34 : 42),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Text('$valor',
                  textAlign: TextAlign.center,
                  style: AppTextStyles.heading(size: compacto ? 14 : 16).copyWith(
                      decoration: TextDecoration.underline,
                      decorationStyle: TextDecorationStyle.dotted,
                      decorationColor: AppColors.muted)),
            ),
          ),
        ),
        boton(Icons.add_rounded, () => _fijar(context, valor + 1), lleno: true),
      ],
    );
  }
}
