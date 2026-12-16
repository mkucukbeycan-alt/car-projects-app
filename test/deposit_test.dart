// TCMB monthly deposit rates for TL, USD and EUR (owner 2026-12-16: "same
// as the diecast app"). Each month earns its own rate, compounded monthly,
// after stopaj; without TCMB rates the fixed yearly rate stays (Excel).
import 'package:carprojects/deposit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garage_money/garage_money.dart';

void main() {
  const s = MoneySettings(faiz: .4, stopaj: .1);
  const rates = [Rate('2026-01-01', 40.0, 50.0)];

  test('growth: one month at its own rate, then the next', () {
    final m = {'2026-01': .36, '2026-02': .48};
    // 31 days of January, then 10 days of February, compounded.
    final g = DepositRates.growth(m, .1, '2026-01-01', '2026-02-11');
    final want = (1 + .36 * 31 / 365 * .9) * (1 + .48 * 10 / 365 * .9) - 1;
    expect(g, closeTo(want, 1e-12));
  });

  test('growth: months not published yet use the latest earlier one', () {
    final m = {'2026-01': .36};
    final g = DepositRates.growth(m, 0, '2026-03-01', '2026-03-11');
    expect(g, closeTo(.36 * 10 / 365, 1e-12));
    expect(DepositRates.growth(const {}, 0, '2026-01-01', '2026-03-01'), 0);
    expect(DepositRates.growth(m, 0, '2026-03-01', '2026-03-01'), 0);
  });

  test('without TCMB rates: the fixed rate, as in the Excel sheet', () {
    final m = Money(rates, today: '2026-01-11');
    final v = m.value('2026-01-01', 4000, 'TL', s)!;
    expect(v.interest, closeTo(4000 * .4 / 365 * 10 * .9, 1e-9));
    expect(v.interestUsd, 0);
    expect(v.interestEur, 0);
  });

  test('with TCMB rates: TL, USD and EUR deposits each grow', () {
    final dep = DepositRates(
      tl: {'2026-01': .36},
      usd: {'2026-01': .03},
      eur: {'2026-01': .02},
    );
    final m = Money(rates, today: '2026-01-11', deposit: dep);
    final v = m.value('2026-01-01', 4000, 'TL', s)!; // $100, €80
    expect(v.interest, closeTo(4000 * .36 * 10 / 365 * .9, 1e-9));
    expect(v.interestUsd, closeTo(100 * .03 * 10 / 365 * .9, 1e-9));
    expect(v.interestEur, closeTo(80 * .02 * 10 / 365 * .9, 1e-9));
    expect(v.interestIn('EUR'), v.interestEur);
    final sum = Sum()
      ..add(v)
      ..add(v);
    expect(sum.interestIn('USD'), closeTo(2 * v.interestUsd, 1e-12));
  });

  test('a sold car stops earning on the sale date', () {
    final dep = DepositRates(tl: {'2026-01': .36});
    final m = Money(rates, today: '2026-12-01', deposit: dep);
    final v = m.value('2026-01-01', 4000, 'TL', s, until: '2026-01-11')!;
    expect(v.interest, closeTo(4000 * .36 * 10 / 365 * .9, 1e-9));
  });

  test('the published file and the stored copy', () {
    const body = '''
{"source": "TCMB EVDS",
 "tl": {"series": "TP.TRY.MT02", "months": {"2026-10": 43.1, "2026-11": 42.27}},
 "usd": {"series": "TP.USD.MT02", "months": {"2026-11": 2.89}},
 "eur": {"series": "TP.EUR.MT02", "months": {"2026-11": 1.5, "bad": 3}}}''';
    final d = parseDepositFile(body)!;
    expect(d.tl['2026-11'], closeTo(.4227, 1e-12));
    expect(d.usd['2026-11'], closeTo(.0289, 1e-12));
    expect(d.eur.keys, ['2026-11']);
    expect(d.eurSeries, 'TP.EUR.MT02');
    expect(d.latest, '2026-11');
    final back = depositFromDoc(depositToDoc(d, '2026-12-16'));
    expect(back.tl, d.tl);
    expect(back.eur, d.eur);
    expect(back.usdSeries, 'TP.USD.MT02');
    expect(
      depositLabel(d, .4),
      'TCMB monthly deposit rates to Nov 2026: TL 42.3%, USD 2.9%, EUR 1.5%',
    );
    expect(depositLabel(DepositRates.none, .35), contains('35%'));
    // The diecast file's shape (TL at the top) also reads.
    final old = parseDepositFile(
      '{"series": "TP.TRY.MT02", "months": {"2026-11": 42.27}}',
    )!;
    expect(old.tl['2026-11'], closeTo(.4227, 1e-12));
    expect(parseDepositFile('not json'), isNull);
    expect(parseDepositFile('{}'), isNull);
  });
}
