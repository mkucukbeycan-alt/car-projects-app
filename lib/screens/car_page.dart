// One car in five tabs: Overview, Parts, Photos, Log (plan, notebook, jobs,
// maintenance, wishlist) and Money (costs, budget).
import 'package:garage_money/garage_money.dart';
import 'package:material_ui/material_ui.dart';

import '../calc.dart';
import '../format.dart';
import '../logos.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'car_editor.dart';
import 'cost_editor.dart';
import 'import_page.dart';
import 'build_sheet.dart';
import 'jobs.dart';
import 'maint.dart';
import 'notebook.dart';
import 'overview.dart';
import 'photos_tab.dart';
import 'plan_page.dart';

class CarPage extends StatefulWidget {
  final String carId;
  final int initialTab; // 0 Overview … 3 Log, 4 Money
  final int initialLog; // To do, Notebook, Jobs, Maintenance, Wishlist
  final bool offCar; // Parts tab starts on the parts taken off
  const CarPage({
    super.key,
    required this.carId,
    this.initialTab = 0,
    this.initialLog = 0,
    this.offCar = false,
  });
  @override
  State<CarPage> createState() => _CarPageState();
}

/// The places inside a car page, by name rather than by tab number, so a
/// link always lands on the tab and sub-tab it says (audit S2-H1).
enum CarSection {
  overview(0),
  parts(1),
  photos(2),
  plan(3, log: 0),
  notebook(3, log: 1),
  jobs(3, log: 2),
  maintenance(3, log: 3),
  wishlist(3, log: 4),
  costs(4, money: 0),
  budget(4, money: 1);

  final int tab; // Overview, Parts, Photos, Log, Money
  final int? log; // Plan, Notebook, Jobs, Maintenance, Wishlist
  final int? money; // Costs, Budget
  const CarSection(this.tab, {this.log, this.money});
}

class _CarPageState extends State<CarPage> with SingleTickerProviderStateMixin {
  late final tabs = TabController(
    length: 5,
    vsync: this,
    initialIndex: widget.initialTab,
  )..addListener(() => setState(() {}));
  late int log =
      widget.initialLog; // Plan, Notebook, Jobs, Maintenance, Wishlist
  int money = 0; // Costs, Budget
  static const _logParts = [
    'Plan',
    'Notebook',
    'Jobs',
    'Maintenance',
    'Wishlist',
  ];

  /// Opens a place the overview links to, by name (audit S2-H1).
  void _open(CarSection to) => setState(() {
    if (to.log != null) log = to.log!;
    if (to.money != null) money = to.money!;
    tabs.animateTo(to.tab);
  });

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
  void dispose() {
    tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final car = st.car(widget.carId);
    if (car == null) {
      return const DeletedCarPage();
    }
    final m = st.money;
    final costs = st.costsOf(car.id);
    final budgets = st.budgetOf(car.id);
    final t = carTotals(car, costs, budgets, m);
    final projects = {...car.projects, ...costs.map((c) => c.project)}
      ..remove('');
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            if (Logos.forCar(car.logo, car.make.isEmpty ? car.name : car.make)
                case final b?) ...[
              LogoBadge(b, size: 30),
              const SizedBox(width: 10),
            ],
            Expanded(child: Text(car.title, overflow: TextOverflow.ellipsis)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Import Excel into this car',
            icon: const Icon(Icons.upload_file),
            onPressed: () => openPage(context, ImportPage(carId: car.id)),
          ),
          IconButton(
            tooltip: 'Edit car',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => openPage(context, CarEditor(car: car)),
          ),
        ],
        bottom: TabBar(
          controller: tabs,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: [
            const Tab(text: 'Overview'),
            Tab(
              text:
                  'Parts (${st.buildOf(car.id).where((b) => b.isPart).length})',
            ),
            Tab(text: 'Photos (${st.photosOf(car.id).length})'),
            const Tab(text: 'Log'),
            const Tab(text: 'Money'),
          ],
        ),
      ),
      floatingActionButton: _fab(context, car),
      body: TabBarView(
        controller: tabs,
        children: [
          CarOverview(car: car, totals: t, onOpen: _open),
          BuildTab(car: car, offOnly: widget.offCar),
          PhotosTab(car: car),
          _seg(
            [
              'To do',
              'Notebook (${st.notesOf(car.id).length})',
              'Work done (${st.jobsOf(car.id).length})',
              'Maintenance (${st.maintOf(car.id).length})',
              'Wishlist (${st.wishOf(car.id).where((w) => w.active).length})',
            ],
            log,
            (i) => log = i,
            switch (log) {
              1 => NotebookTab(car: car),
              2 => JobsTab(car: car),
              3 => MaintTab(car: car),
              4 => WishTab(car: car),
              _ => PlanTab(car: car),
            },
          ),
          _seg(
            ['Costs (${costs.length})', 'Budget (${budgets.length})'],
            money,
            (i) => money = i,
            money == 1
                ? Searchable(
                    key: const ValueKey('budget'),
                    hint: 'Search the budget',
                    builder: (q, _) =>
                        _budgetTab(context, car, costs, budgets, t, m, q),
                  )
                : Searchable(
                    key: const ValueKey('costs'),
                    hint: 'Search costs: item, shop, amount, date',
                    builder: (q, _) => _costsTab(
                      context,
                      car,
                      costs,
                      t,
                      projects.toList()..sort(),
                      m,
                      q,
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _fab(BuildContext context, Car car) {
    final (String label, IconData icon, VoidCallback go) = switch (tabs.index) {
      1 => (
        'Add part',
        Icons.add,
        () => openPage(context, BuildItemPage(car: car)),
      ),
      3 => switch (_logParts[log]) {
        'Notebook' => (
          'Add note',
          Icons.add,
          () => openPage(context, NoteEditor(car: car)),
        ),
        'Jobs' => (
          'Add work done',
          Icons.add,
          () => openPage(context, JobEditor(car: car)),
        ),
        'Maintenance' => (
          'Add maintenance item',
          Icons.add,
          () => openPage(context, MaintEditor(car: car)),
        ),
        _ => (
          'Add wish',
          Icons.add,
          () => openPage(context, WishEditor(car: car)),
        ),
      },
      4 =>
        money == 1
            ? (
                'Add budget line',
                Icons.add,
                () => openPage(context, BudgetEditor(car: car)),
              )
            : (
                'Add cost',
                Icons.add,
                () => openPage(
                  context,
                  CostEditor(car: car, preset: type, project: project),
                ),
              ),
      _ => ('Take photo', Icons.photo_camera, () => quickPhoto(context, car)),
    };
    return FloatingActionButton.extended(
      icon: Icon(icon),
      label: Text(label),
      onPressed: go,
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
        Stat(
          tl(t.all.tlWithInterest),
          'TL with ${nf(car.faiz * 100, 0)}% deposit interest',
          size: 20,
        ),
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
      onTap: () => openPage(context, CostEditor(car: car, cost: c)),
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
