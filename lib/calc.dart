// Per-car totals on top of the shared money engine.
import 'package:garage_money/garage_money.dart';

import 'models.dart';

MoneySettings settingsOf(Car car) =>
    MoneySettings(faiz: car.faiz, stopaj: car.stopaj);

Value? valueOf(Cost c, Car car, Money m) => c.tutar == null
    ? null
    : m.value(
        c.tarih,
        c.tutar!,
        c.pb,
        settingsOf(car),
        until: car.isSold ? car.saleTarih : null,
      );

class BudgetLine {
  final Budget b;
  final List<Cost> costs; // costs linked to this line
  final double spent; // in the budget's currency
  BudgetLine(this.b, this.costs, this.spent);

  double get planned => b.cancelled ? 0 : (b.tutar ?? 0);
  double get left => planned - spent;
  bool get over => !b.cancelled && left < -0.005;
  bool get done => !b.cancelled && planned > 0 && left.abs() < 0.005;
}

BudgetLine budgetLine(Budget b, List<Cost> all, Money m) {
  final linked = all.where((c) => c.budget == b.id).toList();
  var spent = b.spentManual ?? 0;
  for (final c in linked) {
    if (c.tutar == null) continue;
    spent += m.convert(c.tutar!, c.pb, b.pb, c.tarih) ?? 0;
  }
  return BudgetLine(b, linked, spent);
}

class CarTotals {
  final String currency; // the car's reporting currency, USD or EUR
  CarTotals(this.currency);

  final all = Sum();
  final byType = {for (final t in CostType.values) t: Sum()};
  final byProject = <String, Sum>{};
  double budgetLeft = 0; // still to spend on open lines, today's rate
  int openBudgets = 0;
  int undated = 0; // costs without a date or rate, left out of the sums
  /// Costs whose date is written but is not a valid YYYY-MM-DD date. They
  /// are left out of the sums and listed so they can be fixed (DEF-02).
  final badDates = <Cost>[];

  /// The car is sold but its sale date is missing or invalid, so deposit
  /// interest runs to today.
  bool badSaleDate = false;

  /// What [s] adds up to in the car's currency.
  double of(Sum? s) => s == null ? 0 : s.inCur(currency);

  double get spent => of(all);

  /// Spent so far plus what the open budget lines still need.
  double get projected => spent + budgetLeft;
}

CarTotals carTotals(Car car, List<Cost> costs, List<Budget> budgets, Money m) {
  final t = CarTotals(car.currency);
  t.badSaleDate = car.isSold && !isDay(car.saleTarih);
  for (final c in costs) {
    if (c.tutar != null && c.tarih.isNotEmpty && !isDay(c.tarih)) {
      t.badDates.add(c);
      continue;
    }
    final v = valueOf(c, car, m);
    if (v == null) {
      t.undated++;
      continue;
    }
    t.all.add(v);
    t.byType[c.type]!.add(v);
    if (c.project.isNotEmpty) {
      t.byProject.putIfAbsent(c.project, Sum.new).add(v);
    }
  }
  final cur = m.current;
  for (final b in budgets) {
    if (b.cancelled) continue;
    final l = budgetLine(b, costs, m);
    if (l.left > 0.005 && cur != null) {
      t.openBudgets++;
      t.budgetLeft += car.currency == 'EUR'
          ? Money.toEur(l.left, b.pb, cur)
          : Money.toUsd(l.left, b.pb, cur);
    }
  }
  return t;
}
