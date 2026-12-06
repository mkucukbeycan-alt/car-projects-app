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
  final all = Sum();
  final byType = {for (final t in CostType.values) t: Sum()};
  final byProject = <String, Sum>{};
  double budgetLeftUsd = 0; // still to spend on open budget lines
  int openBudgets = 0;
  int undated = 0; // costs without a date or rate, left out of the sums

  /// Spent so far plus what the open budget lines still need.
  double get projectedUsd => all.usd + budgetLeftUsd;

  /// Everything except the purchase: what the work has cost.
  double get workUsd => all.usd - byType[CostType.purchase]!.usd;
}

CarTotals carTotals(Car car, List<Cost> costs, List<Budget> budgets, Money m) {
  final t = CarTotals();
  for (final c in costs) {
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
      t.budgetLeftUsd += Money.toUsd(l.left, b.pb, cur);
    }
  }
  return t;
}
