// How far a car's restoration has come: planned work done against all
// planned work (wishlist items and priced budget lines, counted once).
import 'package:garage_money/garage_money.dart';

import 'calc.dart';
import 'models.dart';
import 'systems.dart';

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
  'Engine' || 'Drivetrain' || 'Chassis' => 'Mechanical',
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

  final linked = <String>{};
  for (final w in wishes) {
    if (w.status == 'Dropped') continue;
    if (w.budget.isNotEmpty) linked.add(w.budget);
    add('${w.title} ${w.parts}', w.status == 'Done');
  }
  for (final b in budgets) {
    if (b.cancelled || (b.tutar ?? 0) <= 0 || linked.contains(b.id)) continue;
    add('${b.item} ${b.note}', budgetLine(b, costs, m).done);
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
  final withNo = build.where((b) => b.number.trim().isNotEmpty).length;
  final ba = <String, Set<String>>{};
  for (final p in photos) {
    if (p.role != 'Before' && p.role != 'After') continue;
    final sys = p.system.isNotEmpty
        ? p.system
        : build
                  .where((b) => p.items.contains(b.id))
                  .map((b) => b.system)
                  .firstOrNull ??
              '';
    if (sys.isEmpty) continue;
    ba.putIfAbsent(showcaseAreaOf(sys), () => {}).add(p.role);
  }
  return {
    'Parts photographed': Progress(
      build.where((b) => shown.contains(b.id)).length,
      build.length,
    ),
    'Part numbers recorded': Progress(withNo, build.length),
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
  'Engine' || 'Drivetrain' => 'Engine bay',
  'Interior' => 'Interior',
  _ => '',
};

/// Restoration progress of a car: the % set by hand, else its milestones,
/// else planned work done (wishlist and priced budget lines). Never the
/// number of parts documented or installed.
Progress restorationProgress(
  Car car,
  List<WishItem> wishes,
  List<Budget> budgets,
  List<Cost> costs,
  Money m,
) {
  if (car.progressManual != null) return Progress(car.progressManual!, 100);
  if (car.milestones.isNotEmpty) {
    return Progress(
      car.milestones.where((x) => x.done).length,
      car.milestones.length,
    );
  }
  return carProgress(wishes, budgets, costs, m);
}

/// Where the restoration % comes from, in words.
String progressBasis(Car car, Progress p) {
  if (car.progressManual != null) return 'set by hand';
  if (car.milestones.isNotEmpty) {
    return '${p.done} of ${p.total} milestones';
  }
  return '${p.done} of ${p.total} planned jobs done';
}

/// Outstanding actionable work: open wishlist items and open notes marked
/// as a task. Questions, diagnostics and missing information are not work.
int openWork(List<WishItem> wishes, List<NoteEntry> notes) =>
    wishes.where((w) => w.status == 'Open').length +
    notes.where((n) => n.open && n.task).length;

/// Missing or unverified information, kept apart from the work to do.
Map<String, int> missingInfo(
  Car car,
  List<BuildItem> build,
  List<NoteEntry> notes,
) => {
  'Parts not verified': build.where((b) => b.confidence != 'Confirmed').length,
  'Parts without a number': build.where((b) => b.number.trim().isEmpty).length,
  'Spec lines without factory value': car.spec
      .where((l) => l.factory.trim().isEmpty)
      .length,
  'Open questions': notes
      .where((n) => n.open && !n.task && n.kind == 'Question')
      .length,
};
