// The vehicle Home dashboard (redesign stage 1, board 2026-12-08): a set of
// blocks, each with a relevance rule over records the Store already holds.
// A block with nothing to say is left out, so a daily driver stays calm and
// a restoration car shows its project, investigations and work.
//
// Presentation only: nothing here reads Firestore or writes anything, and
// no field is added to any record. Pins are left for a later stage (they
// would need a field on the car). Costs never appear here.

import 'format.dart' show fmtD;
import 'inventory.dart';
import 'models.dart';
import 'packages.dart';
import 'plan.dart';
import 'readiness.dart' show staleLinksOf;
import 'reconcile.dart';
import 'timing.dart';

enum BlockKind {
  attention('Needs attention'),
  project('Restoration project'),
  mustDo('Must do'),
  better('Better to do'),
  review('To review on this car'),
  maintenance('Maintenance'),
  investigations('Under investigation'),
  papers('Papers'),
  wishlist('Wishlist'),
  recent('Recent');

  final String title;
  const BlockKind(this.title);

  /// Left column (what to do) or right column (context) on a desktop.
  bool get right => index >= BlockKind.investigations.index;
}

/// What a dashboard line opens.
enum LineTarget { wish, note, maint, doc, job, photo, review, none }

class DashLine {
  final String title;
  final String sub;
  final LineTarget target;
  final String id; // record id (review: the ReviewKind name)
  final bool urgent;
  const DashLine(
    this.title,
    this.sub, {
    this.target = LineTarget.none,
    this.id = '',
    this.urgent = false,
  });
}

class DashBlock {
  final BlockKind kind;
  final String summary; // one line in words, '' for none
  final List<DashLine> lines;
  final int more; // lines not shown
  final ProjectProgress? project;
  const DashBlock(
    this.kind, {
    this.summary = '',
    this.lines = const [],
    this.more = 0,
    this.project,
  });
}

enum QuickAction { photo, note, question, workDone, document }

class CarDashboard {
  final List<DashBlock> blocks;
  final List<QuickAction> actions;

  /// The car's state in words: its condition and what is next, e.g.
  /// "Under restoration · next: Ignition system" (no counts).
  final String status;
  const CarDashboard(this.blocks, this.actions, [this.status = '']);
  List<DashBlock> get left => [
    for (final b in blocks)
      if (!b.kind.right) b,
  ];
  List<DashBlock> get right => [
    for (final b in blocks)
      if (b.kind.right) b,
  ];
}

/// Days ahead in which a paper's renewal needs attention.
const attentionDays = 60;

List<DashLine> _cap(List<DashLine> all, int n) => all.take(n).toList();

