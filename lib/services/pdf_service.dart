import 'package:flutter/foundation.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

/// Builds a simple report PDF and opens the system share / save sheet.
/// Uses plain ASCII text only (the built-in PDF font has no emoji).
class PdfService {
  static Future<void> shareReport({
    required String title,
    required String subtitle,
    required List<(String, String)> rows,
    required List<String> highlights,
    required String filename,
  }) async {
    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        build: (ctx) => [
          pw.Text('Life Manager', style: const pw.TextStyle(fontSize: 11, color: PdfColors.grey700)),
          pw.SizedBox(height: 4),
          pw.Text(title, style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold)),
          pw.Text(subtitle, style: const pw.TextStyle(fontSize: 12, color: PdfColors.grey700)),
          pw.SizedBox(height: 18),
          pw.Table(
            border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
            columnWidths: const {0: pw.FlexColumnWidth(2), 1: pw.FlexColumnWidth(3)},
            children: [
              for (final r in rows)
                pw.TableRow(children: [
                  pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text(r.$1, style: pw.TextStyle(fontWeight: pw.FontWeight.bold))),
                  pw.Padding(padding: const pw.EdgeInsets.all(6), child: pw.Text(r.$2)),
                ]),
            ],
          ),
          if (highlights.isNotEmpty) ...[
            pw.SizedBox(height: 18),
            pw.Text('Highlights', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 6),
            for (final h in highlights) pw.Bullet(text: h),
          ],
          pw.SizedBox(height: 24),
          pw.Text('Generated on this device. Your data never leaves it unless you share this file.',
              style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600)),
        ],
      ),
    );
    final bytes = await doc.save();
    if (defaultTargetPlatform == TargetPlatform.windows) {
      await Printing.layoutPdf(name: filename, onLayout: (_) async => bytes);
    } else {
      await Printing.sharePdf(bytes: bytes, filename: filename);
    }
  }
}
