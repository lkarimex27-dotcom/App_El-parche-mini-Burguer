/// Tipos de documento que acepta la app.
class TipoDocumento {
  final String codigo;
  final String nombre;

  const TipoDocumento(this.codigo, this.nombre);

  @override
  String toString() => codigo;
}

const List<TipoDocumento> kTiposDocumento = [
  TipoDocumento('C.C.', 'Cédula de ciudadanía'),
  TipoDocumento('T.I.', 'Tarjeta de identidad'),
  TipoDocumento('C.E.', 'Cédula de extranjería'),
  TipoDocumento('PPT', 'Permiso por Protección Temporal'),
  TipoDocumento('PEP', 'Permiso Especial de Permanencia'),
  TipoDocumento('Pasaporte', 'Pasaporte'),
  TipoDocumento('NIT', 'NIT'),
];

TipoDocumento? tipoDocumentoPorCodigo(String? codigo) {
  if (codigo == null) return null;
  for (final t in kTiposDocumento) {
    if (t.codigo == codigo) return t;
  }
  return null;
}

/// Cómo guarda el backend cada tipo (los mismos textos de la página web).
const Map<String, String> _nombreEnBackend = {
  'C.C.': 'Cédula de Ciudadanía',
  'T.I.': 'Tarjeta de Identidad',
  'C.E.': 'Cédula Extranjería',
  'PPT': 'PPT (Permiso Prot. Temporal)',
  'PEP': 'PEP',
  'Pasaporte': 'Pasaporte',
  'NIT': 'NIT',
};

String? tipoDocumentoParaBackend(String? codigo) =>
    codigo == null ? null : _nombreEnBackend[codigo] ?? codigo;

/// Del texto del backend al código de la app («Cédula de Ciudadanía» → C.C.).
String? codigoDeTipoBackend(String? nombre) {
  if (nombre == null || nombre.isEmpty) return null;
  final buscado = nombre.toLowerCase();
  for (final e in _nombreEnBackend.entries) {
    if (e.value.toLowerCase() == buscado || e.key.toLowerCase() == buscado) return e.key;
  }
  return null;
}
