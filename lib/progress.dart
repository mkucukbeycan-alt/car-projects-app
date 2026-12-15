// How far a car's restoration has come: planned work done against all
// planned work (DEF-04, Phase 7). Only the statuses of planned work count:
// no money, no budget lines. Budget utilisation lives in the Budget tab and
// documentation completeness is its own indicator.
import 'package:garage_money/garage_money.dart';

import 'models.dart';
import 'packages.dart';
import 'systems.dart';

class Progress {
  final int done;
  final int total;
  const Progress(this.done, this.total);
  double get frac => total == 0 ? 0 : done / total;
  int get open => total - done;
}

Progress carProgress(
  List<WishItem> wishes, [
  // Kept for callers; budget lines no longer count (DEF-04).
  List<Budget> budgets = const [],
  List<Cost> costs = const [],
  Money? m,
]) {
  var done = 0, total = 0;
  for (final w in countable(wishes)) {
    total++;
    if (w.status == 'Done') done++;
  }
  return Progress(done, total);
}

/// Priced budget lines that no planned-work item points at: work the
/// budget knows about but progress does not. The reconciliation offers to
/// add each as planned work (your choice, one at a time).
List<Budget> pricedWithoutWork(List<WishItem> wishes, List<Budget> budgets) {
  final linked = {for (final w in wishes) w.budget}..remove('');
  return [
    for (final b in budgets)
      if (!b.cancelled && (b.tutar ?? 0) > 0 && !linked.contains(b.id)) b,
  ];
}

/// Budget lines that more than one active planned-work item points to.
/// Usually the same work recorded twice (e.g. an AI-record wish and one
/// added from the budget line). Listed for review; nothing is merged or
/// deleted automatically.
Map<String, List<WishItem>> sharedBudgetLines(List<WishItem> wishes) {
  final by = <String, List<WishItem>>{};
  for (final w in wishes) {
    if (w.budget.isEmpty || !w.active) continue;
    (by[w.budget] ??= []).add(w);
  }
  by.removeWhere((_, v) => v.length < 2);
  return by;
}

/// The five progress areas of a restoration.
const progressAreas = [
  'Mechanical',
  'Body & paint',
  'Interior',
  'Electrical',
  'Final assembly',
];

/// Which progress area a system's work counts toward.
String areaOfSystem(String system) => switch (system) {
  'Engine' || 'Transmission' || 'Driveline' || 'Chassis' => 'Mechanical',
  'Body & exterior' => 'Body & paint',
  'Interior' => 'Interior',
  'Electrical' => 'Electrical',
  _ => 'Final assembly',
};

/// Restoration progress per area: the same planned work as [carProgress],
/// each piece put in the area its text points to. Areas with nothing
/// planned are left out.
Map<String, Progress> areaProgress(
  List<WishItem> wishes,
  List<Budget> budgets,
  List<Cost> costs,
  Money m,
) {
  final done = <String, int>{}, total = <String, int>{};
  void add(String text, bool isDone) {
    final a = areaOfSystem(systemOf('', text));
    total[a] = (total[a] ?? 0) + 1;
    if (isDone) done[a] = (done[a] ?? 0) + 1;
  }

  for (final w in countable(wishes)) {
    add('${w.title} ${w.parts}', w.status == 'Done');
  }
  return {
    for (final a in progressAreas)
      if (total[a] != null) a: Progress(done[a] ?? 0, total[a]!),
  };
}

