// A car's private Finances (redesign stage 1): a summary with the asking
// price, then costs and budget. Owner only: nothing here is shared,
// presented or exported by default. Calculations are unchanged
// (garage_money, calc.dart); only where the screens sit changed.
//
// CarPage is kept as the old entry point: links that opened a car tab now
// open the same place in the vehicle page.
import 'package:garage_money/garage_money.dart';
import 'package:material_ui/material_ui.dart';

import '../calc.dart';
import '../format.dart';
import '../models.dart';
import '../plan.dart';
import '../shelf.dart';
import '../store.dart';
import '../theme.dart';
import '../typed_costs.dart';
import '../widgets.dart';
import 'car_report.dart';
import 'cost_editor.dart';
import 'vehicle.dart';

/// The old car page, by its tab numbers (Overview, Parts, Photos, Log,
/// Money; Log: To do, Notebook, Work done, Maintenance, Wishlist). Opens
/// the same place in [VehiclePage].
class CarPage extends StatelessWidget {
  final String carId;
  final int initialTab;
  final int initialLog;
  final bool offCar;
  const CarPage({
    super.key,
    required this.carId,
    this.initialTab = 0,
    this.initialLog = 0,
    this.offCar = false,
  });

  @override
  Widget build(BuildContext context) {
    final (s, sub) = switch (initialTab) {
      1 => (VSection.parts, offCar ? 1 : 0),
      2 => (VSection.photos, 0),
      3 => switch (initialLog) {
        1 => (VSection.investigations, 0),
        2 => (VSection.work, 2),
        3 => (VSection.maintenance, 0),
        4 => (VSection.work, 1),
        _ => (VSection.work, 0),
      },
      4 => (VSection.finances, 1),
      _ => (VSection.home, 0),
    };
    return VehiclePage(carId: carId, section: s, sub: sub);
  }
}

/// Finances of [car]: Report, Costs, Budget ([initial] picks one).
class CarMoney extends StatefulWidget {
  final Car car;
  final int initial;
  const CarMoney({super.key, required this.car, this.initial = 0});
  @override
  State<CarMoney> createState() => _CarMoneyState();
}

class _CarMoneyState extends State<CarMoney> {
  late int money = widget.initial; // Report, Costs, Budget
  double? margin; // while sliding; saved when the finger lifts

