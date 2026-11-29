import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../services/admin_api.dart';
import '../../services/api.dart';
import '../../state/app_scope.dart';

/// Trae del backend los pedidos y los módulos del panel (solo con sesión real;
/// sin ella, en pruebas o demostración, se quedan los datos de ejemplo).
Future<void> sincronizarPanel(BuildContext context) async {
  if (!Api.tieneSesion) return;
  final admin = AppScope.adminSinEscuchar(context);
  final pedidos = AppScope.pedidosSinEscuchar(context);
  try {
    await pedidos.cargarTodos();
  } on ApiError {
    // Sin conexión: se ven los últimos guardados
  }
  admin.reemplazarConServidor(await cargarModulosDelBackend());
}

/// Para el State de una pantalla del panel: sincroniza al abrir y cada 45 s.
mixin PanelSincronizado<T extends StatefulWidget> on State<T> {
  Timer? _relojPanel;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !Api.tieneSesion) return;
      unawaited(sincronizarPanel(context));
      _relojPanel = Timer.periodic(const Duration(seconds: 45), (_) {
        if (mounted) unawaited(sincronizarPanel(context));
      });
    });
  }

  @override
  void dispose() {
    _relojPanel?.cancel();
    super.dispose();
  }
}
