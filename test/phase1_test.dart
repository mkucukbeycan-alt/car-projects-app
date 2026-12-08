// Phase 1 (ADR plan): global search coverage, historical dates, audit
// ARC-01 (installation status on paste) and ARC-02 (replace a part).
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:carprojects/build.dart';
import 'package:carprojects/format.dart';
import 'package:carprojects/hdate.dart';
import 'package:carprojects/models.dart';
import 'package:carprojects/record.dart';
import 'package:carprojects/screens/build_sheet.dart';
import 'package:carprojects/screens/search.dart';
import 'package:carprojects/store.dart';
import 'package:flutter_test/flutter_test.dart';

class _Db implements FirebaseFirestore {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  group('global search', () {
    Store store() {
      final st = Store('u', db: _Db());
      st.carsLoaded = true;
      st.cars = [
        Car('c1', {
          'name': 'Porsche 997',
          'make': 'Porsche',
          'spec': [
            {'key': 'Drive', 'factory': '4WD', 'now': 'RWD'},
          ],
        }),
      ];
      st.costs['c1'] = [
        Cost('x102', {
          'item': 'Mega fuse 175A x2',
          'tutar': 10.53,
          'pb': 'USD',
          'tarih': '2024-10-31',
          'budget': 'b7',
        }),
        Cost('x191', {
          'item': 'Mega fuse 175A',
          'tutar': 10.89,
          'pb': 'USD',
          'tarih': '2026-10-30',
        }),
      ];
      st.budgets['c1'] = [
        Budget('b7', {'item': 'Electrical refresh', 'tutar': 500, 'pb': 'USD'}),
      ];
      st.maint['c1'] = [
        MaintItem('m1', {'item': 'Engine oil', 'years': 1}),
      ];
      st.docs['c1'] = [
        CarDoc('d1', {'kind': 'Insurance', 'title': 'Kasko policy 2026'}),
      ];
      return st;
    }

    test('"Mega" finds both fuse purchases, with car, date and budget', () {
      final hits = searchGarage(store(), 'Mega', finances: true);
      final costs = hits.where((h) => h.kind == 'Costs').toList();
      expect(costs.length, 2);
      expect(costs.every((h) => h.carId == 'c1'), isTrue);
      expect(costs.first.sub, contains('Porsche 997'));
      expect(
        costs.any((h) => h.sub.contains('→ budget: Electrical refresh')),
        isTrue,
      );
      expect(costs.any((h) => h.sub.contains('31.10.2024')), isTrue);
    });

    test('maintenance plan, documents, budget and factory vs now', () {
      final st = store();
      expect(
        searchGarage(st, 'engine oil').map((h) => h.kind),
        contains('Maintenance plan'),
      );
      expect(
        searchGarage(st, 'kasko').map((h) => h.kind),
        contains('Documents'),
      );
      expect(
        searchGarage(
          st,
          'electrical refresh',
          finances: true,
        ).map((h) => h.kind),
        contains('Budget'),
      );
      expect(
        searchGarage(st, 'RWD').map((h) => h.kind),
        contains('Factory vs now'),
      );
    });

    test('type filter Costs keeps only money records', () {
      final hits = searchGarage(store(), '', kind: 'Costs', finances: true);
      expect(hits, isNotEmpty);
      expect(hits.every((h) => searchKinds['Costs']!.contains(h.kind)), isTrue);
    });
  });

