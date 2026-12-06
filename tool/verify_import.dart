// ignore_for_file: avoid_print
// Checks the importer against a real workbook: the app's totals must match
// what Excel saved. Run: dart run tool/verify_import.dart file.xlsx [today]
// (Your own files stay on your computer; nothing here is uploaded.)
import 'dart:io';

import 'package:carprojects/calc.dart';
import 'package:carprojects/importer.dart';
import 'package:carprojects/models.dart';
import 'package:garage_money/garage_money.dart';

void main(List<String> args) {
  final f = File(args.first);
  final p = parseWorkbook(f.path, f.readAsBytesSync());
  final m = Money(
    p.rates..sort((a, b) => a.date.compareTo(b.date)),
    today: args.length > 1 ? args[1] : null,
  );
  final car = Car('c', {'faiz': p.faiz, 'stopaj': p.stopaj});
  final costs = [for (final c in p.costs) Cost(c['id'], c)];
  final budgets = [for (final b in p.budgets) Budget(b['id'], b)];
  final t = carTotals(car, costs, budgets, m);
  String d(double? v) => v == null ? '-' : v.toStringAsFixed(2);
  print(
    '${p.costs.length} costs, ${p.budgets.length} budget lines, '
    '${p.rates.length} rates, faiz ${p.faiz}, projects ${p.projects}',
  );
  for (final ty in CostType.values) {
    print('  ${ty.label}: ${p.count(ty)} rows, USD ${d(t.byType[ty]!.usd)}');
  }
  print('USD app ${d(t.all.usd)}  excel ${d(p.xlUsd)}');
  print('EUR app ${d(t.all.eur)}  excel ${d(p.xlEur)}');
  for (final e in p.xlTagUsd.entries) {
    final app = e.key.toLowerCase() == 'bakım'
        ? t.byType[CostType.maintenance]!.usd
        : t.byProject[e.key]?.usd;
    print('tag ${e.key}: app ${d(app)}  excel ${d(e.value)}');
  }
  print(
    'undated ${t.undated}; budget left USD ${d(t.budgetLeftUsd)} '
    'over ${t.openBudgets} lines; projected ${d(t.projectedUsd)}',
  );
  print(
    'linked costs: ${p.costs.where((c) => c['budget'] != null).length}; '
    'cancelled budgets: ${p.budgets.where((b) => b['cancelled'] == true).length}',
  );
  print('purchase: ${p.purchase}');
  print('interest TL ${d(t.all.interest)}, TL ${d(t.all.tl)}');
  p.notes.forEach(print);
}
