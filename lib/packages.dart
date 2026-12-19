// Work packages and the duplicate review of planned work (ADR-10, Phase 5b).
//
// A planned-work item may belong to one package (`parent`, one level only).
// Two items that may be the same work are reviewed by the owner, one pair at
// a time: combine (the other item is kept with status Merged), make one part
// of the other, or keep both. Nothing here is decided from wording.
import 'models.dart';
import 'reimport.dart' show sameValue;

/// Children of each package, leaving out merged items.
Map<String, List<WishItem>> childrenOf(List<WishItem> wishes) {
  final ids = {for (final w in wishes) w.id};
  final by = <String, List<WishItem>>{};
  for (final w in wishes) {
    if (w.merged || w.parent.isEmpty || !ids.contains(w.parent)) continue;
    (by[w.parent] ??= []).add(w);
  }
  return by;
}

/// Items that are not inside a (known) package, leaving out merged items.
List<WishItem> topLevel(List<WishItem> wishes) {
  final ids = {for (final w in wishes) w.id};
  return [
    for (final w in wishes)
      if (!w.merged && (w.parent.isEmpty || !ids.contains(w.parent))) w,
  ];
}

/// Whether [w] may be put into [parentId] (audit ARC-14, widened
/// 2026-12-19: jobs inside jobs, any depth, like the Parts map). Never into
/// itself, never into one of its own jobs or anything below it (no loops),
/// never into a merged item, and a project stays at the top. Also holds
/// for stored data that already has a loop: walking up stops.
bool canNest(WishItem? w, String parentId, List<WishItem> wishes) {
  if (parentId.isEmpty) return true;
  final byId = {for (final x in wishes) x.id: x};
  final p = byId[parentId];
  if (p == null || p.merged) return false;
  if (w != null) {
    if (p.id == w.id || w.project) return false;
    // Walk up from the parent: meeting w means a loop.
    final seen = <String>{};
    for (WishItem? x = p; x != null; x = byId[x.parent]) {
      if (x.id == w.id || !seen.add(x.id)) return false;
      if (x.parent.isEmpty) break;
    }
  }
  return true;
}

/// Jobs [w] may be put into: not merged, not dropped, not itself or below
/// it. Projects first, then the rest, each with its path.
List<WishItem> parentChoices(WishItem? w, List<WishItem> wishes) => [
  for (final p in wishes)
    if (p.status != 'Dropped' && canNest(w, p.id, wishes)) p,
]..sort((a, b) => pathOf(a, wishes).compareTo(pathOf(b, wishes)));

/// "Restoration › Complete current V6 › Ignition": the item and the jobs
/// it sits in, top first.
String pathOf(WishItem w, List<WishItem> wishes) {
  final byId = {for (final x in wishes) x.id: x};
  final names = <String>[w.title];
  final seen = {w.id};
  for (var x = byId[w.parent]; x != null; x = byId[x.parent]) {
    if (!seen.add(x.id)) break;
    names.insert(0, x.title);
  }
  return names.join(' › ');
}

/// Everything below [id] (children, their children, ...), merged items
/// left out, in tree order. Stops on a loop.
List<WishItem> descendantsOf(String id, List<WishItem> wishes) {
  final kids = childrenOf(wishes);
  final out = <WishItem>[];
  final seen = {id};
  void walk(String at) {
    for (final k in sortedJobs(kids[at] ?? const [])) {
      if (!seen.add(k.id)) continue;
      out.add(k);
      walk(k.id);
    }
  }

  walk(id);
  return out;
}

/// Jobs in the order the owner put them (ord), the same everywhere.
List<WishItem> sortedJobs(List<WishItem> l) =>
    [...l]..sort((a, b) => a.ord.compareTo(b.ord));

/// The car's projects (restoration or smaller ones, owner 2026-12-19:
/// a car can have several, e.g. exterior recolour and later interior):
/// open ones first, newest first.
List<WishItem> projectsOf(List<WishItem> wishes) =>
    [
      for (final w in wishes)
        if (w.project && !w.merged && w.status != 'Dropped') w,
    ]..sort((a, b) {
      if (a.active != b.active) return a.active ? -1 : 1;
      return b.ord.compareTo(a.ord);
    });

/// One "Combined from" entry of a surviving item (audit ARC-14): the item
/// combined into it, and the budget line and Work done record that came
/// with it, for display and navigation only (amounts count once, on the
/// records themselves).
class CombinedFrom {
  final String id, title, budget, job, when;
  const CombinedFrom(this.id, this.title, this.budget, this.job, this.when);
}

