import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../admin/data/admin_repository.dart';
import '../admin/models/permisos.dart';
import '../models/business_info.dart';
import '../models/precio.dart';
import 'admin_acciones.dart';

/// El comprobante de pago de una venta en PDF, con los mismos datos que el
/// detalle (código, cliente, fecha, método de pago, productos y total).
Future<Uint8List> comprobanteVentaPdf(AdminRegistro venta, {DateTime? emitido}) {
  final d = detalleRegistro(ModuloAdmin.ventas, venta);
  final fecha = emitido ?? DateTime.now();
  String dos(int n) => n.toString().padLeft(2, '0');
  final gris = PdfColor.fromHex('#6B6B6B');
  final doc = pw.Document(title: 'Comprobante ${venta.titulo}', author: BusinessInfo.nombre);
  final total = d.totalLineas ?? venta.valor?.round();

  doc.addPage(pw.Page(
    pageFormat: PdfPageFormat.a5,
    margin: const pw.EdgeInsets.all(28),
    build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Text(BusinessInfo.nombre, style: const pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold)),
      pw.Text(BusinessInfo.direccion, style: pw.TextStyle(fontSize: 9, color: gris)),
      pw.SizedBox(height: 14),
      pw.Text('Comprobante de pago', style: const pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
      pw.Text('Emitido el ${dos(fecha.day)}/${dos(fecha.month)}/${fecha.year} ${dos(fecha.hour)}:${dos(fecha.minute)} · Estado: ${venta.estado}',
          style: pw.TextStyle(fontSize: 9, color: gris)),
      pw.SizedBox(height: 12),
      for (final c in d.campos)
        if (c.grupo != 'Novedades')
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 3),
            child: pw.Row(children: [
              pw.SizedBox(width: 110, child: pw.Text(c.etiqueta, style: pw.TextStyle(fontSize: 9.5, color: gris))),
              pw.Expanded(child: pw.Text(c.valor, style: const pw.TextStyle(fontSize: 9.5))),
            ]),
          ),
      if (d.lineas.isNotEmpty) ...[
        pw.SizedBox(height: 12),
        pw.TableHelper.fromTextArray(
          headers: ['Producto', 'Cant.', 'Valor'],
          data: [
            for (final l in d.lineas)
              [
                l.adicion ? '  + ${l.nombre}' : l.nombre,
                l.cantidad,
                l.valor == null ? '' : formatoPesos(l.valor!),
              ],
          ],
          headerStyle: const pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
          cellStyle: const pw.TextStyle(fontSize: 9),
          headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
          cellAlignments: {1: pw.Alignment.center, 2: pw.Alignment.centerRight},
          columnWidths: {0: const pw.FlexColumnWidth(4), 1: const pw.FlexColumnWidth(1), 2: const pw.FlexColumnWidth(2)},
        ),
      ],
      if (total != null) ...[
        pw.SizedBox(height: 10),
        pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Text('Total: ${formatoPesos(total)}', style: const pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
        ),
      ],
      pw.Spacer(),
      pw.Center(child: pw.Text('Gracias por tu compra', style: pw.TextStyle(fontSize: 9, color: gris))),
    ]),
  ));
  return doc.save();
}

/// Guarda el PDF en la carpeta temporal y abre el menú de compartir del teléfono.
Future<void> compartirComprobante(AdminRegistro venta) async {
  final bytes = await comprobanteVentaPdf(venta);
  final dir = await getTemporaryDirectory();
  final nombre = 'comprobante-${venta.titulo.split(' ').first}.pdf'.replaceAll(RegExp(r'[^\w.-]'), '_');
  final archivo = await File('${dir.path}/$nombre').writeAsBytes(bytes, flush: true);
  await SharePlus.instance.share(ShareParams(
    files: [XFile(archivo.path, mimeType: 'application/pdf')],
    subject: 'Comprobante de pago ${venta.titulo}',
  ));
}
