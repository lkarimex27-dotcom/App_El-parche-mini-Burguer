import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// La marca de cada forma de pago, igual a la de la página web (los mismos
/// trazos): Bancolombia, Nequi o el billete del efectivo.
class LogoPago extends StatelessWidget {
  final String metodo;
  final double tamano;
  const LogoPago({super.key, required this.metodo, this.tamano = 44});

  static const _bancolombia =
      '<svg viewBox="0 0 32 32" xmlns="http://www.w3.org/2000/svg"><path fill="#292625" d="M7.1 6.6c5-1.6 11.4-3 16-3.5.7-.1 1.3.3 1.5 1l1.1 3.2c.3.8-.1 1.3-.8 1.4-5.7 1-11.2 2.3-16.4 4-.7.2-1.2 0-1.4-.7L6 8.5c-.2-.8.2-1.6 1.1-1.9ZM3 17.4c7.3-3.1 15.3-5.3 24.4-6.8.8-.1 1.5.2 1.7 1l1 3.4c.2.7-.1 1.2-.9 1.4-8.7 1.5-16.9 4-24.4 7.2-.7.3-1.3 0-1.5-.7L2.2 19c-.2-.7.1-1.3.8-1.6Zm8.8 7c5.1-1.9 10.5-3.4 15.8-4.6.8-.2 1.3.1 1.5.9l1 3.4c.2.7-.2 1.2-.8 1.4-5.7 1.2-10.4 2.6-15.5 4.7-.8.3-1.4 0-1.6-.8L11 26c-.2-.7.1-1.3.8-1.6Z"/></svg>';
  static const _nequi =
      '<svg viewBox="0 0 32 32" xmlns="http://www.w3.org/2000/svg"><rect x="2" y="5" width="5.5" height="5" rx="1" fill="#DA0081"/><path d="M11 5h5.4a1 1 0 0 1 .85.48l7.35 12.1V6a1 1 0 0 1 1-1h3a1 1 0 0 1 1 1v21a1 1 0 0 1-1 1h-5.2a1 1 0 0 1-.85-.48L15 15.2V27a1 1 0 0 1-1 1h-3a1 1 0 0 1-1-1V6a1 1 0 0 1 1-1Z" fill="#240820"/></svg>';
  static const _efectivo =
      '<svg viewBox="0 0 32 32" xmlns="http://www.w3.org/2000/svg" fill="none" stroke="#B48208" stroke-width="1.8" stroke-linecap="round"><circle cx="16" cy="16" r="13"/><path d="M20 11.5c-.6-1.4-2-2.3-4-2.3-2.3 0-4 1.3-4 3.1 0 4.4 8 2.4 8 6.8 0 1.8-1.7 3.1-4 3.1-2 0-3.5-.9-4.1-2.4M16 7.5v16.2"/></svg>';

  @override
  Widget build(BuildContext context) {
    final banco = metodo == 'Bancolombia' || metodo == 'Nequi';
    return Container(
      width: tamano,
      height: tamano,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: banco ? const Color(0xFFF5F5F5) : const Color(0xFFFAF1D7),
        borderRadius: BorderRadius.circular(tamano * 0.3),
      ),
      child: SvgPicture.string(
        switch (metodo) {
          'Bancolombia' => _bancolombia,
          'Nequi' => _nequi,
          _ => _efectivo,
        },
        width: tamano * 0.6,
        height: tamano * 0.6,
      ),
    );
  }
}