  group('historical dates', () {
    test('precision of each stored form', () {
      expect(precisionOf('2025-07-14'), DatePrecision.day);
      expect(precisionOf('2025-07'), DatePrecision.month);
      expect(precisionOf('2025'), DatePrecision.year);
      expect(precisionOf(''), DatePrecision.unknown);
      expect(precisionOf('2025-02-30'), DatePrecision.unknown);
      expect(precisionOf('2025-13'), DatePrecision.unknown);
      expect(isHistDate(''), isTrue);
      expect(isHistDate('2025-13'), isFalse);
    });

    test('parse dates as records write them', () {
      expect(parseHistDate('2025-07-14'), '2025-07-14');
      expect(parseHistDate('14.07.2025'), '2025-07-14');
      expect(parseHistDate('2025-7'), '2025-07');
      expect(parseHistDate('07/2025'), '2025-07');
      expect(parseHistDate('around 2019'), '2019');
      expect(parseHistDate('spring'), '');
      expect(parseHistDate('?'), '');
    });

    test('a partial date never makes a precise deadline', () {
      expect(addYearsHist('2025', 1), '2026');
      expect(addYearsHist('2025-07', 2), '2027-07');
      expect(addYearsHist('2024-02-29', 1), '2025-02-28');
      expect(addYearsHist('', 1), '');
    });

    test('sorting: year before month before day', () {
      final l = ['2025-03-10', '2025', '2025-03', '2024-12-31']
        ..sort((a, b) => histSortKey(a).compareTo(histSortKey(b)));
      expect(l, ['2024-12-31', '2025', '2025-03', '2025-03-10']);
    });

    test('display', () {
      expect(fmtD('2025-07-14'), '14.07.2025');
      expect(fmtD('2025-07'), 'July 2025');
      expect(fmtD('2025'), '2025');
    });

    test('pasted records keep month and year-only dates', () {
      final r = parseRecord('''
| Date | Job | Type |
|---|---|---|
| 2019 | Clutch replaced | Maintenance |
| 2025-05 | Engine test fit | Restoration |
| 2025-07-14 | V6 refresh | Restoration |
''');
      expect(r.jobs.map((j) => j['tarih']), ['2019', '2025-05', '2025-07-14']);
    });
  });

  group('ARC-01: installation status on paste', () {
    test('every status, negations first', () {
      String p(String s) => placeFromText(s).place;
      String f(String s) => placeFromText(s).fate;
      expect(p('Fitted'), 'Fitted');
      expect(p('Installed'), 'Fitted');
      expect(p(''), 'Fitted');
      expect(p('Not fitted'), 'Not fitted');
      expect(p('Absent (never had it)'), 'Not fitted');
      expect(p('not installed'), 'Not fitted');
      expect(p('Ordered'), 'Ordered');
      expect(p('Planned'), 'Planned');
      expect(p('Off the car'), 'Off the car');
      expect(p('Removed'), 'Off the car');
      expect(p('Spare'), 'Off the car');
      expect(f('Spare'), 'Keep as spare');
      expect(f('Kept as fallback'), 'Keep as spare');
      expect(f('For sale'), 'For sale');
      expect(f('Sold'), 'Sold');
      expect(p('not fitted yet'), 'Off the car');
      expect(f('not fitted yet'), 'Waiting to be fitted');
    });

    test('Turkish status words', () {
      String p(String s) => placeFromText(s).place;
      expect(p('takılı'), 'Fitted');
      expect(p('takılı değil'), 'Not fitted');
      expect(p('sökük'), 'Off the car');
      expect(p('sipariş verildi'), 'Ordered');
      expect(p('planlandı'), 'Planned');
      expect(placeFromText('yedek').fate, 'Keep as spare');
    });

    test('unclear text is Fitted but reported, and kept in the note', () {
      expect(placeFromText('see photo').clear, isFalse);
      final rows = parseBuildTable('''
| Component | Status |
|---|---|
| Fog lights | Not fitted |
| Alternator | Ordered |
| Seat | see photo |
''');
      expect(rows.map((r) => r['place']), ['Not fitted', 'Ordered', 'Fitted']);
      expect(rows[2][unclearKey], isTrue);
      expect(rows[2]['note'], contains('see photo'));
      expect(forSaving(rows[2]).containsKey(unclearKey), isFalse);
      expect(BuildItem('x', forSaving(rows[0])).place, 'Not fitted');
    });
  });

  group('ARC-02: replace a part', () {
    final old = BuildItem('b1', {
      'name': 'Window motor',
      'unit': 'Doors',
      'system': 'Electrical',
      'position': 'Left',
      'confidence': 'Hypothesis',
      'note': 'Original motor.',
    });

    test('the new part starts with no date and the old confidence', () {
      final p = replacementPreset(old);
      expect(p['confidence'], 'Hypothesis');
      expect(p.containsKey('fittedOn'), isFalse);
      expect(p['place'], 'Fitted');
      expect(p['position'], 'Left');
    });

    test('the old part goes off the car with the date as known', () {
      final d = replacedOldData(old, 'Keep as spare', '2026-08');
      expect(d['place'], 'Off the car');
      expect(d['fate'], 'Keep as spare');
      expect(d['removedOn'], '2026-08');
      expect(d['note'], 'Original motor. Replaced August 2026.');
      final u = replacedOldData(old, 'Gone', '');
      expect(u['removedOn'], '');
      expect(u['note'], 'Original motor. Replaced.');
    });
  });
}