/// The dashboard of [car] from its records. Pure: same inputs, same result.
CarDashboard dashboardFor({
  required Car car,
  required List<WishItem> wishes,
  required List<NoteEntry> notes,
  required List<MaintItem> maint,
  required List<Job> jobs,
  required List<CarDoc> docs,
  required List<CarPhoto> photos,
  required List<Cost> costs,
  required List<Budget> budgets,
  required List<Item> items,
  required DateTime today,
}) {
  final todayS = _ymd(today);
  final blocks = <DashBlock>[];

  // Papers: the newest of each kind with a renewal date.
  final dated = _newestDue(docs);
  final soon = [
    for (final d in dated)
      if ((d.daysLeft(today) ?? 1 << 30) <= attentionDays) d,
  ];
  final dues = [
    for (final m in maint) dueOf(m, todayS, carKm: car.km, jobs: jobs),
  ];
  final overdue = dues.where((d) => d.state == DueState.overdue).toList();
  // Planned work past its due period (DB-3).
  final late = [
    for (final w in wishes)
      if (wishOverdue(w, today)) w,
  ];

  if (soon.isNotEmpty || overdue.isNotEmpty || late.isNotEmpty) {
    blocks.add(
      DashBlock(
        BlockKind.attention,
        lines: [
          for (final d in soon)
            DashLine(
              d.title.isEmpty ? d.kind : d.title,
              _dueWords(d, today),
              target: LineTarget.doc,
              id: d.id,
              urgent: (d.daysLeft(today) ?? 0) < 0,
            ),
          for (final w in late)
            DashLine(
              w.title,
              'Planned by ${fmtD(w.due)}',
              target: LineTarget.wish,
              id: w.id,
              urgent: true,
            ),
          for (final d in overdue)
            DashLine(
              d.item.item,
              'Maintenance overdue',
              target: LineTarget.maint,
              id: d.item.id,
              urgent: true,
            ),
        ],
      ),
    );
  }

  // Restoration project (ADR-11): only when the owner defined one.
  final project = carProject(wishes);
  final projectIds = <String>{};
  if (project != null) {
    projectIds.add(project.project.id);
    // Every project's jobs, at any depth, stay out of the lists below.
    for (final p in projectsOf(wishes)) {
      projectIds
        ..add(p.id)
        ..addAll(descendantsOf(p.id, wishes).map((k) => k.id));
    }
    final next = [
      for (final k in milestonesOf(project.project, wishes))
        if (k.active) k,
    ];
    blocks.add(
      DashBlock(
        BlockKind.project,
        project: project,
        lines: _cap([
          for (final k in next)
            DashLine(
              k.title,
              k.status == 'Open' ? 'Next' : k.status,
              target: LineTarget.wish,
              id: k.id,
            ),
        ], 3),
        more: next.length > 3 ? next.length - 3 : 0,
      ),
    );
  }

  // Open work outside the project, by necessity (DB-1).
  final open = [
    for (final w in wishes)
      if (w.active && !w.merged && !w.project && !projectIds.contains(w.id)) w,
  ];
  final must = open.where((w) => w.need == 'must').toList();
  final better = open.where((w) => w.need == 'better').toList();
  final nice = open.where((w) => w.need == 'wish').toList();
  if (must.isNotEmpty) {
    blocks.add(
      DashBlock(
        BlockKind.mustDo,
        lines: _cap([
          for (final w in must)
            DashLine(
              w.title,
              [
                if (w.status != 'Open') w.status,
                whenLine(w),
              ].where((x) => x.isNotEmpty).join(' · '),
              target: LineTarget.wish,
              id: w.id,
            ),
        ], 5),
        more: must.length > 5 ? must.length - 5 : 0,
      ),
    );
  }
  if (better.isNotEmpty) {
    blocks.add(
      DashBlock(
        BlockKind.better,
        lines: _cap([
          for (final w in better)
            DashLine(
              w.title,
              [
                if (w.status != 'Open') w.status,
                whenLine(w),
              ].where((x) => x.isNotEmpty).join(' · '),
              target: LineTarget.wish,
              id: w.id,
            ),
        ], 3),
        more: better.length > 3 ? better.length - 3 : 0,
      ),
    );
  }

  // Lists to review (UX-01), counts only.
  final flags = [
    for (final f in reviewFlags(
      wishes: wishes,
      maint: maint,
      budgets: budgets,
      unlinkedPurchases: unlinkedPurchases(
        {car.id: costs},
        items,
        jobsByCar: {car.id: jobs},
      ).length,
      staleLinks: staleLinksOf(wishes, notes, {
        for (final i in items) i.id,
      }).length,
    ))
      if (f.$3 > 0) f,
  ];
  if (flags.isNotEmpty) {
    blocks.add(
      DashBlock(
        BlockKind.review,
        lines: [
          for (final (k, label, n) in flags)
            DashLine('$label ($n)', '', target: LineTarget.review, id: k.name),
        ],
      ),
    );
  }

  // Maintenance: only when the car has a plan; due items, else one line.
  if (maint.isNotEmpty) {
    final coming =
        dues
            .where(
              (d) =>
                  d.state == DueState.thisYear ||
                  d.state == DueState.soon ||
                  (d.state == DueState.overdue && soon.isEmpty),
            )
            .toList()
          ..sort((a, b) => a.state.index.compareTo(b.state.index));
    blocks.add(
      DashBlock(
        BlockKind.maintenance,
        summary: coming.isEmpty
            ? (overdue.isEmpty ? 'Nothing due this year' : '')
            : '',
        lines: _cap([
          for (final d in coming)
            DashLine(
              d.item.item,
              d.state.label,
              target: LineTarget.maint,
              id: d.item.id,
              urgent: d.state == DueState.overdue,
            ),
        ], 4),
        more: coming.length > 4 ? coming.length - 4 : 0,
      ),
    );
  }

  // Open questions and diagnostics.
  final inv = [
    for (final n in notes)
      if (n.open && (n.kind == 'Question' || n.kind == 'Diagnostic')) n,
  ];
  if (inv.isNotEmpty) {
    blocks.add(
      DashBlock(
        BlockKind.investigations,
        lines: _cap([
          for (final n in inv)
            DashLine(
              n.title,
              [n.kind, if (n.group.isNotEmpty) n.group].join(' · '),
              target: LineTarget.note,
              id: n.id,
            ),
        ], 5),
        more: inv.length > 5 ? inv.length - 5 : 0,
      ),
    );
  }

  // Papers with renewal dates, none needing attention yet.
  final later = [
    for (final d in dated)
      if (!soon.contains(d)) d,
  ];
  if (later.isNotEmpty) {
    final d = later.first;
    blocks.add(
      DashBlock(
        BlockKind.papers,
        summary: 'Next: ${d.title.isEmpty ? d.kind : d.title}, ${fmtD(d.due)}',
      ),
    );
  }

  if (nice.isNotEmpty) {
    blocks.add(
      DashBlock(
        BlockKind.wishlist,
        summary: '${nice.length} ${nice.length == 1 ? 'item' : 'items'}',
        lines: _cap([
          for (final w in nice)
            DashLine(w.title, '', target: LineTarget.wish, id: w.id),
        ], 3),
        more: nice.length > 3 ? nice.length - 3 : 0,
      ),
    );
  }

  // Recent: the last dated work, notes and photos (not change entries).
  final events = <(String, DashLine)>[
    for (final j in jobs)
      if (j.tarih.isNotEmpty)
        (
          j.tarih,
          DashLine(
            j.title,
            'Work done · ${fmtD(j.tarih)}',
            target: LineTarget.job,
            id: j.id,
          ),
        ),
    for (final n in notes)
      if (n.kind != 'Change' && n.tarih.isNotEmpty)
        (
          n.tarih,
          DashLine(
            n.title,
            '${n.kind} · ${fmtD(n.tarih)}',
            target: LineTarget.note,
            id: n.id,
          ),
        ),
    for (final p in photos)
      if (p.tarih.isNotEmpty)
        (
          p.tarih,
          DashLine(
            p.caption.isEmpty ? 'Photo' : p.caption,
            'Photo · ${fmtD(p.tarih)}',
            target: LineTarget.photo,
            id: p.id,
          ),
        ),
  ]..sort((a, b) => b.$1.compareTo(a.$1));
  if (events.isNotEmpty) {
    blocks.add(
      DashBlock(
        BlockKind.recent,
        lines: [for (final e in events.take(3)) e.$2],
      ),
    );
  }

  final actions = project != null || inv.isNotEmpty
      ? const [
          QuickAction.photo,
          QuickAction.note,
          QuickAction.question,
          QuickAction.workDone,
        ]
      : const [
          QuickAction.photo,
          QuickAction.workDone,
          QuickAction.note,
          QuickAction.document,
        ];
  final next = project != null
      ? (blocks
                .firstWhere((b) => b.kind == BlockKind.project)
                .lines
                .firstOrNull
                ?.title ??
            '')
      : must.firstOrNull?.title ?? '';
  final focus = next.isNotEmpty
      ? 'next: $next'
      : soon.isNotEmpty
      ? _renewal(soon.first, today)
      : inv.isNotEmpty
      ? '${inv.length} open ${inv.length == 1 ? 'question' : 'questions'}'
      : '';
  final status = [
    if (car.condition.isNotEmpty) car.condition,
    if (focus.isNotEmpty) focus,
  ].join(' · ');
  return CarDashboard(blocks, actions, status);
}

