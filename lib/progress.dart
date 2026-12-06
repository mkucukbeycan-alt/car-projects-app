// How far a car's restoration has come: planned work done against all
// planned work (wishlist items and priced budget lines, counted once).
import 'package:garage_money/garage_money.dart';

import 'calc.dart';
import 'models.dart';

class Progress {
  final int done;
  final int total;
  const Progress(this.done, this.total);
  double get frac => total == 0 ? 0 : done / total;
  int get open => total - done;
}

Progress carProgress(
  List<WishItem> wishes,
  List<Budget> budgets,
  List<Cost> costs,
  Money m,
) {
  var done = 0, total = 0;
  final linked = <String>{};
  for (final w in wishes) {
    if (w.status == 'Dropped') continue;
    if (w.budget.isNotEmpty) linked.add(w.budget);
    total++;
    if (w.status == 'Done') done++;
  }
  for (final b in budgets) {
    if (b.cancelled || (b.tutar ?? 0) <= 0 || linked.contains(b.id)) continue;
    total++;
    if (budgetLine(b, costs, m).done) done++;
  }
  return Progress(done, total);
}
