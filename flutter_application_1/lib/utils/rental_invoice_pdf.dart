import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'peso.dart';
import 'rental_invoice.dart';

/// Text the PDF's built-in fonts can draw.
///
/// Those fonts have no peso sign, so it is spelled "PHP". Any other character
/// outside Latin-1 becomes "?" instead of stopping the invoice from saving.
String pdfSafe(String text) {
  final spelled = text.replaceAll('₱', 'PHP ');
  return String.fromCharCodes(
    spelled.runes.map((rune) => rune <= 0xFF ? rune : 0x3F),
  );
}

/// One A5 page with the same lines the on-screen invoice shows.
Future<Uint8List> buildInvoicePdf(RentalInvoiceData data) {
  const ink = PdfColor.fromInt(0xFF111827);
  const muted = PdfColor.fromInt(0xFF4B5C70);
  const rule = PdfColor.fromInt(0xFFD7E3EF);

  final date = DateFormat('MMMM d, y');
  final clock = DateFormat('h:mm a');
  String amount(double value) => roundPeso(value).toStringAsFixed(0);

  final start = data.rideStart;
  final end = data.rideEnd;
  final ride = start == null || end == null
      ? '-'
      : '${clock.format(start.toLocal())} to ${clock.format(end.toLocal())}';

  pw.Widget field(String label, String value) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(label, style: const pw.TextStyle(fontSize: 8, color: muted)),
        pw.SizedBox(height: 2),
        pw.Text(
          pdfSafe(value),
          style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
        ),
      ],
    );
  }

  pw.Widget cell(
    String text, {
    bool right = false,
    bool bold = false,
    double size = 10,
    PdfColor color = ink,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 7),
      child: pw.Text(
        pdfSafe(text),
        textAlign: right ? pw.TextAlign.right : pw.TextAlign.left,
        style: pw.TextStyle(
          fontSize: size,
          color: color,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        ),
      ),
    );
  }

  const hairline = pw.BoxDecoration(
    border: pw.Border(top: pw.BorderSide(color: rule, width: 0.5)),
  );

  final doc = pw.Document(
    title: 'QRide invoice ${data.number}',
    author: 'QRide',
  );
  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a5,
      margin: const pw.EdgeInsets.all(36),
      theme: pw.ThemeData.withFont(
        base: pw.Font.helvetica(),
        bold: pw.Font.helveticaBold(),
      ),
      build: (context) => pw.DefaultTextStyle(
        style: const pw.TextStyle(fontSize: 10, color: ink),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'QRide',
                  style: pw.TextStyle(
                    fontSize: 20,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(
                      'Invoice',
                      style: pw.TextStyle(
                        fontSize: 16,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      pdfSafe(data.number),
                      style: const pw.TextStyle(fontSize: 9, color: muted),
                    ),
                  ],
                ),
              ],
            ),
            pw.SizedBox(height: 22),
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(child: field('Billed to', data.riderName)),
                pw.Expanded(
                  child: field('Date', date.format(data.issuedAt.toLocal())),
                ),
              ],
            ),
            pw.SizedBox(height: 10),
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(child: field('Bike', data.bikeLabel)),
                pw.Expanded(child: field('Ride', ride)),
              ],
            ),
            pw.SizedBox(height: 18),
            pw.Table(
              columnWidths: const {
                0: pw.FlexColumnWidth(),
                1: pw.FixedColumnWidth(64),
                2: pw.FixedColumnWidth(84),
              },
              children: [
                pw.TableRow(
                  children: [
                    cell('Description', bold: true, size: 8, color: muted),
                    cell('Time', right: true, bold: true, size: 8, color: muted),
                    cell(
                      'Amount (PHP)',
                      right: true,
                      bold: true,
                      size: 8,
                      color: muted,
                    ),
                  ],
                ),
                for (final line in data.lines)
                  pw.TableRow(
                    decoration: hairline,
                    children: [
                      cell(line.description),
                      cell(line.time, right: true),
                      cell(amount(line.amount), right: true),
                    ],
                  ),
                pw.TableRow(
                  decoration: const pw.BoxDecoration(
                    border: pw.Border(
                      top: pw.BorderSide(color: ink, width: 1.2),
                    ),
                  ),
                  children: [
                    cell('Total to pay', bold: true, size: 12),
                    cell(data.totalTime, right: true, bold: true),
                    cell(
                      'PHP ${amount(data.total)}',
                      right: true,
                      bold: true,
                      size: 13,
                    ),
                  ],
                ),
              ],
            ),
            pw.SizedBox(height: 16),
            pw.Text(
              'The full booked time is charged even when the bike is returned '
              'early. Pay staff when you return the bike.',
              style: const pw.TextStyle(fontSize: 8, color: muted),
            ),
          ],
        ),
      ),
    ),
  );
  return doc.save();
}