/// The newest paper of each kind that has a renewal date, soonest first.
List<CarDoc> _newestDue(List<CarDoc> docs) {
  final newest = <String, CarDoc>{};
  for (final d in docs.where((d) => d.due.isNotEmpty)) {
    final k = '${d.kind}|${d.kind == 'Other' ? d.title : ''}';
    final o = newest[k];
    if (o == null || d.due.compareTo(o.due) > 0) newest[k] = d;
  }
  return newest.values.where((d) => d.daysLeft(DateTime(2000)) != null).toList()
    ..sort((a, b) => a.due.compareTo(b.due));
}

/// "Kasko renews in 22 days", "Muayene ran out 3 days ago".
String _renewal(CarDoc d, DateTime today) {
  final n = d.daysLeft(today) ?? 0;
  final name = d.title.isEmpty ? d.kind : d.title;
  if (n < 0) return '$name ran out ${-n} day${n == -1 ? '' : 's'} ago';
  if (n == 0) return '$name runs out today';
  return '$name renews in $n day${n == 1 ? '' : 's'}';
}

String _dueWords(CarDoc d, DateTime today) {
  final n = d.daysLeft(today) ?? 0;
  if (n < 0) return 'Ran out ${-n} day${n == -1 ? '' : 's'} ago';
  if (n == 0) return 'Runs out today';
  return 'Renews ${fmtD(d.due)} · in $n day${n == 1 ? '' : 's'}';
}

String _ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// Remembers the last dashboard of each car and rebuilds it only when one
/// of its inputs is a different list (the Store replaces a car's list on
/// each snapshot of that collection) or the day changes. A snapshot for
/// one car therefore never rebuilds another car's dashboard.
class DashboardMemo {
  final _cache = <String, (List<Object?>, CarDashboard)>{};
  int builds = 0; // for tests and the performance check

  CarDashboard of({
    required Car car,
    required List<WishItem> wishes,
    required List<NoteEntry> notes,
    required List<MaintItem> maint,
    required List<Job> jobs,
    required List<CarDoc> docs,
    required List<Object?> docsKeys, // lists [docs] is made from
    required List<CarPhoto> photos,
    required List<Cost> costs,
    required List<Budget> budgets,
    required List<Item> items,
    required DateTime today,
  }) {
    final keys = <Object?>[
      car,
      wishes,
      notes,
      maint,
      jobs,
      ...docsKeys,
      photos,
      costs,
      budgets,
      items,
      _ymd(today),
    ];
    final hit = _cache[car.id];
    if (hit != null && _same(hit.$1, keys)) return hit.$2;
    builds++;
    final d = dashboardFor(
      car: car,
      wishes: wishes,
      notes: notes,
      maint: maint,
      jobs: jobs,
      docs: docs,
      photos: photos,
      costs: costs,
      budgets: budgets,
      items: items,
      today: today,
    );
    _cache[car.id] = (keys, d);
    return d;
  }

  static bool _same(List<Object?> a, List<Object?> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      final x = a[i], y = b[i];
      if (x is String && y is String) {
        if (x != y) return false;
      } else if (!identical(x, y)) {
        return false;
      }
    }
    return true;
  }
}
