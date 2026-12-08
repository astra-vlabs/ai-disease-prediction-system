import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../models/models.dart';

/// Renders a shareable/printable PDF risk report from a prediction.
class PdfReport {
  static Future<void> shareReport(
      PredictionResult result, String? patientName, String? patientRef) async {
    final doc = pw.Document();
    final rausch = PdfColor.fromInt(0xFFFF385C);
    final ink = PdfColor.fromInt(0xFF222222);
    final riskColor = switch (result.riskLevel) {
      'high' => PdfColor.fromInt(0xFFE0122E),
      'moderate' => PdfColor.fromInt(0xFFE8963A),
      _ => PdfColor.fromInt(0xFF1F9E6E),
    };
    final now = DateFormat('d MMM yyyy, HH:mm').format(DateTime.now());

    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(36),
      build: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.Text('AI-DP Risk Report',
                    style: pw.TextStyle(
                        fontSize: 22, fontWeight: pw.FontWeight.bold, color: ink)),
                pw.Text('Chronic illness screening — decision support',
                    style: pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
              ]),
              pw.Container(width: 10, height: 10),
              pw.Text('AI-DP',
                  style: pw.TextStyle(
                      fontSize: 20, fontWeight: pw.FontWeight.bold, color: rausch)),
            ],
          ),
          pw.Divider(color: PdfColors.grey400),
          pw.SizedBox(height: 8),
          _row('Patient', patientName ?? '—'),
          _row('Reference', patientRef ?? '—'),
          _row('Condition', result.title),
          _row('Assessed', now),
          _row('Model', '${result.modelName} v${result.modelVersion}'),
          pw.SizedBox(height: 16),
          pw.Container(
            padding: const pw.EdgeInsets.all(16),
            decoration: pw.BoxDecoration(
              color: PdfColor(riskColor.red, riskColor.green, riskColor.blue, 0.12),
              borderRadius: pw.BorderRadius.circular(10),
              border: pw.Border.all(color: riskColor),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  pw.Text('${result.riskLevel.toUpperCase()} RISK',
                      style: pw.TextStyle(
                          fontSize: 20,
                          fontWeight: pw.FontWeight.bold,
                          color: riskColor)),
                  pw.Text('Risk score: ${result.riskPercent}%',
                      style: const pw.TextStyle(fontSize: 12)),
                ]),
                pw.Text(result.atRisk ? 'At risk' : 'Not flagged',
                    style: pw.TextStyle(
                        fontSize: 12, fontWeight: pw.FontWeight.bold, color: riskColor)),
              ],
            ),
          ),
          pw.SizedBox(height: 16),
          pw.Text('Contributing factors',
              style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 6),
          if (result.factors.isEmpty)
            pw.Text('No single factor strongly raised the risk.')
          else
            pw.Table(
              border: pw.TableBorder.all(color: PdfColors.grey300),
              children: [
                pw.TableRow(
                  decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                  children: [
                    _cell('Factor', bold: true),
                    _cell('Value', bold: true),
                    _cell('Impact', bold: true),
                  ],
                ),
                for (final f in result.factors)
                  pw.TableRow(children: [
                    _cell(f.label),
                    _cell(f.value),
                    _cell('+${(f.impact * 100).toStringAsFixed(0)}%'),
                  ]),
              ],
            ),
          pw.SizedBox(height: 16),
          pw.Text('Recommendation',
              style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 6),
          pw.Text(result.recommendation, style: const pw.TextStyle(fontSize: 12)),
          pw.Spacer(),
          pw.Divider(color: PdfColors.grey400),
          pw.Text(
              'Decision-support tool only. It flags risk earlier than routine '
              'check-ups; it is not a diagnosis. A clinician makes the final decision.',
              style: pw.TextStyle(
                  fontSize: 9,
                  fontStyle: pw.FontStyle.italic,
                  color: PdfColors.grey700)),
        ],
      ),
    ));

    await Printing.sharePdf(
        bytes: await doc.save(),
        filename: 'aidp_${result.condition}_report.pdf');
  }

  static pw.Widget _row(String k, String v) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 2),
        child: pw.Row(children: [
          pw.SizedBox(
              width: 90,
              child: pw.Text(k,
                  style: pw.TextStyle(
                      fontSize: 11, color: PdfColors.grey700))),
          pw.Text(v, style: const pw.TextStyle(fontSize: 11)),
        ]),
      );

  static pw.Widget _cell(String t, {bool bold = false}) => pw.Padding(
        padding: const pw.EdgeInsets.all(6),
        child: pw.Text(t,
            style: pw.TextStyle(
                fontSize: 11,
                fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal)),
      );
}