List<CombinedFrom> combinedFrom(WishItem keep) => [
  for (final a in (keep.data['also'] as List?) ?? const [])
    if (a is Map)
      CombinedFrom(
        '${a['id'] ?? ''}',
        '${a['title'] ?? ''}',
        '${a['budget'] ?? ''}',
        '${a['job'] ?? ''}',
        '${a['merged'] ?? ''}',
      ),
];

/// The package is still open but every task in it is Done or Dropped: the
/// app suggests marking it Done; the owner decides.
bool suggestPackageDone(WishItem p, List<WishItem> kids) =>
    p.active &&
    kids.isNotEmpty &&
    kids.every((k) => k.status == 'Done' || k.status == 'Dropped');

/// What progress and the outstanding counts are made of: no merged or
/// dropped items, and a package with tasks counts through its tasks.
List<WishItem> countable(List<WishItem> wishes) {
  final kids = childrenOf(wishes);
  return [
    for (final w in wishes)
      if (!w.merged &&
          w.status != 'Dropped' &&
          !(kids[w.id]?.isNotEmpty ?? false))
        w,
  ];
}

/// How many tasks pass [test] (audit AUD-18-04/06): a package is not a
/// task, its tasks are, and merged or dropped items never count. Every
/// counter uses this, so counters and lists agree.
int taskCount(List<WishItem> wishes, bool Function(WishItem) test) =>
    countable(wishes).where(test).length;

/// "3 tasks · 1 done" for a package row (audit AUD-18-04/06, BC-02): the
/// same tasks as [taskCount] (no merged or dropped ones); dropped tasks
/// are named apart so the total is not inflated and nothing is hidden.
String packageSummary(List<WishItem> kids) {
  final n = [
    for (final k in kids)
      if (!k.merged && k.status != 'Dropped') k,
  ];
  final done = n.where((k) => k.status == 'Done').length;
  final dropped = kids.where((k) => k.status == 'Dropped').length;
  return '${n.length} ${n.length == 1 ? 'task' : 'tasks'} · $done done'
      '${dropped == 0 ? '' : ' · $dropped dropped'}';
}

/// A pair the owner may want to review as possibly the same work.
class DupPair {
  final WishItem a;
  final WishItem b;
  final String budget; // the budget line they share
  const DupPair(this.a, this.b, this.budget);
}

/// Active items that share a budget line and have not been reviewed as
/// different work or placed in the same package. Structural only: similar
/// titles (or the same work in two languages) are never matched.
List<DupPair> duplicateCandidates(List<WishItem> wishes) {
  final by = <String, List<WishItem>>{};
  for (final w in wishes) {
    if (w.budget.isEmpty || !w.active) continue;
    (by[w.budget] ??= []).add(w);
  }
  bool related(WishItem x, WishItem y) =>
      x.parent == y.id ||
      y.parent == x.id ||
      (x.parent.isNotEmpty && x.parent == y.parent) ||
      x.distinct.contains(y.id) ||
      y.distinct.contains(x.id);
  return [
    for (final MapEntry(:key, :value) in by.entries)
      for (var i = 0; i < value.length; i++)
        for (var j = i + 1; j < value.length; j++)
          if (!related(value[i], value[j])) DupPair(value[i], value[j], key),
  ];
}

const _mergeFields = [
  'mergedInto',
  'merged',
  'prevStatus',
  'keepBefore',
  'keepAfter',
];

