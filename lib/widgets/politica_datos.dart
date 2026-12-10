import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';

/// Ley 1581 de 2012: sin marcar esta casilla no se crea la cuenta (el backend
/// también lo exige). El texto es el mismo de la página web
/// «tratamiento-de-datos.html».
class CasillaPoliticaDatos extends StatelessWidget {
  const CasillaPoliticaDatos({
    super.key,
    required this.aceptada,
    required this.onChanged,
    this.mostrarError = false,
  });

  final bool aceptada;
  final ValueChanged<bool> onChanged;
  final bool mostrarError;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Checkbox(
              value: aceptada,
              activeColor: AppColors.mostaza,
              side: BorderSide(color: mostrarError ? AppColors.tomate : AppColors.muted),
              onChanged: (v) => onChanged(v ?? false),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Wrap(
                  children: [
                    GestureDetector(
                      onTap: () => onChanged(!aceptada),
                      child: Text('Acepto la ', style: AppTextStyles.body(size: 12, color: AppColors.carbon)),
                    ),
                    GestureDetector(
                      onTap: () => mostrarPoliticaDatos(context),
                      child: Text(
                        'política de tratamiento de datos',
                        style: AppTextStyles.body(size: 12, color: AppColors.mostaza)
                            .copyWith(decoration: TextDecoration.underline, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        if (mostrarError)
          Padding(
            padding: const EdgeInsets.only(left: 12),
            child: Text(
              'Debes aceptar la política para crear la cuenta',
              style: AppTextStyles.body(size: 11, color: AppColors.tomate),
            ),
          ),
      ],
    );
  }
}

const _secciones = <(String, List<String>)>[
  ('1. Responsable del tratamiento', [
    'El Parche Mini Burguer · Cra. 58A #42C-28, Bello, Antioquia.',
    'Teléfono: 604 206 0587 · WhatsApp: 320 633 2670 · Correo: Elparchedelasminiburguers@gmail.com',
  ]),
  ('2. Datos que recolectamos', [
    'Identificación y contacto: nombre, tipo y número de documento, celular y correo electrónico.',
    'Entrega: direcciones, barrio y nombre y teléfono de quien recibe el pedido.',
    'Pedidos y pagos: productos pedidos, historial de pedidos y comprobantes de transferencia que subes.',
    'Cuenta: tu contraseña, que guardamos cifrada y nadie puede leer.',
    'No recolectamos datos sensibles ni datos de menores de edad.',
  ]),
  ('3. Para qué usamos tus datos', [
    'Crear y administrar tu cuenta, e iniciar sesión.',
    'Recibir, preparar, entregar y cobrar tus pedidos, y calcular el costo del domicilio.',
    'Verificar tus pagos por transferencia.',
    'Avisarte por correo o WhatsApp el estado de tus pedidos, y atender devoluciones, cambios, consultas y reclamos.',
    'Recuperar tu contraseña y proteger tu cuenta.',
    'Cumplir obligaciones legales, contables y tributarias.',
    'No vendemos ni alquilamos tus datos.',
  ]),
  ('4. Con quién se comparten', [
    'Con la persona que entrega tu domicilio: solo el nombre, el teléfono y la dirección de entrega.',
    'Con los proveedores tecnológicos que alojan la página, la base de datos y el envío de correos, que solo los usan para prestarnos ese servicio.',
    'Con las autoridades, cuando la ley lo exija.',
  ]),
  ('5. Tus derechos', [
    'Conocer, actualizar y rectificar tus datos.',
    'Pedir prueba de la autorización que nos diste.',
    'Saber cómo hemos usado tus datos.',
    'Revocar la autorización o pedir que borremos tus datos, cuando no exista un deber legal o contractual de conservarlos.',
    'Presentar quejas ante la Superintendencia de Industria y Comercio (SIC).',
    'Consultar tus datos gratis. Puedes actualizar tu nombre, documento, teléfono y direcciones en Mi perfil.',
  ]),
  ('6. Consultas y reclamos', [
    'Escríbenos a Elparchedelasminiburguers@gmail.com con tu nombre, documento, lo que pides y un medio de contacto.',
    'Consultas: respondemos en máximo 10 días hábiles (5 más si te avisamos el motivo).',
    'Reclamos (corregir, actualizar, borrar o revocar): respondemos en máximo 15 días hábiles (8 más si te avisamos el motivo).',
  ]),
  ('7. Seguridad y conservación', [
    'Protegemos tus datos con conexión cifrada (HTTPS), contraseñas cifradas y acceso solo para el personal autorizado, según su función. Los conservamos mientras tengas tu cuenta y durante el tiempo que exijan las normas contables y tributarias.',
  ]),
  ('8. Autorización y cambios', [
    'Al marcar la casilla de autorización cuando creas tu cuenta, aceptas esta política; guardamos la fecha en que lo hiciste. Si cambiamos esta política, publicaremos la nueva versión con su fecha.',
  ]),
];

Future<void> mostrarPoliticaDatos(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.crema,
    builder: (context) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      builder: (context, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
        children: [
          Text('Política de tratamiento de datos personales', style: AppTextStyles.heading(size: 18)),
          const SizedBox(height: 4),
          Text('Ley 1581 de 2012 y Decreto 1377 de 2013', style: AppTextStyles.body(size: 11.5, color: AppColors.muted)),
          for (final (titulo, parrafos) in _secciones) ...[
            const SizedBox(height: 16),
            Text(titulo, style: AppTextStyles.heading(size: 14)),
            for (final p in parrafos)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(p, style: AppTextStyles.body(size: 12.5, color: AppColors.carbon)),
              ),
          ],
          const SizedBox(height: 20),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.mostaza),
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Entendido'),
          ),
        ],
      ),
    ),
  );
}
