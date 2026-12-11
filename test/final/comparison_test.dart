import 'package:flutter_test/flutter_test.dart';
import 'package:calc_web/models/comparison_query.dart';
import 'package:calc_web/models/quote_document.dart';
import 'package:calc_web/state/comparison_notifier.dart';
import 'package:calc_web/state/quote_notifier.dart';
import 'package:calc_web/data/seed_data.dart';

void main() {
  test(
    'hash comparison links keep the deployed root and share filter state',
    () {
      final uri = ComparisonQuery([2, 3]).shareUri(
        Uri.parse('https://example.test/autocatalog/#/compare?ids=1,2'),
      );
      expect(uri.path, '/autocatalog/');
      expect(uri.query, '');
      expect(ComparisonQuery.fromUri(Uri.parse(uri.fragment)).ids, [2, 3]);
    },
  );
  test('comparison adds removes and caps at three different cars', () {
    final n = ComparisonNotifier();
    addTearDown(n.dispose);
    expect(n.toggle(1), ComparisonToggle.added);
    n.toggle(2);
    n.toggle(3);
    expect(n.toggle(4), ComparisonToggle.limitReached);
    expect(n.ids, [1, 2, 3]);
    expect(n.toggle(2), ComparisonToggle.removed);
    expect(n.toggle(4), ComparisonToggle.added);
    expect(n.ids, [1, 3, 4]);
  });
  test('comparison query roundtrip preserves ordered unique IDs', () {
    final q = ComparisonQuery.fromUri(Uri.parse('/compare?ids=3,1,2'));
    expect(ComparisonQuery.fromUri(q.toUri()).ids, [3, 1, 2]);
    expect(() => q.ids.add(4), throwsUnsupportedError);
  });
  for (final text in [
    '1,2,3,4',
    '1,1',
    '-1,2',
    'abc,2',
    '0,1',
    '9999999999',
    '1,,2',
  ]) {
    test('invalid comparison link $text fails before fetching', () {
      expect(
        () => ComparisonQuery.fromUri(
          Uri(path: '/compare', queryParameters: {'ids': text}),
        ),
        throwsFormatException,
      );
    });
  }
  test('shared comparison preserves the real deployed subdirectory', () {
    final uri = ComparisonQuery([1, 2]).shareUri(
      Uri.parse('https://example.test/autocatalog/compare?unused=1#part'),
    );
    expect(uri.path, '/autocatalog/compare');
    expect(uri.queryParameters, {'ids': '1,2'});
    expect(uri.fragment, '');
  });
  test('selection cannot be modified through its public list', () {
    final n = ComparisonNotifier();
    addTearDown(n.dispose);
    n.replace([2, 3]);
    expect(() => n.ids.add(4), throwsUnsupportedError);
    expect(() => n.replace([1, 1]), throwsFormatException);
    expect(n.ids, [2, 3]);
  });
  test('PDF export snapshot is immutable and independent of later edits', () {
    final q = QuoteNotifier();
    addTearDown(q.dispose);
    q.add(seedCars.first);
    q.edit(0, discount: '10');
    q.payment('1000000');
    final snapshot = q.snapshot(at: DateTime(2026, 12, 10));
    q.edit(0, price: '1', discount: '0');
    q.clear();
    expect(snapshot.lines.single.priceMinor, 425000000);
    expect(snapshot.totals.balanceMinor, 282500000);
    expect(snapshot.filename, 'AutoCatalog-calculation-2026-12-10.pdf');
    expect(() => snapshot.lines.clear(), throwsUnsupportedError);
  });
  test('invalid and empty quotes cannot be exported', () {
    final q = QuoteNotifier();
    addTearDown(q.dispose);
    expect(() => q.snapshot(), throwsStateError);
    expect(
      () =>
          QuoteDocument(lines: [], paymentMinor: 0, createdAt: DateTime(2026)),
      throwsArgumentError,
    );
    expect(
      () => QuoteDocument(
        lines: const [
          QuoteDocumentLine(
            label: 'BMW',
            vin: 'WBAAA000000000001',
            priceMinor: 100,
            discountBasisPoints: 1001,
          ),
        ],
        paymentMinor: 0,
        createdAt: DateTime(2026),
      ),
      throwsArgumentError,
    );
  });
}