/// Combines [drop] into [keep] (the owner chose both and the [title]).
/// Returns the new stored maps of (keep, drop). Nothing is lost:
/// - keep gains drop's notes with their source, its budget line and Work
///   done link where keep has none, must-do if either is, and an `also`
///   entry with drop's provenance;
/// - drop is kept with status Merged, a link to keep, its previous status
///   and keep's previous data (for undo). Its own source keys stay, so a
///   re-import still matches it and does not create it again.
(Map<String, dynamic>, Map<String, dynamic>) combineData(
  WishItem keep,
  WishItem drop, {
  required String title,
  required String today,
}) {
  final carried = [
    if (drop.why.isNotEmpty) drop.why,
    if (drop.parts.isNotEmpty) 'Parts: ${drop.parts}',
    if (drop.note.isNotEmpty) drop.note,
  ].join('\n');
  final source = [if (drop.from.isNotEmpty) drop.from, today].join(', ');
  final note = [
    if (keep.note.isNotEmpty) keep.note,
    if (drop.title != title || carried.isNotEmpty)
      'From “${drop.title}” ($source)'
          '${carried.isEmpty ? '' : ':\n$carried'}',
  ].join('\n\n');
  final also = [
    ...?(keep.data['also'] as List?),
    {
      'id': drop.id,
      'title': drop.title,
      if (drop.from.isNotEmpty) 'from': drop.from,
      if (drop.src.isNotEmpty) 'src': drop.src,
      if ('${drop.data['srcKey'] ?? ''}'.isNotEmpty)
        'srcKey': drop.data['srcKey'],
      if (drop.budget.isNotEmpty) 'budget': drop.budget,
      if (drop.job.isNotEmpty) 'job': drop.job,
      'merged': today,
    },
  ];
  final k = <String, dynamic>{
    ...keep.data,
    'title': title,
    'note': note,
    'must': keep.must || drop.must,
    'need': strongerNeed(keep.need, drop.need),
    if (keep.budget.isEmpty && drop.budget.isNotEmpty) 'budget': drop.budget,
    if (keep.job.isEmpty && drop.job.isNotEmpty) 'job': drop.job,
    'also': also,
  };
  final d = <String, dynamic>{
    ...drop.data,
    'status': wishMerged,
    'mergedInto': keep.id,
    'merged': today,
    'prevStatus': drop.status,
    'keepBefore': keep.data,
    // What keep looked like right after the merge, so an undo can tell
    // the owner's later edits from the merge's own (audit ARC-03).
    'keepAfter': k,
  };
  return (k, d);
}

/// One field of the survivor that changed after the combine (audit
/// ARC-03): the owner decides whether it keeps its current value or goes
/// back to the value before the combine.
class UndoConflict {
  final String field;
  final Object? before, now;
  const UndoConflict(this.field, this.before, this.now);
}

/// What undoing a combine would do (audit ARC-03). Either [refused] says
/// why it cannot be undone, or [keep]/[drop] are the restored maps, with
/// [conflicts] still to be decided by the owner.
class UndoCombinePlan {
  final String refused;
  final String dropId, keepId;
  final Map<String, dynamic> keepNow; // survivor as read for this plan
  final Map<String, dynamic> dropNow; // merged item as read for this plan
  final Map<String, dynamic> keep; // survivor restored, conflicts kept
  final Map<String, dynamic> drop; // merged item restored
  final List<UndoConflict> conflicts;
  final bool legacy; // combined before keepAfter was stored
  const UndoCombinePlan._(
    this.refused,
    this.dropId,
    this.keepId,
    this.keepNow,
    this.dropNow,
    this.keep,
    this.drop,
    this.conflicts,
    this.legacy,
  );
  factory UndoCombinePlan.refused(String why) => UndoCombinePlan._(
    why,
    '',
    '',
    const {},
    const {},
    const {},
    const {},
    const [],
    false,
  );
  bool get ok => refused.isEmpty;

  /// The survivor's map with the fields in [revert] going back as well.
  Map<String, dynamic> keepWith(Set<String> revert) => {
    ...keep,
    for (final c in conflicts)
      if (revert.contains(c.field)) c.field: c.before,
  };
}

