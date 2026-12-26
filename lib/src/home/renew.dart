import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// One year after the later of today and the current end.
DateTime renewedUntil(DateTime? current, DateTime today) {
  final from = current != null && current.isAfter(today) ? current : today;
  return DateTime(from.year + 1, from.month, from.day);
}

/// `wa.me` link to remind a shop owner of a payment. Null without a phone.
/// Local numbers (09… / 05…) get the country code of the shop.
Uri? whatsappReminder(
  String? phone,
  String country,
  String shop,
  String due, {
  String amount = '',
}) {
  var d = (phone ?? '').replaceAll(RegExp(r'[^0-9+]'), '');
  if (d.startsWith('+')) {
    d = d.substring(1);
  } else if (d.startsWith('00')) {
    d = d.substring(2);
  } else if (d.startsWith('0')) {
    d = '${country == 'SA' ? '966' : '963'}${d.substring(1)}';
  }
  d = d.replaceAll('+', '');
  if (d.length < 9) return null;
  final text = [
    'السلام عليكم،',
    'نذكّركم بدفعة اشتراك «$shop» المستحقة بتاريخ $due'
        '${amount.isEmpty ? '' : ' بمبلغ $amount'}.',
    'شكراً لكم.',
  ].join('\n');
  return Uri.https('wa.me', '/$d', {'text': text});
}

/// The receipt as a one-page PDF. It is drawn by Flutter (so Arabic is shaped
/// right) and placed in the page as a picture.
Future<List<int>> receiptPdf(List<(String, String)> lines) async {
  const w = 1000.0, h = 1414.0;
  final rec = ui.PictureRecorder();
  final canvas = Canvas(rec, const Rect.fromLTWH(0, 0, w, h));
  canvas.drawRect(
    const Rect.fromLTWH(0, 0, w, h),
    Paint()..color = Colors.white,
  );
  void text(String s, double y, double size, {bool bold = false, bool? end}) {
    final p = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(
          fontFamily: 'IBM Plex Sans Arabic',
          fontSize: size,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
          color: const Color(0xFF0D1B2A),
        ),
      ),
      textDirection: TextDirection.rtl,
    )..layout(maxWidth: w - 160);
    final x = end == null
        ? (w - p.width) / 2
        : end
        ? 80.0
        : w - 80 - p.width;
    p.paint(canvas, Offset(x, y));
  }

  text('وصل استلام', 110, 54, bold: true);
  var y = 280.0;
  for (final (label, value) in lines) {
    text(label, y, 30, end: false);
    text(value, y, 30, bold: true, end: true);
    canvas.drawLine(
      Offset(80, y + 66),
      Offset(w - 80, y + 66),
      Paint()..color = const Color(0xFFDDDDDD),
    );
    y += 96;
  }
  final img = await rec.endRecording().toImage(w.toInt(), h.toInt());
  final png = await img.toByteData(format: ui.ImageByteFormat.png);
  final doc = pw.Document();
  final picture = pw.MemoryImage(png!.buffer.asUint8List());
  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: pw.EdgeInsets.zero,
      build: (_) => pw.Image(picture, fit: pw.BoxFit.contain),
    ),
  );
  return doc.save();
}