  Widget _seg(
    List<String> labels,
    int sel,
    ValueChanged<int> on,
    Widget body,
  ) => Column(
    children: [
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 2),
        child: Row(
          children: [
            for (var i = 0; i < labels.length; i++)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: Text(labels[i]),
                  selected: sel == i,
                  onSelected: (_) => setState(() => on(i)),
                ),
              ),
          ],
        ),
      ),
      Expanded(child: body),
    ],
  );
  CostType? type; // null = all
  String project = ''; // '' = all

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final car = st.car(widget.car.id) ?? widget.car;
    final m = st.money;
    final costs = st.costsOf(car.id);
    final budgets = st.budgetOf(car.id);
    // Parts of garage costs charged to this car by shelf uses (counted
    // here, left out of the garage totals).
    // Stage 3: shares of garage-cost parts fitted in this car's Work done.
    final charged = [
      ...chargedCostsOf(car.id, st.shelf, st.gcosts),
      ...garageJobCostsOf(car.id, st.jobsOf(car.id), st.gcosts),
      // Part costs moved to the garage when the car was sold.
      ...movedOutOf(car.id, st.gcosts, costs),
    ];
    // Amounts typed straight into Work done, not in the ledger.
    final typed = typedCostsOf(st.jobsOf(car.id), costs);
    final listed = [...costs, ...typed.counted]
      ..sort((a, b) => b.tarih.compareTo(a.tarih));
    final t = carTotals(car, [...listed, ...charged], budgets, m);
    final projects = {...car.projects, ...costs.map((c) => c.project)}
      ..remove('');
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: money == 0
          ? null
          : FloatingActionButton.extended(
              icon: const Icon(Icons.add),
              label: Text(money == 2 ? 'Add budget line' : 'Add cost'),
              onPressed: () => openPage(
                context,
                money == 2
                    ? BudgetEditor(car: car)
                    : CostEditor(car: car, preset: type, project: project),
              ),
            ),
      body: _seg(
        ['Report', 'Costs (${listed.length})', 'Budget (${budgets.length})'],
        money,
        (i) => money = i,
        switch (money) {
          2 => Searchable(
            key: const ValueKey('budget'),
            hint: 'Search the budget',
            builder: (q, _) =>
                _budgetTab(context, car, costs, budgets, t, m, q),
          ),
          1 => Searchable(
            key: const ValueKey('costs'),
            hint: 'Search costs: item, shop, amount, date',
            builder: (q, _) => _costsTab(
              context,
              car,
              listed,
              typed.same,
              t,
              projects.toList()..sort(),
              m,
              q,
            ),
          ),
          _ => _summary(context, st, car, t, m, listed, charged),
        },
      ),
    );
  }

  /// The report (car_report.dart), then the asking price with the margin
  /// slider.
  Widget _summary(
    BuildContext context,
    Store st,
    Car car,
    CarTotals t,
    Money m,
    List<Cost> costs,
    List<Cost> charged,
  ) {
    final cur = car.currency;
    final mg = margin ?? car.margin ?? .2;
    final priced = Car(car.id, {
      'currency': car.currency,
      'margin': mg,
      'faiz': car.faiz,
    });
    final b = t.budgetLeft;
    return ListView(
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        CarReportView(
          car: car,
          costs: [...costs, ...charged],
          budgetLeft: t.budgetLeft,
          openBudgets: t.openBudgets,
        ),
        if (t.badDates.isNotEmpty || t.badSaleDate) _header(car, t, m),
        if (charged.isNotEmpty) ...[
          const SectionTitle('Charged from the garage shelf'),
          for (final c in charged)
            ListTile(
              dense: true,
              title: Text(c.item),
              subtitle: Text('${c.type.label} · purchase of ${fmtD(c.tarih)}'),
              trailing: Text(amt(c.tutar, c.pb)),
            ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'Included in the totals above and left out of the garage costs. '
              'Change them on the shelf item.',
              style: TextStyle(color: PL.muted, fontSize: 12),
            ),
          ),
        ],
        // ---- asking price with margin ----
        SectionTitle(
          'Asking price',
          trailing: Text(
            'only you see this',
            style: const TextStyle(color: PL.muted, fontSize: 11),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text('Margin ${nf(mg * 100, 0)}%', style: PL.heading(18)),
                  Expanded(
                    child: Slider(
                      value: mg.clamp(0, 1),
                      min: 0,
                      max: 1,
                      divisions: 100,
                      label: '${nf(mg * 100, 0)}%',
                      onChanged: (v) => setState(() => margin = v),
                      onChangeEnd: (v) {
                        st.saveCar({
                          'margin': (v * 100).round() / 100,
                        }, id: car.id);
                      },
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 26,
                runSpacing: 10,
                children: [
                  Stat(
                    cm(askingPrice(priced, t), cur),
                    b > 0
                        ? 'Spent + open budget, +${nf(mg * 100, 0)}%'
                        : 'Spent +${nf(mg * 100, 0)}%',
                    color: PL.green,
                  ),
                  for (final p in t.byProject.keys)
                    Stat(
                      cm(askingPrice(priced, t, without: p), cur),
                      'Without $p',
                      size: 20,
                      color: PL.green,
                    ),
                  Stat(
                    tl(askingPriceTl(priced, t, m)),
                    'TL basis, with deposit interest',
                    size: 20,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              const Text(
                'Same rule as your sheet: (spent + what open budget lines still '
                'need) × (1 + margin). Open budget lines use today\'s rate.',
                style: TextStyle(color: PL.muted, fontSize: 12),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _header(Car car, CarTotals t, Money m) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
    child: Wrap(
      spacing: 26,
      runSpacing: 12,
      children: [
        Stat(
          cm(t.spent, car.currency),
          'Spent (${car.currency} at payment date)',
        ),
        Stat(
          car.currency == 'EUR' ? usd(t.all.usd) : eur(t.all.eur),
          car.currency == 'EUR' ? 'In USD' : 'In EUR',
          size: 20,
        ),
        Stat(tl(t.all.tlWithInterest), 'TL with deposit interest', size: 20),
        if (t.budgetLeft > 0)
          Stat(
            cm(t.projected, car.currency),
            'Projected with budget',
            size: 20,
            color: PL.yellow,
          ),
        if (t.undated > 0)
          Stat(
            '${t.undated}',
            'without date or rate',
            size: 20,
            color: PL.orange,
          ),
        if (t.badDates.isNotEmpty)
          Stat(
            '${t.badDates.length}',
            'invalid date, not in totals',
            size: 20,
            color: PL.red,
          ),
        if (t.badDates.isNotEmpty || t.badSaleDate)
          SizedBox(
            width: double.infinity,
            child: Text(
              [
                for (final c in t.badDates.take(5))
                  'Fix the date of "${c.item}": "${c.tarih}" is not a date.',
                if (t.badDates.length > 5)
                  '…and ${t.badDates.length - 5} more.',
                if (t.badSaleDate)
                  'The sale date "${car.saleTarih}" is not a date; deposit '
                      'interest runs to today.',
              ].join('\n'),
              style: const TextStyle(color: PL.red, fontSize: 12.5),
            ),
          ),
      ],
    ),
  );

  Widget _costsTab(
    BuildContext context,
    Car car,
    List<Cost> all,
    List<(Cost, Cost)> same,
    CarTotals t,
    List<String> projects,
    Money m,
    String q,
  ) {
    final list = all
        .where(
          (c) =>
              (type == null || c.type == type) &&
              (project.isEmpty || c.project == project) &&
              matchesQuery(q, [
                c.item,
                c.note,
                c.tarih,
                c.project,
                c.pb,
                '${c.tutar ?? ''}',
                c.type.label,
              ]),
        )
        .toList();
    final sum = Sum();
    for (final c in list) {
      sum.add(valueOf(c, car, m));
    }
    Widget chip(String label, bool sel, VoidCallback onTap, [Color? color]) =>
        Padding(
          padding: const EdgeInsets.only(right: 6),
          child: FilterChip(
            label: Text(label),
            selected: sel,
            selectedColor: (color ?? PL.red).withValues(alpha: .25),
            onSelected: (_) => onTap(),
          ),
        );
    return ListView(
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        _header(car, t, m),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: Row(
            children: [
              chip(
                'All',
                type == null && project.isEmpty,
                () => setState(() {
                  type = null;
                  project = '';
                }),
              ),
              for (final ty in CostType.values)
                chip(
                  '${ty.label} · ${cm(t.of(t.byType[ty]), car.currency)}',
                  type == ty,
                  () => setState(() => type = type == ty ? null : ty),
                  typeColor(ty),
                ),
              for (final p in projects)
                chip(
                  '$p · ${cm(t.of(t.byProject[p]), car.currency)}',
                  project == p,
                  () => setState(() => project = project == p ? '' : p),
                  PL.yellow,
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Text(
            '${list.length} cost(s) · ${cm(sum.inCur(car.currency), car.currency, 2)} · ${tl(sum.tlWithInterest)} with interest',
            style: const TextStyle(color: PL.muted, fontSize: 12),
          ),
        ),
        for (final c in list) _CostTile(car: car, cost: c, m: m),
        if (same.isNotEmpty && q.isEmpty) ...[
          const SectionTitle('Typed in Work done, already in Costs'),
          for (final (l, c) in same)
            ListTile(
              dense: true,
              title: Text(l.item),
              subtitle: Text(
                'Taken as the same payment as “${c.item}”, ${fmtD(c.tarih)}',
              ),
              trailing: Text(amt(l.tutar, l.pb)),
              onTap: () => openTypedCost(context, car, l),
            ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'Not added again: the same amount is in Costs within a week. '
              'If it was a separate payment, add it as a cost and link it to '
              'the line in Work done.',
              style: TextStyle(color: PL.muted, fontSize: 12),
            ),
          ),
        ],
        if (list.isEmpty)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: Text('No costs here yet.')),
          ),
      ],
    );
  }

  Widget _budgetTab(
    BuildContext context,
    Car car,
    List<Cost> costs,
    List<Budget> budgets,
    CarTotals t,
    Money m,
    String q,
  ) {
    final lines = [
      for (final b in budgets)
        if (matchesQuery(q, [b.item, b.who, b.note, '${b.tutar ?? ''}']))
          budgetLine(b, costs, m),
    ];
    final open = lines
        .where((l) => !l.b.cancelled && (l.b.tutar ?? 0) > 0)
        .toList();
    final unpriced = lines
        .where((l) => !l.b.cancelled && (l.b.tutar ?? 0) == 0)
        .toList();
    final cancelled = lines.where((l) => l.b.cancelled).toList();
    return ListView(
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
          child: Wrap(
            spacing: 26,
            runSpacing: 12,
            children: [
              Stat(
                cm(t.budgetLeft, car.currency),
                'Still to spend (today\'s rate)',
                color: PL.yellow,
              ),
              Stat(cm(t.projected, car.currency), 'Projected total', size: 20),
            ],
          ),
        ),
        if (open.isNotEmpty) const SectionTitle('Planned'),
        for (final l in open) _BudgetTile(car: car, line: l),
        if (unpriced.isNotEmpty) const SectionTitle('Ideas, not priced yet'),
        for (final l in unpriced) _BudgetTile(car: car, line: l),
        if (cancelled.isNotEmpty) const SectionTitle('Cancelled'),
        for (final l in cancelled) _BudgetTile(car: car, line: l),
        if (lines.isEmpty)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: Text('No budget lines yet.')),
          ),
      ],
    );
  }
}

