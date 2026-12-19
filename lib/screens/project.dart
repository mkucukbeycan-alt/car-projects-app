// Restoration project (ADR-11, Phase 7b): the owner names the project and
// its milestones with an effort in days; progress is done effort ÷ total.
import 'package:material_ui/material_ui.dart';

import 'package:garage_money/garage_money.dart' show todayStr;

import '../models.dart';
import '../plan.dart';
import '../packages.dart';
import '../progress.dart';
import '../store.dart';
import '../sync.dart';
import '../theme.dart';
import '../widgets.dart';

String _days(double x) =>
    x == x.roundToDouble() ? x.toStringAsFixed(0) : x.toStringAsFixed(1);

class StartProjectPage extends StatefulWidget {
  final Car car;
  const StartProjectPage({super.key, required this.car});
  @override
  State<StartProjectPage> createState() => _StartProjectPageState();
}

class _StartProjectPageState extends State<StartProjectPage> {
  final name = TextEditingController();
  final lines = TextEditingController();
  bool busy = false;

  @override
  void dispose() {
    name.dispose();
    lines.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final ms = parseMilestones(lines.text);
    if (name.text.trim().isEmpty) return snack(context, 'Name the project.');
    setState(() => busy = true);
    final s = await StoreScope.of(context)
        .startProject(widget.car.id, name.text.trim(), ms);
    if (!mounted) return;
    setState(() => busy = false);
    if (s == SyncState.failed) return snack(context, 'Not saved. Try again.');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final ms = parseMilestones(lines.text);
    final total = ms.fold<double>(
      0,
      (a, m) => a + ((m.$2 ?? 0) > 0 ? m.$2! : 1),
    );
    return Scaffold(
      appBar: AppBar(title: Text('${widget.car.title}: new project')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'A project can be big or small: a restoration, an exterior '
            'recolour, an interior job you add when the chance comes. Each '
            'job counts by its days, so finished paint (90 days) with the trim '
            'still to fit reads over 99%. Jobs can be added later, put inside '
            'other jobs, or moved in with "Move jobs in here…".',
            style: TextStyle(color: PL.muted, fontSize: 12),
          ),
          tf(name, 'Project name', help: 'e.g. Restoration, Interior recolour'),
          TextField(
            controller: lines,
            minLines: 6,
            maxLines: 14,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Jobs, one per line, with days (optional)',
              helperText:
                  'e.g. Complete current V6 30 days · Wheel alignment 2 days',
              alignLabelWithHint: true,
            ),
          ),
          if (ms.isNotEmpty) ...[
            const SectionTitle('Preview'),
            for (final (t, d) in ms)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(t),
                trailing: Text(
                  d == null ? '1 day (not estimated)' : '${_days(d)} days',
                  style: TextStyle(color: d == null ? PL.yellow : PL.muted),
                ),
              ),
            Text(
              'Total ${_days(total)} days',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: busy ? null : _create,
            child: Text(
              ms.isEmpty ? 'Start the project' : 'Start with ${ms.length} jobs',
            ),
          ),
        ],
      ),
    );
  }
}

/// Restoration progress for the car, or null when no project is defined.
Widget? projectBar(
  List<WishItem> wishes, {
  double height = 5,
  double size = 13,
}) {
  final p = carProject(wishes);
  if (p == null) return null;
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(projectText(p), style: TextStyle(fontSize: size)),
      if (!p.completed && p.total > 0) ...[
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            value: p.frac,
            minHeight: height,
            color: PL.green,
            backgroundColor: PL.border,
          ),
        ),
      ],
    ],
  );
}

/// Maintenance status, its own indicator (ADR-11): overdue and due this
/// year from the maintenance plan. Never part of restoration progress.
String maintenanceText(Store st, Car car) {
  final today = todayStr();
  var over = 0, year = 0;
  for (final m in st.maintOf(car.id)) {
    final d = dueOf(m, today, carKm: car.km, jobs: st.jobsOf(car.id));
    if (d.state == DueState.overdue) over++;
    if (d.state == DueState.thisYear) year++;
  }
  if (st.maintOf(car.id).isEmpty) return 'Maintenance: no plan recorded';
  if (over + year == 0) return 'Maintenance: nothing due this year';
  return [
    'Maintenance:',
    if (over > 0) '$over overdue',
    if (over > 0 && year > 0) '·',
    if (year > 0) '$year due this year',
  ].join(' ');
}
