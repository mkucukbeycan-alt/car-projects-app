// The Plan tab: what needs doing across every car. Maintenance that is
// overdue or coming up, items never logged, and budget lines still open.
import 'package:garage_money/garage_money.dart';
import 'package:material_ui/material_ui.dart';

import '../calc.dart';
import '../format.dart';
import '../models.dart';
import '../plan.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'car_page.dart';
import 'cost_editor.dart';
import 'maint.dart';

class PlanPage extends StatelessWidget {
  const PlanPage({super.key});

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final m = st.money;
    final today = todayStr();
    final cars = st.cars.where((c) => c.status != CarStatus.sold).toList();

    final byState = <DueState, List<(Car, Due)>>{};
    for (final c in cars) {
      for (final i in st.maintOf(c.id)) {
        final d = dueOf(i, today, carKm: c.km);
        byState.putIfAbsent(d.state, () => []).add((c, d));
      }
    }
    for (final l in byState.values) {
      l.sort((a, b) => (a.$2.year ?? 9999).compareTo(b.$2.year ?? 9999));
    }

    final open = <(Car, BudgetLine)>[];
    for (final c in cars) {
      final costs = st.costsOf(c.id);
      for (final b in st.budgetOf(c.id)) {
        if (b.cancelled) continue;
        final l = budgetLine(b, costs, m);
        if (l.left > 0.005) open.add((c, l));
      }
    }

    List<Widget> section(DueState s, String title) {
      final l = byState[s] ?? const [];
      if (l.isEmpty) return const [];
      return [
        SectionTitle('$title (${l.length})'),
        for (final (c, d) in l)
          _DueTile(car: c, due: d, showCar: cars.length > 1),
      ];
    }

    final nothing = byState.isEmpty && open.isEmpty;
    return Scaffold(
      appBar: AppBar(title: Text('PLAN', style: PL.display(26))),
      body: !st.carsLoaded
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.only(bottom: 96),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                  child: Wrap(
                    spacing: 22,
                    runSpacing: 10,
                    children: [
                      Stat(
                        '${byState[DueState.overdue]?.length ?? 0}',
                        'Overdue',
                        color: PL.red,
                      ),
                      Stat(
                        '${byState[DueState.thisYear]?.length ?? 0}',
                        'Due this year',
                        color: PL.orange,
                      ),
                      Stat(
                        '${byState[DueState.soon]?.length ?? 0}',
                        'Due next year',
                        color: PL.yellow,
                      ),
                      Stat('${open.length}', 'Open budget lines'),
                    ],
                  ),
                ),
                ...section(DueState.overdue, 'Overdue'),
                ...section(DueState.thisYear, 'Due this year'),
                ...section(DueState.soon, 'Due next year'),
                ...section(DueState.unknown, 'Never logged'),
                if (open.isNotEmpty) ...[
                  SectionTitle('Open budget lines (${open.length})'),
                  for (final (c, l) in open)
                    ListTile(
                      onTap: () =>
                          openPage(context, BudgetEditor(car: c, budget: l.b)),
                      title: Text(l.b.item),
                      subtitle: Text(
                        [
                          if (cars.length > 1) c.title,
                          if (l.b.project.isNotEmpty) l.b.project,
                        ].join(' · '),
                      ),
                      trailing: Text(
                        '${amt(l.left, l.b.pb)} left',
                        style: const TextStyle(color: PL.yellow),
                      ),
                    ),
                ],
                if (nothing)
                  const Empty(
                    'Nothing planned yet. Import a workbook with a '
                    'Bakım_Planı or Bütçe sheet, or add maintenance jobs on '
                    'a car page.',
                  ),
              ],
            ),
    );
  }
}

class _DueTile extends StatelessWidget {
  final Car car;
  final Due due;
  final bool showCar;
  const _DueTile({required this.car, required this.due, required this.showCar});

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final m = due.item;
    final c = dueColor(due.state);
    return ListTile(
      onTap: () => openPage(context, MaintEditor(car: car, item: m)),
      onLongPress: () => openPage(context, CarPage(carId: car.id)),
      leading: Container(width: 4, height: 36, color: c),
      minLeadingWidth: 4,
      title: Text(m.item),
      subtitle: Text(
        [
          if (showCar) car.title,
          if (m.lastDone != null) 'last ${fmtDone(m.lastDone!)}',
          dueText(due),
        ].join(' · '),
        style: const TextStyle(fontSize: 12),
      ),
      trailing: IconButton(
        tooltip: 'Log as done',
        icon: const Icon(Icons.check_circle_outline),
        onPressed: () => logDone(context, st, car, m),
      ),
    );
  }
}