class _CostTile extends StatelessWidget {
  final Car car;
  final Cost cost;
  final Money m;
  const _CostTile({required this.car, required this.cost, required this.m});

  @override
  Widget build(BuildContext context) {
    final c = cost;
    final v = valueOf(c, car, m);
    return InkWell(
      onTap: () => isTypedCostId(c.id)
          ? openTypedCost(context, car, c)
          : openPage(context, CostEditor(car: car, cost: c)),
      child: Container(
        padding: const EdgeInsets.fromLTRB(0, 8, 16, 8),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: PL.border)),
        ),
        child: Row(
          children: [
            Container(width: 4, height: 38, color: typeColor(c.type)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    c.item.isEmpty ? '(no description)' : c.item,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [
                      c.tarih.isEmpty ? 'no date' : fmtD(c.tarih),
                      c.type.label,
                      if (c.project.isNotEmpty) c.project,
                      if (isTypedCostId(c.id)) 'from Work done',
                    ].join(' · '),
                    style: const TextStyle(fontSize: 12, color: PL.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  amt(c.tutar, c.pb),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                if (c.pb != car.currency && v != null)
                  Text(
                    cm(car.currency == 'EUR' ? v.eur : v.usd, car.currency, 2),
                    style: const TextStyle(fontSize: 12, color: PL.muted),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _BudgetTile extends StatelessWidget {
  final Car car;
  final BudgetLine line;
  const _BudgetTile({required this.car, required this.line});

  @override
  Widget build(BuildContext context) {
    final b = line.b;
    final planned = b.tutar ?? 0;
    final frac = planned > 0 ? (line.spent / planned).clamp(0.0, 1.0) : 0.0;
    final color = line.over
        ? PL.orange
        : line.done
        ? PL.green
        : PL.yellow;
    return ListTile(
      onTap: () => openPage(context, BudgetEditor(car: car, budget: b)),
      title: Text(
        b.item,
        style: b.cancelled
            ? const TextStyle(
                decoration: TextDecoration.lineThrough,
                color: PL.muted,
              )
            : null,
      ),
      subtitle: b.cancelled || planned == 0
          ? Text(
              [
                if (b.cancelled && planned > 0) 'was ${amt(planned, b.pb)}',
                if (b.project.isNotEmpty) b.project,
              ].join(' · '),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 4),
                LinearProgressIndicator(
                  value: frac,
                  color: color,
                  backgroundColor: PL.border,
                ),
                const SizedBox(height: 4),
                Text(
                  b.agreed
                      ? [
                          'Agreed${b.who.isEmpty ? '' : ' with ${b.who}'}',
                          'paid ${amt(line.spent, b.pb)} of ${amt(planned, b.pb)}',
                          '${line.costs.length} payment${line.costs.length == 1 ? '' : 's'}',
                          if (b.steps.where((x) => !x.done).firstOrNull
                              case final n?)
                            'next: ${n.name}',
                        ].join(' · ')
                      : 'Spent ${amt(line.spent, b.pb)} of ${amt(planned, b.pb)}'
                            '${line.costs.isEmpty ? '' : ' · ${line.costs.length} linked'}'
                            '${b.project.isEmpty ? '' : ' · ${b.project}'}',
                  style: const TextStyle(fontSize: 12),
                ),
              ],
            ),
      trailing: b.cancelled || planned == 0
          ? null
          : Text(
              line.over
                  ? 'over ${amt(-line.left, b.pb)}'
                  : b.agreed && !line.done
                  ? 'owed ${amt(line.left, b.pb)}'
                  : amt(line.left, b.pb),
              style: TextStyle(color: color, fontWeight: FontWeight.w600),
            ),
    );
  }
}
