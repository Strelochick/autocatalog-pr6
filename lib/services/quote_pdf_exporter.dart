import 'package:flutter/services.dart';
import '../models/quote_document.dart';
import 'quote_pdf_builder.dart';
import 'download_file_stub.dart'
    if (dart.library.js_interop) 'download_file_web.dart'
    as platform;

typedef PdfDownload = Future<void> Function(Uint8List bytes, String filename);

class QuotePdfExporter {
  QuotePdfExporter({PdfDownload? download})
    : _download = download ?? platform.downloadFile;
  final PdfDownload _download;
  Future<List<ByteData>>? _fonts;
  Future<void> save(QuoteDocument quote) async {
    final fontData = await (_fonts ??=
        Future.wait([
          rootBundle.load('assets/fonts/Roboto-Regular.ttf'),
          rootBundle.load('assets/fonts/Roboto-Bold.ttf'),
        ]).catchError((Object error) {
          _fonts = null;
          throw error;
        }));
    final builder = QuotePdfBuilder(
      regularFont: fontData[0].buffer.asUint8List(
        fontData[0].offsetInBytes,
        fontData[0].lengthInBytes,
      ),
      boldFont: fontData[1].buffer.asUint8List(
        fontData[1].offsetInBytes,
        fontData[1].lengthInBytes,
      ),
    );
    final bytes = await builder.build(quote);
    await _download(bytes, quote.filename);
  }
}
