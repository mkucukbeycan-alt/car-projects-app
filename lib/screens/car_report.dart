// The car's cost report (owner 2026-12-16): Finances > Report. The car
// and the total paid first, then what was spent on it since, by type,
// year and month, and a list per Work done. Read only.
import 'package:material_ui/material_ui.dart';

import '../deposit.dart' show depositLabel;
import '../format.dart';
import '../models.dart';
import '../shelf.dart' show garageCostsAsCosts;
import '../report.dart';
import '../store.dart';
import '../systems.dart' show systemIcons;
import '../theme.dart';
import '../widgets.dart';
import 'cost_editor.dart';
import 'jobs.dart' show JobEditor;

const _maintColor = PL.blue;
const _restoColor = PL.red;
const _short = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// Period chips: All time, each year (newest first), Last 12 months.
Widget periodChips(
  List<String> years,
  ReportPeriod sel,
  ValueChanged<ReportPeriod> on,
) {
  final opts = [
    const ReportPeriod.all(),
    for (final y in years) ReportPeriod.year(y),
    const ReportPeriod.last12(),
  ];
  return SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
    child: Row(
      children: [
        for (final p in opts)
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: ChoiceChip(
              label: Text(p.label),
              selected: p == sel,
              onSelected: (_) => on(p),
            ),
          ),
      ],
    ),
  );
}

/// The report at the top of a car's Finances.
class CarReportView extends StatefulWidget {
  final Car car;

  /// The car's costs plus garage costs charged to it.
  final List<Cost> costs;
  final double budgetLeft;
  final int openBudgets;
  const CarReportView({
    super.key,
    required this.car,
    required this.costs,
    required this.budgetLeft,
    required this.openBudgets,
  });
  @override
  State<CarReportView> createState() => _CarReportViewState();
}

