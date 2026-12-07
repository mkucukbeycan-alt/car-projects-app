// A car's Plan tab: what needs doing on that car. Maintenance that is
// overdue or coming up, must-do wishlist items, items never logged, and
// budget lines still open.
import 'package:garage_money/garage_money.dart';
import 'package:material_ui/material_ui.dart';

import '../calc.dart';
import '../format.dart';
import '../models.dart';
import '../packages.dart';
import '../plan.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'cost_editor.dart';
import 'maint.dart';
import 'notebook.dart' show WishEditor, childOfKnown;

class PlanTab extends StatelessWidget {
  final Car car;
  const PlanTab({super.key, required this.car});

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final m = st.money;
    final today = todayStr();
    final c = car;

    final byState = <DueState, List<Due>>{};
    for (final i in st.maintOf(c.id)) {
      final d = dueOf(i, today, carKm: c.km, jobs: st.jobsOf(c.id));
      byState.putIfAbsent(d.state, () => []).add(d);
    }
    for (final l in byState.values) {
      l.sort((a, b) => (a.year ?? 9999).compareTo(b.year ?? 9999));
    }

    final costs = st.costsOf(c.id);
    final wishes = st.wishOf(c.id);
    // A budget line that planned work points at is shown on that work, not
    // as a task of its own (UAT-JOB-01).
    final linked = {
      for (final w in wishes)
        if (w.active) w.budget,
    }..remove('');
    final lines = <String, BudgetLine>{
      for (final b in st.budgetOf(c.id))
        if (!b.cancelled) b.id: budgetLine(b, costs, m),
    };
    final open = <BudgetLine>[
      for (final l in lines.values)
        if (l.left > 0.005 && !linked.contains(l.b.id)) l,
    ];
    final kids = childrenOf(wishes);
    bool isMust(WishItem w) => w.must && w.active;
    // Packages show with their open must-do tasks under them; a must-do task
    // whose package is not itself listed shows on its own.
    bool underActive(WishItem w) =>
        childOfKnown(w, wishes) &&
        wishes.any((p) => p.id == w.parent && p.active);
    final must = [
      for (final w in wishes)
        if (!w.merged &&
            !underActive(w) &&
            (isMust(w) || (w.active && (kids[w.id]?.any(isMust) ?? false))))
          w,
    ];
    final mustCount = wishes
        .where((w) => isMust(w) && !(kids[w.id]?.isNotEmpty ?? false))
        .length;
    String? left(WishItem w) {
      final l = lines[w.budget];
      if (l == null || l.left <= 0.005) return null;
      return '${amt(l.left, l.b.pb)} ${l.b.agreed ? 'owed' : 'left'}';
    }

    List<Widget> section(DueState s, String title) {
      final l = byState[s] ?? const [];
      if (l.isEmpty) return const [];
      return [
        SectionTitle('$title (${l.length})'),
        for (final d in l) _DueTile(car: c, due: d),
      ];
    }

    final nothing = byState.isEmpty && open.isEmpty && must.isEmpty;
    return ListView(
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
              Stat('$mustCount', 'Must do', color: PL.yellow),
              Stat('${open.length}', 'Open budget lines'),
            ],
          ),
        ),
        ...section(DueState.overdue, 'Overdue'),
        ...section(DueState.thisYear, 'Due this year'),
        if (must.isNotEmpty) ...[
          SectionTitle('Must do ($mustCount)'),
          for (final w in must)
            if (kids[w.id]?.isNotEmpty ?? false)
              ExpansionTile(
                leading: const Icon(
                  Icons.folder_open_outlined,
                  color: PL.yellow,
                ),
                title: Text(w.title),
                subtitle: Text(
                  [
                    '${kids[w.id]!.where((k) => k.status == 'Done').length} '
                        'of ${kids[w.id]!.length} tasks done',
                    ?left(w),
                  ].join(' · '),
                  style: const TextStyle(fontSize: 12),
                ),
                childrenPadding: const EdgeInsets.only(left: 24),
                children: [
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.edit_outlined, size: 18),
                    title: const Text('Open the package'),
                    onTap: () => openPage(context, WishEditor(car: c, item: w)),
                  ),
                  for (final k in kids[w.id]!)
                    if (k.active) _mustTile(context, c, k, left(k)),
                ],
              )
            else
              _mustTile(context, c, w, left(w)),
        ],
        ...section(DueState.soon, 'Due next year'),
        ...section(DueState.unknown, 'Never logged'),
        if (open.isNotEmpty) ...[
          SectionTitle('Open budget lines (${open.length})'),
          for (final l in open)
            ListTile(
              onTap: () => openPage(context, BudgetEditor(car: c, budget: l.b)),
              title: Text(l.b.item),
              subtitle: l.b.project.isEmpty ? null : Text(l.b.project),
              trailing: Text(
                '${amt(l.left, l.b.pb)} ${l.b.agreed ? 'owed' : 'left'}',
                style: const TextStyle(color: PL.yellow),
              ),
            ),
        ],
        if (nothing)
          const Empty(
            'Nothing planned for this car yet. Import a workbook with a '
            'Bakım_Planı or Bütçe sheet, add maintenance jobs, or add must-do '
            'items to the wishlist.',
          ),
      ],
    );
  }
}

Widget _mustTile(BuildContext context, Car c, WishItem w, String? left) =>
    ListTile(
      onTap: () => openPage(context, WishEditor(car: c, item: w)),
      leading: Container(width: 4, height: 36, color: PL.yellow),
      minLeadingWidth: 4,
      title: Text(w.title),
      subtitle: w.why.isEmpty && left == null
          ? null
          : Text(
              [if (w.why.isNotEmpty) w.why, ?left].join('\n'),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12),
            ),
    );

class _DueTile extends StatelessWidget {
  final Car car;
  final Due due;
  const _DueTile({required this.car, required this.due});

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final m = due.item;
    final c = dueColor(due.state);
    return ListTile(
      onTap: () => openPage(context, MaintEditor(car: car, item: m)),
      leading: Container(width: 4, height: 36, color: c),
      minLeadingWidth: 4,
      title: Text(m.item),
      subtitle: Text(
        [
          if (due.last.isNotEmpty) 'last ${fmtDone(due.last)}',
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
