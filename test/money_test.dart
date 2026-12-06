import 'package:flutter_test/flutter_test.dart';
import 'package:garage_money/garage_money.dart';

void main() {
  final m = Money(const [
    Rate('2025-01-02', 40, 42),
    Rate('2025-01-06', 41, 43),
  ], today: '2025-02-01');

  test('rateAt takes the last rate on or before the date', () {
    expect(m.rateAt('2025-01-02')!.usd, 40);
    expect(m.rateAt('2025-01-04')!.usd, 40); // weekend: Friday's rate
    expect(m.rateAt('2025-01-06')!.usd, 41);
    expect(m.rateAt('2030-01-01')!.usd, 41);
    expect(m.rateAt('2024-01-01')!.usd, 40); // before all: first rate
    expect(Money(const []).rateAt('2025-01-01'), isNull);
  });

  test('conversions match the Excel formulas', () {
    const r = Rate('d', 40, 42);
    expect(Money.toUsd(4000, 'TL', r), 100);
    expect(Money.toUsd(100, 'EUR', r), 105);
    expect(Money.toUsd(100, 'USD', r), 100);
    expect(Money.toEur(4200, 'TL', r), 100);
    expect(Money.toEur(105, 'USD', r), closeTo(100, 1e-9));
    expect(Money.toTl(100, 'EUR', r), 4200);
    expect(m.convert(100, 'USD', 'TL', '2025-01-06'), 4100);
  });

  test('value: TL at payment date and deposit interest to today', () {
    const s = MoneySettings(faiz: .35, stopaj: .12);
    final v = m.value('2025-01-02', 4000, 'TL', s)!;
    expect(v.usd, 100);
    expect(v.tl, 4000);
    expect(v.days, 30);
    expect(v.interest, closeTo(4000 * .35 / 365 * 30 * .88, 1e-9));
    // A sold car stops the interest at the sale date.
    final sold = m.value('2025-01-02', 4000, 'TL', s, until: '2025-01-12')!;
    expect(sold.days, 10);
    expect(m.value('', 1, 'TL', s), isNull);
  });

  test('Sum adds values', () {
    const s = MoneySettings();
    final sum = Sum()
      ..add(m.value('2025-01-02', 4000, 'TL', s))
      ..add(m.value('2025-01-06', 50, 'USD', s))
      ..add(null);
    expect(sum.n, 2);
    expect(sum.usd, 150);
    expect(sum.tl, 4000 + 50 * 41);
    expect(sum.tlOfUsd(m.current), 150 * 41);
  });
}
