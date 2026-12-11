import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../../domain/financial_engine.dart';

class PdfService {
  static pw.Font? _latinFont;
  static pw.Font? _teluguFont;

  static Future<void> _ensureFonts() async {
    _latinFont ??= pw.Font.ttf(
      await rootBundle.load('assets/fonts/Outfit-Regular.ttf'),
    );
    _teluguFont ??= pw.Font.ttf(
      await rootBundle.load('assets/fonts/NotoSansTelugu-Regular.ttf'),
    );
  }

  static pw.TextStyle _style({
    double fontSize = 11,
    bool bold = false,
    PdfColor? color,
  }) {
    return pw.TextStyle(
      font: _latinFont,
      fontFallback: [?_teluguFont],
      fontSize: fontSize,
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
      color: color ?? PdfColors.black,
    );
  }

  /// Generates and opens share/print preview for a payment receipt PDF.
  static Future<void> sharePaymentReceipt({
    required String businessName,
    required String hostMobile,
    required Map<String, dynamic> receipt,
    required bool isTelugu,
  }) async {
    await _ensureFonts();
    final doc = pw.Document();

    final amountStr = FinancialEngine.formatPaise(
      (receipt['amount_paise'] as num).toInt(),
    );
    final prevDueStr = FinancialEngine.formatPaise(
      (receipt['previous_due_paise'] as num?)?.toInt() ?? 0,
    );
    final remDueStr = FinancialEngine.formatPaise(
      (receipt['remaining_due_paise'] as num?)?.toInt() ?? 0,
    );

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a5,
        build: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              businessName.isEmpty ? 'Chit Manager' : businessName,
              style: _style(fontSize: 18, bold: true),
            ),
            if (hostMobile.isNotEmpty)
              pw.Text('Host Contact: $hostMobile', style: _style(fontSize: 10)),
            pw.Divider(),
            pw.SizedBox(height: 8),
            pw.Text(
              isTelugu ? 'చెల్లింపు రసీదు' : 'PAYMENT RECEIPT',
              style: _style(fontSize: 14, bold: true),
            ),
            pw.SizedBox(height: 10),
            _row(isTelugu ? 'రసీదు నంబర్' : 'Receipt No',
                '${receipt['receipt_number'] ?? ''}'),
            _row(isTelugu ? 'తేదీ' : 'Date',
                '${receipt['issued_at'] ?? ''}'.substring(0, 10)),
            _row(isTelugu ? 'సభ్యుడు' : 'Member',
                '${receipt['member_name'] ?? ''} (${receipt['member_code'] ?? ''})'),
            _row(isTelugu ? 'చిట్టీ గ్రూప్' : 'Chit Group',
                '${receipt['group_name'] ?? ''}'),
            _row(isTelugu ? 'విధానం' : 'Payment Mode',
                '${receipt['payment_mode'] ?? 'Cash'}'),
            if ((receipt['reference_number'] ?? '').toString().isNotEmpty)
              _row(isTelugu ? 'రిఫరెన్స్ నంబర్' : 'Reference',
                  '${receipt['reference_number']}'),
            pw.Divider(),
            _row(isTelugu ? 'ముందు బకాయి' : 'Previous Due', prevDueStr),
            _row(isTelugu ? 'చెల్లించిన మొత్తం' : 'Amount Paid', amountStr,
                bold: true),
            _row(isTelugu ? 'మిగిలిన బకాయి' : 'Remaining Due', remDueStr),
            pw.Spacer(),
            pw.Text(
              isTelugu
                  ? 'గమనిక: ఇది నిర్వాహకుడు నమోదు చేసిన రికార్డు రసీదు.'
                  : 'Note: Record-keeping receipt issued by independent chit host.',
              style: _style(fontSize: 8, color: PdfColors.grey700),
            ),
          ],
        ),
      ),
    );

    await Printing.sharePdf(
      bytes: await doc.save(),
      filename: '${receipt['receipt_number'] ?? 'receipt'}.pdf',
    );
  }

  /// Generates and shares a complete Member Passbook PDF.
  static Future<void> shareMemberPassbook({
    required String businessName,
    required Map<String, dynamic> member,
    required Map<String, dynamic> intelligence,
    required bool isTelugu,
  }) async {
    await _ensureFonts();
    final doc = pw.Document();
    final timeline =
        (intelligence['timeline'] as List).cast<Map<String, dynamic>>();

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (context) => [
          pw.Text(
            '${businessName.isEmpty ? 'Chit Manager' : businessName} — ${isTelugu ? 'సభ్యుని పాస్‌బుక్' : 'Member Passbook'}',
            style: _style(fontSize: 16, bold: true),
          ),
          pw.SizedBox(height: 6),
          pw.Text(
            '${member['name']} (${member['member_code'] ?? ''}) • ${member['mobile']}',
            style: _style(fontSize: 11),
          ),
          pw.Divider(),
          _row(
            isTelugu ? 'మొత్తం ఆశించినది' : 'Total Expected',
            FinancialEngine.formatPaise(
                intelligence['totalExpectedPaise'] as int),
          ),
          _row(
            isTelugu ? 'మొత్తం చెల్లించినది' : 'Total Paid',
            FinancialEngine.formatPaise(intelligence['totalPaidPaise'] as int),
            bold: true,
          ),
          _row(
            isTelugu ? 'మిగిలిన బకాయి' : 'Remaining Due',
            FinancialEngine.formatPaise(
                intelligence['remainingPaise'] as int),
          ),
          pw.SizedBox(height: 14),
          pw.Text(
            isTelugu ? 'లావాదేవీల చరిత్ర' : 'Chronological Ledger',
            style: _style(fontSize: 13, bold: true),
          ),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headers: [
              isTelugu ? 'తేదీ' : 'Date',
              isTelugu ? 'వివరం' : 'Description',
              isTelugu ? 'రకం' : 'Type',
              isTelugu ? 'మొత్తం' : 'Amount',
            ],
            headerStyle: _style(fontSize: 10, bold: true),
            cellStyle: _style(fontSize: 9),
            data: timeline
                .map((e) => [
                      (e['occurred_at'] as String).substring(0, 10),
                      e['description'] ?? '',
                      '${e['entry_type']} (${e['direction']})',
                      FinancialEngine.formatPaise(
                          (e['amount_paise'] as num).toInt()),
                    ])
                .toList(),
          ),
        ],
      ),
    );

    await Printing.sharePdf(
      bytes: await doc.save(),
      filename: 'passbook_${member['member_code'] ?? member['id']}.pdf',
    );
  }

  static pw.Widget _row(String label, String value, {bool bold = false}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label, style: _style(fontSize: 11, bold: bold)),
          pw.Text(value, style: _style(fontSize: 11, bold: bold)),
        ],
      ),
    );
  }
}
