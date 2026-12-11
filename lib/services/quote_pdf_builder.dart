import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../models/quote_document.dart';
import 'order_pricing.dart';

/// Pure Dart generator: embedded local fonts, no network, no browser printing.
class QuotePdfBuilder {
  const QuotePdfBuilder({required this.regularFont, required this.boldFont});
  final Uint8List regularFont, boldFont;
  Future<Uint8List> build(QuoteDocument quote) async {
    final regular = pw.Font.ttf(ByteData.sublistView(regularFont));
    final bold = pw.Font.ttf(ByteData.sublistView(boldFont));
    final accent = PdfColor.fromInt(0xff496b91);
    final pale = PdfColor.fromInt(0xffedf2f6);
    final ink = PdfColor.fromInt(0xff263445);
    final muted = PdfColor.fromInt(0xff637184);
    final document = pw.Document(
      title: 'AutoCatalog - предварительный расчёт',
      author: 'AutoCatalog',
      creator: 'AutoCatalog',
    );
    final date = quote.createdAt;
    String two(int v) => v.toString().padLeft(2, '0');
    final dateText =
        '${two(date.day)}.${two(date.month)}.${date.year} '
        '${two(date.hour)}:${two(date.minute)}';
    pw.Widget cell(String text, {bool header = false}) => pw.Padding(
      padding: const pw.EdgeInsets.all(9),
      child: pw.Text(
        text,
        style: pw.TextStyle(
          fontSize: 9,
          fontWeight: header ? pw.FontWeight.bold : pw.FontWeight.normal,
          color: header ? PdfColors.white : ink,
        ),
      ),
    );
    pw.Widget summaryRow(
      String label,
      int amount, {
      bool strong = false,
    }) => pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 5),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Expanded(
            child: pw.Text(
              label,
              style: pw.TextStyle(
                fontSize: 11,
                fontWeight: strong ? pw.FontWeight.bold : pw.FontWeight.normal,
              ),
            ),
          ),
          pw.SizedBox(width: 16),
          pw.Text(
            MoneyInput.format(amount),
            style: pw.TextStyle(
              fontSize: 11,
              fontWeight: strong ? pw.FontWeight.bold : pw.FontWeight.normal,
            ),
          ),
        ],
      ),
    );
    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        maxPages: 30,
        margin: const pw.EdgeInsets.all(36),
        theme: pw.ThemeData.withFont(base: regular, bold: bold),
        header: (context) => pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 18),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'AutoCatalog',
                style: pw.TextStyle(
                  color: accent,
                  fontSize: 20,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.Text(
                'АВТОСАЛОН',
                style: pw.TextStyle(color: muted, fontSize: 9),
              ),
            ],
          ),
        ),
        footer: (context) => pw.Padding(
          padding: const pw.EdgeInsets.only(top: 15),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'Учебный предварительный расчёт',
                style: pw.TextStyle(fontSize: 8, color: muted),
              ),
              pw.Text(
                'Страница ${context.pageNumber} из ${context.pagesCount}',
                style: pw.TextStyle(fontSize: 8, color: muted),
              ),
            ],
          ),
        ),
        build: (_) => [
          pw.Text(
            'Предварительный расчёт',
            style: pw.TextStyle(
              fontSize: 23,
              color: ink,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
          pw.SizedBox(height: 8),
          pw.Text(
            'Дата: $dateText  |  Автомобилей: ${quote.lines.length}',
            style: pw.TextStyle(fontSize: 10, color: muted),
          ),
          pw.SizedBox(height: 16),
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              color: pale,
              borderRadius: pw.BorderRadius.circular(7),
            ),
            child: pw.Text(
              'Заказ и оплата не созданы. Цены зафиксированы для этого расчёта. '
              'Оплата в сценарии используется только для вычисления остатка.',
              style: pw.TextStyle(fontSize: 9, color: ink),
            ),
          ),
          pw.SizedBox(height: 18),
          pw.Table(
            border: pw.TableBorder.all(
              color: PdfColor.fromInt(0xffdfe5ec),
              width: .5,
            ),
            columnWidths: const {
              0: pw.FlexColumnWidth(3.5),
              1: pw.FlexColumnWidth(2),
              2: pw.FlexColumnWidth(1),
              3: pw.FlexColumnWidth(2),
            },
            children: [
              pw.TableRow(
                repeat: true,
                decoration: pw.BoxDecoration(color: accent),
                children: [
                  cell('Автомобиль / VIN', header: true),
                  cell('Цена', header: true),
                  cell('Скидка', header: true),
                  cell('После скидки', header: true),
                ],
              ),
              for (final line in quote.lines)
                pw.TableRow(
                  children: [
                    cell('${line.label}\nVIN: ${line.vin}'),
                    cell(MoneyInput.format(line.priceMinor)),
                    cell(
                      '${MoneyInput.editable(line.discountBasisPoints).replaceAll('.', ',')}%',
                    ),
                    cell(MoneyInput.format(line.price.totalMinor)),
                  ],
                ),
            ],
          ),
          pw.SizedBox(height: 20),
          pw.Inseparable(
            child: pw.Container(
              padding: const pw.EdgeInsets.all(16),
              decoration: pw.BoxDecoration(
                color: pale,
                borderRadius: pw.BorderRadius.circular(8),
              ),
              child: pw.Column(
                children: [
                  summaryRow('Стоимость до скидок', quote.totals.originalMinor),
                  summaryRow('Общая скидка', quote.totals.discountMinor),
                  pw.Divider(color: PdfColor.fromInt(0xffd3dde6)),
                  summaryRow('Итого', quote.totals.totalMinor, strong: true),
                  summaryRow('Оплата в сценарии', quote.paymentMinor),
                  pw.Divider(color: PdfColor.fromInt(0xffd3dde6)),
                  summaryRow(
                    'Остаток к оплате',
                    quote.totals.balanceMinor,
                    strong: true,
                  ),
                ],
              ),
            ),
          ),
          pw.SizedBox(height: 14),
          pw.Text(
            'Правило скидки: от 0 до 10%. Округление каждой позиции до копейки. '
            'Документ не является сохранённым заказом или подтверждением оплаты.',
            style: pw.TextStyle(fontSize: 9, color: muted),
          ),
        ],
      ),
    );
    return document.save();
  }
}