class _CarReportViewState extends State<CarReportView> {
  ReportPeriod period = const ReportPeriod.all();

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final car = widget.car;
    final cur = car.currency;
    final m = st.money;
    final jobs = st.jobsOf(car.id);
    final r = carReport(car, widget.costs, m, period);
    final years = reportYears(widget.costs, jobs);
    final jobCount = jobRows(car, jobs, widget.costs, m, period).length;
    final showCar = r.car.n > 0;
    final sinceLabel = period.isAll
        ? 'Spent on it since buying · $cur at each payment date'
        : 'Spent in ${period.label.toLowerCase() == 'last 12 months' ? 'the last 12 months' : period.label} · $cur at each payment date';
    final other = cur == 'EUR' ? usd(r.since.usd) : eur(r.since.eur);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        periodChips(years, period, (p) => setState(() => period = p)),
        Container(
          key: const ValueKey('report-hero'),
          margin: const EdgeInsets.symmetric(horizontal: 16),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: PL.surface2,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: PL.surface),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (showCar) ...[
                Wrap(
                  spacing: 24,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.end,
                  children: [
                    Stat(
                      cm(r.carValue, cur),
                      r.bought.isEmpty
                          ? 'Car'
                          : 'Car, bought ${fmtD(r.bought)}',
                      size: 26,
                      color: PL.purple,
                    ),
                    Stat(
                      cm(r.total, cur),
                      period.isAll ? 'Total paid so far' : 'Total paid',
                      size: 38,
                    ),
                  ],
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Divider(height: 1, color: PL.surface),
                ),
              ],
              Stat(cm(r.sinceValue, cur), sinceLabel, size: showCar ? 24 : 38),
              const SizedBox(height: 4),
              Text(
                'In ${cur == 'EUR' ? 'USD' : 'EUR'} $other',
                style: const TextStyle(color: PL.muted, fontSize: 11.5),
              ),
              if (r.sinceValue > 0) ...[const SizedBox(height: 12), _split(r)],
              if (r.paid.n > 0) ...[
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Divider(height: 1, color: PL.surface),
                ),
                Text(
                  key: const ValueKey('report-deposit'),
                  [
                    'Had the money stayed in a deposit: ',
                    if (r.paid.interestIn(cur) > 0)
                      '${cm(r.of(r.paid) + r.paid.interestIn(cur), cur)} '
                          'in a $cur deposit · ',
                    '${tl(r.paid.tlWithInterest)} in a TL deposit',
                  ].join(),
                  style: const TextStyle(fontSize: 12.5, color: PL.metal),
                ),
                const SizedBox(height: 2),
                Text(
                  depositLabel(st.deposit, car.faiz),
                  style: const TextStyle(color: PL.muted, fontSize: 11),
                ),
              ],
            ],
          ),
        ),
        if (r.undated > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              '${r.undated} cost${r.undated == 1 ? '' : 's'} without a valid '
              'date or rate are not in these figures (see Costs).',
              style: const TextStyle(color: PL.orange, fontSize: 12),
            ),
          ),
        if (r.byYear.length > 1 || (r.byYear.isNotEmpty && period.isAll)) ...[
          const SectionTitle('By year'),
          _years(r),
        ],
        if (r.byMonth.isNotEmpty) ...[
          SectionTitle('${r.monthsYear} by month'),
          _months(r),
        ],
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Row(
            children: [
              Expanded(
                child: _tile(
                  r.maintPerYear == null ? '–' : '≈ ${cm(r.maintPerYear, cur)}',
                  r.bought.isEmpty
                      ? 'Maintenance a year'
                      : 'Maintenance a year since ${fmtMonth(r.bought.substring(0, 7))}',
                  _maintColor,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _tile(
                  cm(widget.budgetLeft, cur),
                  widget.openBudgets == 0
                      ? 'Nothing planned in the budget'
                      : 'Still planned in ${widget.openBudgets} budget '
                            'line${widget.openBudgets == 1 ? '' : 's'}',
                  PL.yellow,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        ListTile(
          key: const ValueKey('report-jobs'),
          title: const Text('Per Work done'),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$jobCount job${jobCount == 1 ? '' : 's'}',
                style: const TextStyle(color: PL.muted, fontSize: 13),
              ),
              const Icon(Icons.chevron_right, color: PL.muted),
            ],
          ),
          onTap: () =>
              openPage(context, CarJobsReport(car: car, initial: period)),
        ),
        const Divider(height: 1, indent: 16, endIndent: 16),
        ListTile(
          key: const ValueKey('report-systems'),
          title: const Text('Where it went, by system'),
          trailing: const Icon(Icons.chevron_right, color: PL.muted),
          onTap: () => openPage(
            context,
            CarSystemsReport(car: car, costs: widget.costs, initial: period),
          ),
        ),
        const Divider(height: 1, indent: 16, endIndent: 16),
      ],
    );
  }

  Widget _split(CarReport r) {
    final mt = r.of(r.maint), rs = r.of(r.resto);
    final tot = mt + rs;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(7),
          child: SizedBox(
            height: 14,
            child: Row(
              children: [
                if (mt > 0)
                  Expanded(
                    flex: (mt / tot * 1000).round().clamp(1, 1000),
                    child: Container(color: _maintColor),
                  ),
                if (rs > 0)
                  Expanded(
                    flex: (rs / tot * 1000).round().clamp(1, 1000),
                    child: Container(color: _restoColor),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 16,
          runSpacing: 4,
          children: [
            _legend(_maintColor, 'Maintenance', cm(mt, r.currency)),
            _legend(_restoColor, 'Restoration & upgrade', cm(rs, r.currency)),
          ],
        ),
      ],
    );
  }

  Widget _legend(Color c, String label, String value) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 9,
        height: 9,
        decoration: BoxDecoration(color: c, shape: BoxShape.circle),
      ),
      const SizedBox(width: 6),
      Flexible(
        child: Text.rich(
          TextSpan(
            text: '$label ',
            children: [
              TextSpan(
                text: value,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          style: const TextStyle(fontSize: 13),
        ),
      ),
    ],
  );

  Widget _years(CarReport r) {
    final ys = r.byYear.keys.toList()..sort((a, b) => b.compareTo(a));
    double tot(String y) => r.of(r.byYear[y]!.$1) + r.of(r.byYear[y]!.$2);
    final max = ys.map(tot).fold(0.0, (a, b) => a > b ? a : b);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          for (final y in ys)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  SizedBox(
                    width: 42,
                    child: Text(
                      y,
                      style: const TextStyle(color: PL.muted, fontSize: 13),
                    ),
                  ),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (_, c) {
                        final w = c.maxWidth;
                        final mt = r.of(r.byYear[y]!.$1);
                        final rs = r.of(r.byYear[y]!.$2);
                        return Row(
                          children: [
                            Container(
                              width: max == 0 ? 0 : w * mt / max,
                              height: 18,
                              color: _maintColor,
                            ),
                            Container(
                              width: max == 0 ? 0 : w * rs / max,
                              height: 18,
                              color: _restoColor,
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                  SizedBox(
                    width: 76,
                    child: Text(
                      cm(tot(y), r.currency),
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _months(CarReport r) {
    final vals = [
      for (var i = 1; i <= 12; i++)
        r.byMonth['${r.monthsYear}-${i.toString().padLeft(2, '0')}'] == null
            ? 0.0
            : r.of(
                r.byMonth['${r.monthsYear}-${i.toString().padLeft(2, '0')}']!,
              ),
    ];
    final max = vals.fold(0.0, (a, b) => a > b ? a : b);
    String short(double v) => v >= 1000 ? '${nf(v / 1000, 1)}k' : nf(v);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      child: SizedBox(
        height: 130,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < 12; i++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (vals[i] > 0)
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            short(vals[i]),
                            style: const TextStyle(
                              fontSize: 9.5,
                              color: PL.metal,
                            ),
                          ),
                        ),
                      const SizedBox(height: 2),
                      Container(
                        height: max == 0 ? 0 : 76 * vals[i] / max,
                        color: PL.green,
                      ),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          _short[i],
                          style: const TextStyle(fontSize: 10, color: PL.muted),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _tile(String value, String label, Color color) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: PL.surface2,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: PL.surface),
    ),
    child: Stat(value, label, size: 22, color: color),
  );
}

/// Work done of a car with their totals, for a period, and what is not
/// in any Work done yet.
class CarJobsReport extends StatefulWidget {
  final Car car;
  final ReportPeriod initial;
  const CarJobsReport({
    super.key,
    required this.car,
    this.initial = const ReportPeriod.all(),
  });
  @override
  State<CarJobsReport> createState() => _CarJobsReportState();
}

class _CarJobsReportState extends State<CarJobsReport> {
  late ReportPeriod period = widget.initial;
  bool biggest = false;
  bool showRest = false;

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final car = st.car(widget.car.id) ?? widget.car;
    final cur = car.currency;
    final m = st.money;
    final jobs = st.jobsOf(car.id);
    final ledger = st.costsOf(car.id);
    final costs = [...ledger, ...garageCostsAsCosts(st.gcosts)];
    final rows = jobRows(car, jobs, costs, m, period);
    if (biggest) rows.sort((a, b) => b.total.compareTo(a.total));
    final sum = rows.fold(0.0, (a, b) => a + b.total);
    final (restTotal, rest) = notInWorkDone(car, jobs, ledger, m, period);
    return Scaffold(
      appBar: AppBar(title: Text('Per Work done · ${car.name}')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          const SizedBox(height: 6),
          periodChips(
            reportYears(costs, jobs),
            period,
            (p) => setState(() => period = p),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Wrap(
              children: [
                for (final (b, label) in [
                  (false, 'Newest first'),
                  (true, 'Biggest first'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(label),
                      selected: biggest == b,
                      onSelected: (_) => setState(() => biggest = b),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Stat(
              cm(sum, cur),
              '${rows.length} Work done record${rows.length == 1 ? '' : 's'}'
              ' · ${period.label}',
              size: 32,
            ),
          ),
          for (final r in rows)
            InkWell(
              onTap: () => openPage(context, JobEditor(car: car, job: r.job)),
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: PL.surface)),
                ),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        width: 4,
                        decoration: BoxDecoration(
                          color: typeColor(r.job.type),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              r.job.title.isEmpty ? '(no title)' : r.job.title,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              [
                                r.job.tarih.isEmpty
                                    ? 'Date not known'
                                    : fmtD(r.job.tarih),
                                r.job.type.label,
                                '${r.job.lines.length} line'
                                    '${r.job.lines.length == 1 ? '' : 's'}',
                              ].join(' · '),
                              style: const TextStyle(
                                color: PL.muted,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        cm(r.total, cur),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (rows.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'No Work done in this period.',
                style: TextStyle(color: PL.muted),
              ),
            ),
          if (rest.isNotEmpty)
            Card(
              key: const ValueKey('report-rest'),
              margin: const EdgeInsets.fromLTRB(16, 14, 16, 0),
              child: Column(
                children: [
                  ListTile(
                    title: const Text('Not in any Work done yet'),
                    subtitle: Text(
                      '${rest.length} cost${rest.length == 1 ? '' : 's'}: '
                      'small buys, tools, care products, or bills shared out '
                      'by typed lines. Fine to leave.',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          cm(restTotal, cur),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        Icon(showRest ? Icons.expand_less : Icons.expand_more),
                      ],
                    ),
                    onTap: () => setState(() => showRest = !showRest),
                  ),
                  if (showRest)
                    for (final (c, left) in rest)
                      ListTile(
                        dense: true,
                        title: Text(c.item.isEmpty ? '(no name)' : c.item),
                        subtitle: Text(
                          '${fmtD(c.tarih)} · ${c.type.label}'
                          '${left < (c.tutar ?? 0) - 0.005 ? ' · rest not in a job' : ''}',
                        ),
                        trailing: Text(amt(left, c.pb)),
                        onTap: () =>
                            openPage(context, CostEditor(car: car, cost: c)),
                      ),
                ],
              ),
            ),
          const Padding(
            padding: EdgeInsets.fromLTRB(18, 14, 18, 0),
            child: Text(
              'Totals as in Work done: linked costs at their payment dates, '
              'typed lines at the job date. Tap a job to open it.',
              style: TextStyle(color: PL.muted, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}

/// Spending by system (step 2): from the Work done each cost is in and
/// the parts it fitted; anything else waits in Not sorted.
class CarSystemsReport extends StatefulWidget {
  final Car car;

  /// The car's costs plus garage costs charged to it (as on the report).
  final List<Cost> costs;
  final ReportPeriod initial;
  const CarSystemsReport({
    super.key,
    required this.car,
    required this.costs,
    this.initial = const ReportPeriod.all(),
  });
  @override
  State<CarSystemsReport> createState() => _CarSystemsReportState();
}

class _CarSystemsReportState extends State<CarSystemsReport> {
  late ReportPeriod period = widget.initial;
  CostType? type;
  String open = '';
  bool showAllOpen = false;

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final car = st.car(widget.car.id) ?? widget.car;
    final cur = car.currency;
    final m = st.money;
    final jobs = st.jobsOf(car.id);
    final sysOf = costSystems(
      car,
      widget.costs,
      jobs,
      st.buildOf(car.id),
      st.items,
    );
    final r = systemsReport(car, widget.costs, sysOf, m, period, type: type);
    final rows = r.bySystem.keys.toList()
      ..sort((a, b) => r.sum(r.bySystem[b]!).compareTo(r.sum(r.bySystem[a]!)));
    final restTotal = r.sum(r.notSorted);
    Widget costLine(SystemCost x) => ListTile(
      dense: true,
      contentPadding: const EdgeInsets.only(left: 28, right: 16),
      title: Text(x.cost.item.isEmpty ? '(no name)' : x.cost.item),
      subtitle: Text(
        '${fmtD(x.cost.tarih)}'
        '${x.fraction < .995 ? ' · ${nf(x.fraction * 100)}% of ${amt(x.cost.tutar, x.cost.pb)}' : ''}',
      ),
      trailing: Text(cm(x.value, cur)),
      onTap: x.cost.id.contains(':')
          ? null
          : () => openPage(context, CostEditor(car: car, cost: x.cost)),
    );
    return Scaffold(
      appBar: AppBar(title: Text('By system · ${car.name}')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          const SizedBox(height: 6),
          periodChips(
            reportYears(widget.costs, jobs),
            period,
            (p) => setState(() => period = p),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Wrap(
              children: [
                for (final (t, label) in [
                  (null, 'Both'),
                  (CostType.maintenance, 'Maintenance'),
                  (CostType.restoration, 'Restoration'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(label),
                      selected: type == t,
                      onSelected: (_) => setState(() => type = t),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Stat(
              cm(r.total, cur),
              '${period.label} · ${rows.length} system'
              '${rows.length == 1 ? '' : 's'}',
              size: 32,
            ),
          ),
          for (final s in rows) ...[
            InkWell(
              key: ValueKey('system-$s'),
              onTap: () => setState(() {
                open = open == s ? '' : s;
                showAllOpen = false;
              }),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(systemIcons[s], size: 18, color: PL.metal),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            s,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        Text(
                          '${nf(r.total == 0 ? 0 : r.sum(r.bySystem[s]!) / r.total * 100)}%  ',
                          style: const TextStyle(color: PL.muted, fontSize: 12),
                        ),
                        Text(
                          cm(r.sum(r.bySystem[s]!), cur),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        Icon(
                          open == s ? Icons.expand_less : Icons.expand_more,
                          color: PL.muted,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: r.total == 0
                            ? 0
                            : r.sum(r.bySystem[s]!) / r.total,
                        minHeight: 8,
                        color: PL.green,
                        backgroundColor: PL.surface,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (open == s) ...[
              for (final x in r.bySystem[s]!.take(showAllOpen ? 999 : 5))
                costLine(x),
              if (!showAllOpen && r.bySystem[s]!.length > 5)
                TextButton(
                  onPressed: () => setState(() => showAllOpen = true),
                  child: Text('${r.bySystem[s]!.length - 5} more'),
                ),
            ],
            const Divider(height: 1, indent: 16, endIndent: 16),
          ],
          if (r.notSorted.isNotEmpty)
            Card(
              key: const ValueKey('systems-not-sorted'),
              margin: const EdgeInsets.fromLTRB(16, 14, 16, 0),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: const BorderSide(color: PL.yellow),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ListTile(
                    title: const Text(
                      'Not sorted yet',
                      style: TextStyle(color: PL.yellow),
                    ),
                    subtitle: Text(
                      '${r.notSorted.length} cost'
                      '${r.notSorted.length == 1 ? '' : 's'} not in a Work '
                      'done with fitted parts. Fine to leave; to sort one, '
                      'put it in a Work done and record the parts it fitted.',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          cm(restTotal, cur),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        Icon(
                          open == '-' ? Icons.expand_less : Icons.expand_more,
                        ),
                      ],
                    ),
                    onTap: () => setState(() => open = open == '-' ? '' : '-'),
                  ),
                  if (open == '-')
                    for (final x in r.notSorted) costLine(x),
                ],
              ),
            ),
          const Padding(
            padding: EdgeInsets.fromLTRB(18, 14, 18, 0),
            child: Text(
              'A cost takes the system of the parts it bought that are fitted '
              'on the car, else of the parts fitted or taken off in the Work '
              'done it belongs to (shared equally when there are several). '
              'Nothing extra to fill in when you buy.',
              style: TextStyle(color: PL.muted, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}