/// How well the car is documented, kept apart from how far the work is.
Map<String, Progress> documentation(
  List<BuildItem> build,
  List<CarPhoto> photos,
) {
  final shown = {for (final p in photos) ...p.items};
  final parts = build.where((b) => b.isPart).toList();
  final withNo = parts.where((b) => b.number.trim().isNotEmpty).length;
  final ba = <String, Set<String>>{};
  for (final p in photos) {
    final rs = p.allRoles.where((r) => r == 'Before' || r == 'After');
    if (rs.isEmpty) continue;
    final sys = p.system.isNotEmpty
        ? p.system
        : build
                  .where((b) => p.items.contains(b.id))
                  .map((b) => b.system)
                  .firstOrNull ??
              '';
    if (sys.isEmpty) continue;
    ba.putIfAbsent(showcaseAreaOf(sys), () => {}).addAll(rs);
  }
  return {
    'Parts photographed': Progress(
      parts.where((b) => shown.contains(b.id)).length,
      parts.length,
    ),
    'Part numbers recorded': Progress(withNo, parts.length),
    'Before & after': Progress(
      showcaseAreas.where((a) => (ba[a]?.length ?? 0) == 2).length,
      showcaseAreas.length,
    ),
  };
}

/// The areas of the before and after showcase.
const showcaseAreas = ['Exterior', 'Engine bay', 'Interior'];

/// The showcase area of a system, or '' when it has none.
String showcaseAreaOf(String system) => switch (system) {
  'Body & exterior' || 'Chassis' => 'Exterior',
  'Engine' || 'Transmission' => 'Engine bay',
  'Interior' => 'Interior',
  _ => '',
};

/// Restoration progress of a car: planned work done, by status only
/// (DEF-04). Never money, parts documented or parts installed.
Progress restorationProgress(
  Car car,
  List<WishItem> wishes,
  List<Budget> budgets,
  List<Cost> costs,
  Money m,
) => carProgress(wishes, budgets, costs, m);

/// What the percentage means, in words: "12 of 20 planned jobs completed
/// — 60%", or "No planned work recorded".
String progressText(Progress p) => p.total == 0
    ? 'No planned work recorded'
    : '${p.done} of ${p.total} planned jobs completed — '
          '${(p.frac * 100).round()}%';

/// The owner-defined restoration project, by effort (ADR-11).
String projectText(ProjectProgress p) {
  String d(double x) =>
      x == x.roundToDouble() ? x.toStringAsFixed(0) : x.toStringAsFixed(1);
  if (p.completed) return '${p.project.title}: completed';
  if (p.total == 0) return '${p.project.title}: no milestones yet';
  final pct = (p.frac * 100).floor();
  return '${p.project.title}: ${d(p.done)} of ${d(p.total)} days done — $pct%';
}

/// Interim (UAT 7 Dec): what the cars show instead of a percentage until
/// progress is measured against a defined project scope (ADR-11). Counts
/// active planned-work items only; Done, Dropped and the Work done history
/// are not outstanding work.
String outstandingText(List<WishItem> wishes) {
  var must = 0, better = 0, nice = 0, going = 0;
  for (final w in countable(wishes)) {
    if (!w.active) continue;
    if (w.status == 'In progress') going++;
    switch (w.need) {
      case 'must':
        must++;
      case 'better':
        better++;
      default:
        nice++;
    }
  }
  if (must + better + nice == 0) return 'No outstanding work recorded';
  return [
    '$must must do',
    if (better > 0) '$better better to do',
    if (nice > 0) '$nice on the wishlist',
    if (going > 0) '$going in progress',
  ].join(' · ');
}

/// Outstanding actionable work: open and planned wishlist items and open
/// notes marked as a task. Questions, diagnostics and missing information
/// are not work.
int openWork(List<WishItem> wishes, List<NoteEntry> notes) =>
    countable(wishes).where((w) => w.active).length +
    notes.where((n) => n.open && n.task).length;

/// Missing or unverified information, kept apart from the work to do.
Map<String, int> missingInfo(
  Car car,
  List<BuildItem> build,
  List<NoteEntry> notes,
) => {
  'Parts not verified': build.where((b) => b.confidence != 'Confirmed').length,
  'Parts without a number': build
      .where((b) => b.isPart && b.number.trim().isEmpty)
      .length,
  'Spec lines without factory value': car.spec
      .where((l) => l.factory.trim().isEmpty)
      .length,
  'Open questions': notes
      .where((n) => n.open && !n.task && n.kind == 'Question')
      .length,
};
