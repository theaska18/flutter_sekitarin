import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../l10n/ui_text.dart';
import '../ui/common.dart' show formatMoney;

/// Builds a printable A5-ish text receipt PDF for web/desktop fallback and
/// opens the platform share/save sheet.
Future<void> shareOrderReceiptPdf(
  BuildContext context, {
  required Map<String, dynamic> order,
  required Map<String, dynamic> provider,
  required List items,
  required String currency,
}) async {
  final doc = pw.Document();
  final code = '${order['code'] ?? ''}';
  final created = DateTime.tryParse('${order['created_at'] ?? ''}')?.toLocal();
  final createdText = created == null
      ? ''
      : '${created.day.toString().padLeft(2, '0')}/${created.month.toString().padLeft(2, '0')}/${created.year} '
          '${created.hour.toString().padLeft(2, '0')}:${created.minute.toString().padLeft(2, '0')}';
  final rows = <pw.Widget>[];
  for (final raw in items) {
    if (raw is! Map) continue;
    final name = '${raw['name'] ?? ''}';
    final qty = raw['quantity'] ?? 1;
    final subtotal = raw['subtotal'] as num? ?? 0;
    rows.add(pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Expanded(
            child: pw.Text(
              '${qty}x $name',
              style: const pw.TextStyle(fontSize: 9),
            ),
          ),
          pw.Text(
            formatMoney(currency, subtotal),
            style: const pw.TextStyle(fontSize: 9),
          ),
        ],
      ),
    ));
  }
  final subtotal = order['subtotal'] as num? ?? 0;
  final discount = (order['discount_total'] as num? ?? 0) +
      (order['loyalty_discount'] as num? ?? 0);
  final fee = order['delivery_fee'] as num? ?? 0;
  final total = order['total'] as num? ?? 0;
  pw.TextStyle mono(double size, {bool bold = false}) => pw.TextStyle(
        fontSize: size,
        fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
      );
  doc.addPage(
    pw.Page(
      pageFormat: const PdfPageFormat(
        80 * PdfPageFormat.mm,
        240 * PdfPageFormat.mm,
        marginLeft: 6 * PdfPageFormat.mm,
        marginRight: 6 * PdfPageFormat.mm,
        marginTop: 6 * PdfPageFormat.mm,
        marginBottom: 6 * PdfPageFormat.mm,
      ),
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Center(
            child: pw.Text(
              '${provider['display_name'] ?? ''}',
              textAlign: pw.TextAlign.center,
              style: mono(14, bold: true),
            ),
          ),
          pw.SizedBox(height: 3),
          pw.Center(child: pw.Text(code, style: mono(10))),
          if (createdText.isNotEmpty)
            pw.Center(child: pw.Text(createdText, style: mono(8))),
          pw.Divider(height: 10, thickness: 0.6, color: PdfColors.grey700),
          ...rows,
          pw.Divider(height: 10, thickness: 0.6, color: PdfColors.grey700),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(UiText.global('Subtotal'), style: mono(9)),
              pw.Text(formatMoney(currency, subtotal), style: mono(9)),
            ],
          ),
          if (discount > 0)
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(UiText.global('Diskon'), style: mono(9)),
                pw.Text('-${formatMoney(currency, discount)}', style: mono(9)),
              ],
            ),
          if (fee > 0)
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(UiText.global('Ongkir'), style: mono(9)),
                pw.Text(formatMoney(currency, fee), style: mono(9)),
              ],
            ),
          pw.SizedBox(height: 3),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(UiText.global('Total'), style: mono(11, bold: true)),
              pw.Text(formatMoney(currency, total), style: mono(11, bold: true)),
            ],
          ),
          pw.SizedBox(height: 6),
          pw.Center(
            child: pw.Text(
              '${UiText.global('Pembayaran')}: '
              '${'${order['payment_method'] ?? 'cash'}' == 'cash' ? UiText.global('Tunai') : UiText.global('Transfer')} · '
              '${order['payment_status'] == 'paid' ? UiText.global('Lunas') : UiText.global('Belum dibayar')}',
              style: mono(8.5),
            ),
          ),
          pw.SizedBox(height: 12),
          pw.Center(child: pw.Text('ByDerr', style: mono(9, bold: true))),
        ],
      ),
    ),
  );
  final bytes = await doc.save();
  try {
    await Share.shareXFiles(
      [
        XFile.fromData(
          Uint8List.fromList(bytes),
          mimeType: 'application/pdf',
          name: 'struk-$code.pdf',
        ),
      ],
      subject: '${UiText.global('Struk')} $code',
    );
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(UiText.t(context, 'Struk PDF siap disimpan/dicetak.'))),
      );
    }
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(UiText.t(context, 'Cetak struk gagal.'))),
      );
    }
  }
}

/// Generates and shares a simple payroll slip PDF.
Future<void> sharePayrollSlipPdf(
  BuildContext context, {
  required String businessName,
  required Map<String, dynamic> payroll,
  required String currency,
}) async {
  final doc = pw.Document();
  final money = (num v) => formatMoney(currency, v);
  pw.Widget row(String label, String value, {bool bold = false}) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 2),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(label, style: pw.TextStyle(fontSize: 10)),
            pw.Text(value,
                style: pw.TextStyle(
                    fontSize: bold ? 12 : 10,
                    fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal)),
          ],
        ),
      );
  doc.addPage(pw.Page(
    pageFormat: PdfPageFormat.a5,
    build: (ctx) => pw.Padding(
      padding: const pw.EdgeInsets.all(18),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Center(child: pw.Text('ByDerr', style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold))),
          pw.SizedBox(height: 4),
          pw.Center(child: pw.Text(businessName, style: const pw.TextStyle(fontSize: 12))),
          pw.SizedBox(height: 8),
          pw.Divider(),
          pw.Text('SLIP GAJI / PAYROLL', style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 6),
          row('Nama', '${payroll['display_name'] ?? ''}'),
          row('Periode', '${payroll['period_start'] ?? ''} s/d ${payroll['period_end'] ?? ''}'),
          row('Jam kerja', '${payroll['hours'] ?? 0} jam'),
          row('Upah per jam', money((payroll['hourly_rate'] as num?) ?? 0)),
          row('Komisi order', money((payroll['commission_total'] as num?) ?? 0)),
          row('Bonus', money((payroll['bonus'] as num?) ?? 0)),
          row('Potongan', '- ${money((payroll['deduction'] as num?) ?? 0)}'),
          pw.Divider(),
          row('TOTAL', money((payroll['total'] as num?) ?? 0), bold: true),
          pw.SizedBox(height: 6),
          pw.Text('Status: ${payroll['status'] ?? 'draft'}', style: const pw.TextStyle(fontSize: 9)),
          if ('${payroll['note'] ?? ''}'.isNotEmpty)
            pw.Text('Catatan: ${payroll['note']}', style: const pw.TextStyle(fontSize: 9)),
          pw.SizedBox(height: 14),
          pw.Center(child: pw.Text('ByDerr', style: const pw.TextStyle(fontSize: 9))),
        ],
      ),
    ),
  ));
  final bytes = await doc.save();
  try {
    await Share.shareXFiles(
      [
        XFile.fromData(
          Uint8List.fromList(bytes),
          mimeType: 'application/pdf',
          name: 'payroll-${payroll['payroll_id']}.pdf',
        ),
      ],
      subject: 'Payroll ${payroll['display_name'] ?? ''}',
    );
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(UiText.t(context, 'Gagal membuat PDF.'))),
      );
    }
  }
}
