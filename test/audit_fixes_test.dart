// Tests for the fixes approved from the Gemini audit of v0.9.7
// (docs/audits/2026-12-07-gemini-v0.9.7/). Finding IDs as in the audit.
import 'dart:async';
import 'dart:convert';

import 'package:carprojects/calc.dart';
import 'package:carprojects/car_files.dart';
import 'package:carprojects/edit.dart';
import 'package:carprojects/importer.dart';
import 'package:carprojects/models.dart';
import 'package:carprojects/net_photo.dart';
import 'package:carprojects/plan.dart';
import 'package:carprojects/sync.dart';
import 'package:flutter/widgets.dart'
    show Directionality, TextDirection, ValueKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:garage_money/garage_money.dart';

import 'xlsx_builder.dart';

/// Storage in memory: a set of paths, some of which refuse to be deleted.
class FakeFiles implements FileStore {
  final Set<String> files;
  final Set<String> stuck;
  final bool canList;
  FakeFiles(this.files, {this.stuck = const {}, this.canList = true});

  @override
  Future<List<String>> listAll(String folder) async {
    if (!canList) throw Exception('offline');
    return [
      for (final f in files)
        if (f.startsWith('$folder/')) f,
    ];
  }

  @override
  Future<void> delete(String path) async {
    if (stuck.contains(path)) throw Exception('network');
    files.remove(path);
  }

  @override
  String? pathOf(String url) =>
      url.startsWith('https://store/') ? url.substring(14) : null;
}