/// Plans the undo of the combine of [drop] (audit ARC-03). [keep] is the
/// survivor as it is now (null when it no longer exists). Fields of the
/// survivor that still hold what the combine wrote go back; fields edited
/// since are listed as conflicts and stay unless the owner reverts them.
/// A combine made before `keepAfter` was stored lists every field that
/// differs from before the combine.
UndoCombinePlan undoCombinePlan(WishItem drop, WishItem? keep) {
  if (!drop.merged || drop.data['keepBefore'] is! Map) {
    return UndoCombinePlan.refused('This item was not combined.');
  }
  if (keep == null) {
    return UndoCombinePlan.refused(
      'The item it was combined into no longer exists.',
    );
  }
  if (keep.merged) {
    return UndoCombinePlan.refused(
      '“${keep.title}” was itself combined into another item later. Undo '
      'that combine first.',
    );
  }
  final before = Map<String, dynamic>.from(drop.data['keepBefore'] as Map);
  final afterRaw = drop.data['keepAfter'];
  final after = afterRaw is Map ? Map<String, dynamic>.from(afterRaw) : null;
  if (after != null) {
    final alsoAfter = (after['also'] as List?)?.length ?? 0;
    final alsoNow = (keep.data['also'] as List?)?.length ?? 0;
    if (alsoNow > alsoAfter) {
      return UndoCombinePlan.refused(
        'Another item was combined into “${keep.title}” later. Undo that '
        'combine first.',
      );
    }
  }
  final now = keep.data;
  final out = <String, dynamic>{};
  final conflicts = <UndoConflict>[];
  for (final f in {...before.keys, ...now.keys, ...?after?.keys}) {
    final b = before[f], n = now[f];
    if (sameValue(n, b)) {
      if (b != null) out[f] = b;
    } else if (after != null && sameValue(n, after[f])) {
      if (b != null) out[f] = b; // only the combine changed it
    } else {
      conflicts.add(UndoConflict(f, b, n));
      if (n != null) out[f] = n; // kept unless the owner reverts it
    }
  }
  final d = {...drop.data}..removeWhere((k, _) => _mergeFields.contains(k));
  d['status'] = '${drop.data['prevStatus'] ?? 'Open'}';
  return UndoCombinePlan._(
    '',
    drop.id,
    keep.id,
    Map.of(now),
    Map.of(drop.data),
    out,
    d,
    conflicts,
    after == null,
  );
}

// ---------------- restoration projects (ADR-11, Phase 7b) ----------------

/// How far a restoration project is, by effort: each milestone counts with
/// its estimated days (1 when not estimated), so three months of paint
/// outweigh five minutes of trim.
class ProjectProgress {
  final WishItem project;
  final double done; // days of Done milestones
  final double total; // days of all counted milestones
  final int doneCount, count;
  const ProjectProgress(
    this.project,
    this.done,
    this.total,
    this.doneCount,
    this.count,
  );
  double get frac => total == 0 ? 0 : done / total;
  bool get completed => project.status == 'Done';
}

/// Days a milestone weighs.
double effortOf(WishItem w) => (w.effort ?? 0) > 0 ? w.effort! : 1;

/// Milestones that count: the jobs at the bottom of the project's tree
/// (a job with jobs inside counts through them), not merged or dropped,
/// and must-do themselves or inside a must-do job.
List<WishItem> milestonesOf(WishItem project, List<WishItem> wishes) {
  final kids = childrenOf(wishes);
  final byId = {for (final x in wishes) x.id: x};
  bool mustHere(WishItem k) {
    final seen = <String>{};
    for (WishItem? x = k; x != null && x.id != project.id; x = byId[x.parent]) {
      if (x.must) return true;
      if (!seen.add(x.id)) break;
    }
    return false;
  }

  return [
    for (final k in descendantsOf(project.id, wishes))
      if (k.status != 'Dropped' &&
          !(kids[k.id]?.any((c) => c.status != 'Dropped') ?? false) &&
          !_droppedAbove(k, project, byId) &&
          mustHere(k))
        k,
  ];
}

bool _droppedAbove(WishItem k, WishItem project, Map<String, WishItem> byId) {
  final seen = <String>{};
  for (
    var x = byId[k.parent];
    x != null && x.id != project.id;
    x = byId[x.parent]
  ) {
    if (x.status == 'Dropped') return true;
    if (!seen.add(x.id)) break;
  }
  return false;
}

/// How far [p] is, by effort.
ProjectProgress progressOf(WishItem p, List<WishItem> wishes) {
  var done = 0.0, total = 0.0;
  var dn = 0;
  final ms = milestonesOf(p, wishes);
  for (final m in ms) {
    total += effortOf(m);
    if (m.status == 'Done') {
      done += effortOf(m);
      dn++;
    }
  }
  return ProjectProgress(p, done, total, dn, ms.length);
}

/// The car's main project for the dashboard: the newest open one, or else
/// the latest completed one. Null when the owner has defined none (then no
/// percentage is shown anywhere).
ProjectProgress? carProject(List<WishItem> wishes) {
  final projects = projectsOf(wishes);
  if (projects.isEmpty) return null;
  return progressOf(projects.first, wishes);
}

// ---------------- timeline (owner 2026-12-19, Gantt-like) ----------------

/// One bar of a project's timeline, in days from the project start.
class Bar {
  final WishItem w;
  final int depth;
  final double start, end;
  final bool group; // has jobs inside: spans them
  const Bar(this.w, this.depth, this.start, this.end, this.group);
  double get days => end - start;
}