void main() {
  const rates = [Rate('2025-01-02', 40, 42), Rate('2025-06-02', 41, 43)];
  final m = Money(rates.toList(), today: '2025-12-31');
  const s = MoneySettings();

  group('DEF-02 dates in money maths', () {
    test('isDay accepts only real YYYY-MM-DD dates', () {
      expect(isDay('2025-01-02'), isTrue);
      for (final bad in [
        '',
        '2025',
        '2025-05',
        'invalid',
        '2025-02-30',
        '2025-13-01',
        '02.01.2025',
        '2025-1-2',
      ]) {
        expect(isDay(bad), isFalse, reason: bad);
      }
    });

    test('invalid payment dates give no value instead of throwing', () {
      for (final bad in ['', '2025', '2025-05', 'invalid', '2025-02-30']) {
        expect(m.value(bad, 1000, 'TL', s), isNull, reason: bad);
      }
      expect(daysBetween('2025', '2025-12-31'), 0);
    });

    test('valid values are unchanged; a bad end date counts as today', () {
      final v = m.value('2025-01-02', 1000, 'TL', s)!;
      expect(v.usd, 25);
      expect(v.days, 363);
      final sold = m.value('2025-01-02', 1000, 'TL', s, until: '2025-07-02');
      expect(sold!.days, 181);
      final bad = m.value('2025-01-02', 1000, 'TL', s, until: '2025-07');
      expect(bad!.days, 363);
    });

    test('car totals list costs with invalid dates apart', () {
      final car = Car('c', {'name': 'Test', 'currency': 'USD'});
      final costs = [
        Cost('a', {
          'item': 'Good',
          'tutar': 4000,
          'pb': 'TL',
          'tarih': '2025-01-02',
        }),
        Cost('b', {
          'item': 'Partial',
          'tutar': 100,
          'pb': 'USD',
          'tarih': '2025-05',
        }),
        Cost('c', {'item': 'No date', 'tutar': 100, 'pb': 'USD'}),
      ];
      final t = carTotals(car, costs, const [], m);
      expect(t.spent, 100); // only the good one
      expect(t.badDates.map((c) => c.item), ['Partial']);
      expect(t.undated, 1);
      expect(t.badSaleDate, isFalse);
    });

    test('a sold car with an invalid sale date is flagged', () {
      final car = Car('c', {
        'name': 'Test',
        'status': 'sold',
        'saleTarih': '2025-07',
      });
      final t = carTotals(car, const [], const [], m);
      expect(t.badSaleDate, isTrue);
    });

    test(
      'garage costs with invalid dates are listed, not dropped silently',
      () {
        final list = [
          GarageCost('a', {
            'item': 'Rent',
            'tutar': 100,
            'tarih': '2025-11-01',
            'monthly': true,
          }),
          GarageCost('b', {'item': 'Bad', 'tutar': 100, 'tarih': '2025-11'}),
          GarageCost('c', {
            'item': 'Bad end',
            'tutar': 100,
            'tarih': '2025-12-01',
            'monthly': true,
            'until': 'soon',
          }),
        ];
        expect(occurrences(list[1], '2025-12-31'), isEmpty);
        expect(occurrences(list[2], '2025-12-31'), ['2025-12-01']);
        final t = garageTotals(list, m);
        expect(t.badDates.map((c) => c.item), ['Bad', 'Bad end']);
        expect(t.all.n, 3); // Rent twice + Bad end once
      },
    );
  });

  group('DEF-03 Yapılanlar date column', () {
    test('parseDate never returns null for a number', () {
      for (final n in [20001, 25001, 202501, 2000000]) {
        expect(parseDate(n), isNotNull, reason: '$n');
      }
    });

    test('a job number over 20000 in the date column does not crash', () {
      final book = buildXlsx({
        'Harcamalar': [
          ['No', 'Harcama Kalemi', 'Tutar', 'Para Birimi', 'Tarih'],
        ],
        'Yapılanlar': [
          ['Tarih', 'BAKIM', 'TL'],
          [25001, 'Job numbered instead of dated', 100],
          [202501, 'Another number', 200],
        ],
      });
      late ImportPlan p;
      expect(() => p = parseWorkbook('Test.xlsx', book), returnsNormally);
      // Documented assumption: such numbers are read as dates.
      expect(p.jobs.length, 2);
    });
  });

  group('DEF-01 / RSK-04 car files', () {
    const folder = 'users/u/cars/car1';
    test('only files in the car folder, never ones used elsewhere', () {
      final todo = carFilesToDelete(
        folder: folder,
        listed: ['$folder/a.jpg', '$folder/docs/b.pdf', '$folder/shared.jpg'],
        referenced: [
          '$folder/c.jpg', // named by a record, missed by the listing
          'users/u/library/manual.pdf', // library: shared, never removed
          'users/u/cars/car2/x.jpg', // another car's file
        ],
        usedElsewhere: {'$folder/shared.jpg'},
      );
      expect(todo, ['$folder/a.jpg', '$folder/c.jpg', '$folder/docs/b.pdf']);
    });

    test('a folder name prefix of another car is not matched', () {
      final todo = carFilesToDelete(
        folder: folder,
        listed: const [],
        referenced: ['users/u/cars/car10/x.jpg'],
        usedElsewhere: const {},
      );
      expect(todo, isEmpty);
    });

    test('partial failures are reported and can be retried', () async {
      final fs = FakeFiles(
        {'$folder/a.jpg', '$folder/b.jpg', 'users/u/library/m.pdf'},
        stuck: {'$folder/b.jpg'},
      );
      final (n, left) = await removeCarFiles(fs, folder: folder);
      expect(n, 1);
      expect(left, ['$folder/b.jpg']);
      expect(fs.files, contains('users/u/library/m.pdf'));
      final retry = FakeFiles(fs.files);
      final (n2, left2) = await removeCarFiles(retry, folder: folder);
      expect(n2, 1);
      expect(left2, isEmpty);
      expect(retry.files, {'users/u/library/m.pdf'});
    });

    test(
      'when the folder cannot be listed, the folder is reported left',
      () async {
        final fs = FakeFiles({'$folder/a.jpg'}, canList: false);
        final (n, left) = await removeCarFiles(
          fs,
          folder: folder,
          referenced: ['$folder/a.jpg'],
        );
        expect(n, 1);
        expect(left, ['$folder/']);
      },
    );

    test('external links and assets are not storage files', () {
      final fs = FakeFiles({});
      expect(fs.pathOf('asset:porsche_997'), isNull);
      expect(fs.pathOf('https://example.com/a.pdf'), isNull);
    });
  });

  group('RSK-02 write confirmation', () {
    const wait = Duration(milliseconds: 50);
    test('confirmed in time', () async {
      final r = await settle(Future.value(), wait: wait, onLateError: (_) {});
      expect(r.$1, SyncState.confirmed);
    });

    test('rejected in time', () async {
      final r = await settle(
        Future.error('denied'),
        wait: wait,
        onLateError: (_) => fail('not late'),
      );
      expect(r, (SyncState.failed, 'denied'));
    });

    test('pending offline, and a later rejection is still reported', () async {
      final c = Completer<void>();
      final late = <Object>[];
      final r = await settle(c.future, wait: wait, onLateError: late.add);
      expect(r.$1, SyncState.pending);
      c.completeError('permission-denied');
      await Future<void>.delayed(Duration.zero);
      expect(late, ['permission-denied']);
    });
  });

  group('S2-M5 not defects (regression tests)', () {
    test('S2-M5a: parseAmt tells formulas from plain numbers', () {
      expect(parseAmt('25').v, 25);
      expect(parseAmt('25').f, isNull);
      expect(parseAmt('-25').v, -25);
      expect(parseAmt('-25').f, isNull); // a leading minus is not a formula
      expect(parseAmt('10-5').v, 5);
      expect(parseAmt('10-5').f, '=10-5');
      expect(parseAmt('6.15*1.0635').f, '=6.15*1.0635');
      expect(parseAmt('27,5').v, 27.5);
      expect(parseAmt('a-b').err, isTrue);
      expect(parseAmt('1.-2').err, isTrue); // malformed: rejected, no crash
      expect(parseAmt('').v, isNull);
    });

    test(
      'S2-M5b: TCMB XML, USD/EUR banknote buying; units of others ignored',
      () {
        const xml = """<?xml version="1.0" encoding="UTF-8"?>
<Tarih_Date Tarih="02.12.2026" Date="12/02/2026" Bulten_No="2026/228">
  <Currency CrossOrder="0" Kod="USD" CurrencyCode="USD">
    <Unit>1</Unit><Isim>ABD DOLARI</Isim><CurrencyName>US DOLLAR</CurrencyName>
    <ForexBuying>42.4012</ForexBuying><ForexSelling>42.4776</ForexSelling>
    <BanknoteBuying>42.3715</BanknoteBuying><BanknoteSelling>42.5413</BanknoteSelling>
  </Currency>
  <Currency CrossOrder="9" Kod="EUR" CurrencyCode="EUR">
    <Unit>1</Unit><Isim>EURO</Isim><CurrencyName>EURO</CurrencyName>
    <ForexBuying>49.2410</ForexBuying><ForexSelling>49.3297</ForexSelling>
    <BanknoteBuying>49.2065</BanknoteBuying><BanknoteSelling>49.4037</BanknoteSelling>
  </Currency>
  <Currency CrossOrder="12" Kod="JPY" CurrencyCode="JPY">
    <Unit>100</Unit><Isim>JAPON YENI</Isim><CurrencyName>JAPENESE YEN</CurrencyName>
    <ForexBuying>27.1500</ForexBuying><ForexSelling>27.3300</ForexSelling>
    <BanknoteBuying>26.9600</BanknoteBuying><BanknoteSelling>27.5100</BanknoteSelling>
  </Currency>
</Tarih_Date>""";
        final r = parseRateFile('today.xml', utf8.encode(xml));
        expect(r, [('2026-12-02', 42.3715, 49.2065)]);
      },
    );
  });

  testWidgets('UAT thumbnails: each photo image is keyed by its URL', (
    t,
  ) async {
    await t.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: NetPhoto(imageUrl: 'https://store/a_t.jpg'),
      ),
    );
    expect(find.byKey(const ValueKey('https://store/a_t.jpg')), findsOneWidget);
  });
}