/// Lays out [project]'s jobs: a job starts when everything it waits for
/// has ended ("Waits for", the jobs before it in an "in order" job, and
/// the same for every job it sits in) and lasts its days (1 when not
/// given). A job with jobs inside spans them. No calendar dates.
List<Bar> timelineOf(WishItem project, List<WishItem> wishes) {
  final byId = {for (final x in wishes) x.id: x};
  final kids = childrenOf(wishes);
  final items = descendantsOf(project.id, wishes);
  final inTree = {for (final x in items) x.id};
  List<WishItem> live(String id) => [
    for (final k in sortedJobs(kids[id] ?? const []))
      if (k.status != 'Dropped') k,
  ];
  final startMemo = <String, double>{};
  final endMemo = <String, double>{};
  final busy = <String>{};

  late double Function(WishItem) endOf;
  // Earliest start from [x]'s own waits and its place in an ordered job.
  double ownReady(WishItem x) {
    var s = 0.0;
    for (final (k, id) in x.waitFor) {
      final o = byId[id];
      if (k == 'wish' && o != null && inTree.contains(o.id)) {
        s = s < endOf(o) ? endOf(o) : s;
      }
    }
    final p = byId[x.parent];
    if (p != null && p.sequential) {
      for (final sib in live(p.id)) {
        if (sib.id == x.id) break;
        s = s < endOf(sib) ? endOf(sib) : s;
      }
    }
    return s;
  }

  double startOf(WishItem x) {
    final m = startMemo[x.id];
    if (m != null) return m;
    if (!busy.add(x.id)) return 0; // a loop in stored data: stop
    var s = ownReady(x);
    final p = byId[x.parent];
    if (p != null && p.id != project.id && inTree.contains(p.id)) {
      final ps = startOf(p);
      s = s < ps ? ps : s;
    }
    busy.remove(x.id);
    return startMemo[x.id] = s;
  }

  endOf = (WishItem x) {
    final m = endMemo[x.id];
    if (m != null) return m;
    if (!busy.add('e${x.id}')) return startOf(x);
    final ks = live(x.id);
    double e;
    if (ks.isEmpty) {
      e = startOf(x) + effortOf(x);
    } else {
      e = startOf(x);
      for (final k in ks) {
        final ke = endOf(k);
        if (ke > e) e = ke;
      }
    }
    busy.remove('e${x.id}');
    return endMemo[x.id] = e;
  };

  int depth(WishItem x) {
    var d = 0;
    final seen = <String>{};
    for (
      var y = byId[x.parent];
      y != null && y.id != project.id;
      y = byId[y.parent]
    ) {
      if (!seen.add(y.id)) break;
      d++;
    }
    return d;
  }

  return [
    for (final x in items)
      if (x.status != 'Dropped' && !_droppedAbove(x, project, byId))
        Bar(x, depth(x), startOf(x), endOf(x), live(x.id).isNotEmpty),
  ];
}

/// Reads milestone lines such as "Complete current V6 30 days",
/// "Wheel alignment 2 d", "Trim 4 hours" (8 hours = 1 day). A line
/// without a number gets no estimate.
List<(String, double?)> parseMilestones(String text) {
  final re = RegExp(
    r'^(.*?)[\s:–-]+(\d+(?:[.,]\d+)?)\s*(days?|d|gün|hours?|hrs?|h|saat)?\s*$',
    caseSensitive: false,
  );
  final out = <(String, double?)>[];
  for (final raw in text.split('\n')) {
    final line = raw.trim().replaceFirst(RegExp(r'^([-•*]\s*|\d+[.)]\s+)'), '');
    if (line.isEmpty) continue;
    final m = re.firstMatch(line);
    if (m == null || m.group(1)!.trim().isEmpty) {
      out.add((line, null));
      continue;
    }
    var n = double.parse(m.group(2)!.replaceAll(',', '.'));
    final unit = (m.group(3) ?? '').toLowerCase();
    if (unit.startsWith('h') || unit == 'saat') n = n / 8;
    out.add((m.group(1)!.trim(), n));
  }
  return out;
}

/// The stronger of two necessity levels (DB-1): must > better > wish.
String strongerNeed(String a, String b) {
  const rank = {'must': 3, 'better': 2, 'wish': 1};
  return (rank[a] ?? 1) >= (rank[b] ?? 1) ? a : b;
}
