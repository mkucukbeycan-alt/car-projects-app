// Projects as a tree of jobs, and their timeline (owner 2026-12-19).
//
// A car can have several projects, big or small (Mustang restoration;
// Porsche exterior recolour, then interior recolour when the windshield
// was out). Jobs sit inside jobs, any depth, like the Parts map: "Complete
// current V6" holds ignition, cooling, ... which must be finished first.
// "Waits for" and the days given to each job lay out the timeline; no
// calendar dates are needed. Anything not in a project stays a flat
// wishlist under the projects.
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../packages.dart';
import '../progress.dart' show projectText;
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'notebook.dart' show WishEditor, WishTab, childOfKnown;
import 'project.dart' show StartProjectPage;

String _days(double x) =>
    x == x.roundToDouble() ? x.toStringAsFixed(0) : x.toStringAsFixed(1);

Color statusColor(WishItem w) => switch (w.status) {
  'Done' => PL.green,
  'Planned' || 'In progress' => PL.yellow,
  'Dropped' => PL.border,
  _ => PL.muted,
};

Widget _dot(WishItem w) => Container(
  width: 10,
  height: 10,
  decoration: BoxDecoration(color: statusColor(w), shape: BoxShape.circle),
);

Widget _mustTag() => Container(
  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
  decoration: BoxDecoration(
    color: PL.red,
    borderRadius: BorderRadius.circular(3),
  ),
  child: const Text(
    'Must',
    style: TextStyle(fontSize: 10, color: Colors.white),
  ),
);

/// "Waits for battery tray, paint" for a job, '' when it waits for nothing.
String waitsText(WishItem w, List<WishItem> wishes) {
  final byId = {for (final x in wishes) x.id: x};
  final names = [
    for (final (k, id) in w.waitFor)
      if (k == 'wish' && byId[id] != null && byId[id]!.status != 'Done')
        byId[id]!.title,
  ];
  return names.isEmpty ? '' : 'Waits for ${names.join(', ')}';
}

/// The Wishlist section: Projects (tree), Timeline, or the full List
/// with search and filters. Remembers the choice while the app runs.
class WishViews extends StatefulWidget {
  final Car car;
  const WishViews({super.key, required this.car});
  @override
  State<WishViews> createState() => _WishViewsState();
}

class _WishViewsState extends State<WishViews> {
  static int last = 0;
  int view = last;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
        child: SizedBox(
          width: double.infinity,
          child: SegmentedButton<int>(
            segments: const [
              ButtonSegment(
                value: 0,
                icon: Icon(Icons.account_tree_outlined, size: 18),
                label: Text('Projects'),
              ),
              ButtonSegment(
                value: 1,
                icon: Icon(Icons.view_timeline_outlined, size: 18),
                label: Text('Timeline'),
              ),
              ButtonSegment(
                value: 2,
                icon: Icon(Icons.list, size: 18),
                label: Text('List'),
              ),
            ],
            selected: {view},
            showSelectedIcon: false,
            onSelectionChanged: (v) => setState(() => last = view = v.first),
          ),
        ),
      ),
      Expanded(
        child: switch (view) {
          1 => TimelineView(car: widget.car),
          2 => WishTab(car: widget.car),
          _ => ProjectsView(car: widget.car),
        },
      ),
    ],
  );
}

// ---------------- tree ----------------

/// Projects with their jobs as a tree, then the wishlist outside projects.
class ProjectsView extends StatefulWidget {
  final Car car;
  const ProjectsView({super.key, required this.car});
  @override
  State<ProjectsView> createState() => _ProjectsViewState();
}

class _ProjectsViewState extends State<ProjectsView> {
  /// Jobs opened by the owner; projects and their first level start open.
  final open = <String>{};
  final shut = <String>{};

  bool isOpen(WishItem w, int depth) =>
      depth == 0 ? !shut.contains(w.id) : open.contains(w.id);

  void toggle(WishItem w, int depth) => setState(() {
    if (depth == 0) {
      shut.contains(w.id) ? shut.remove(w.id) : shut.add(w.id);
    } else {
      open.contains(w.id) ? open.remove(w.id) : open.add(w.id);
    }
  });

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final car = widget.car;
    final every = st.wishOf(car.id);
    final kids = childrenOf(every);
    final projects = projectsOf(every);
    final inProject = {
      for (final p in projects) ...[
        p.id,
        for (final d in descendantsOf(p.id, every)) d.id,
      ],
    };
    // Outside projects: top-level open work (packages keep their jobs).
    final loose = [
      for (final w in every)
        if (!w.merged &&
            w.active &&
            !inProject.contains(w.id) &&
            !childOfKnown(w, every))
          w,
    ];
    List<WishItem> byNeed(String n) => sortedJobs([
      for (final w in loose)
        if (w.need == n) w,
    ]);

    return ListView(
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        for (final p in projects)
          _ProjectCard(
            car: car,
            p: p,
            every: every,
            kids: kids,
            isOpen: isOpen,
            toggle: toggle,
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.flag_outlined),
              label: const Text('Start a project'),
              onPressed: () => openPage(context, StartProjectPage(car: car)),
            ),
          ),
        ),
        if (projects.isEmpty)
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              'A project groups jobs that belong together, big or small '
              '(a restoration, a recolour). Jobs can sit inside jobs, and a '
              'job can wait for another.',
              style: TextStyle(color: PL.muted, fontSize: 12),
            ),
          ),
        for (final (n, label) in const [
          ('must', 'Must do (not in a project)'),
          ('better', 'Better to do (not in a project)'),
          ('wish', 'Wishlist (not in a project)'),
        ])
          if (byNeed(n).isNotEmpty) ...[
            SectionTitle(label),
            for (final w in byNeed(n))
              ..._node(context, car, w, every, kids, 1, inProjectTree: false),
          ],
        if (projects.isEmpty && loose.isEmpty)
          const Empty('Nothing planned yet. Add work with the + button.'),
      ],
    );
  }

  List<Widget> _node(
    BuildContext context,
    Car car,
    WishItem w,
    List<WishItem> every,
    Map<String, List<WishItem>> kids,
    int depth, {
    bool inProjectTree = true,
  }) {
    final ks = [
      for (final k in sortedJobs(kids[w.id] ?? const []))
        if (!k.merged) k,
    ];
    final opened = ks.isNotEmpty && isOpen(w, depth);
    return [
      JobRow(
        car: car,
        w: w,
        every: every,
        indent: inProjectTree ? depth - 1 : 0,
        count: ks.length,
        opened: opened,
        onToggle: ks.isEmpty ? null : () => toggle(w, depth),
      ),
      if (opened) ...[
        for (final k in ks) ..._node(context, car, k, every, kids, depth + 1),
        _AddInside(car: car, parent: w, indent: depth),
      ],
    ];
  }
}

class _ProjectCard extends StatelessWidget {
  final Car car;
  final WishItem p;
  final List<WishItem> every;
  final Map<String, List<WishItem>> kids;
  final bool Function(WishItem, int) isOpen;
  final void Function(WishItem, int) toggle;
  const _ProjectCard({
    required this.car,
    required this.p,
    required this.every,
    required this.kids,
    required this.isOpen,
    required this.toggle,
  });

  @override
  Widget build(BuildContext context) {
    final prog = progressOf(p, every);
    final ks = [
      for (final k in sortedJobs(kids[p.id] ?? const []))
        if (!k.merged) k,
    ];
    final opened = isOpen(p, 0);
    final state = context.findAncestorStateOfType<_ProjectsViewState>()!;
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            onTap: () => toggle(p, 0),
            leading: Icon(
              opened ? Icons.expand_more : Icons.chevron_right,
              color: PL.metal,
            ),
            title: Text(
              p.title,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  [
                    if (!p.active) p.status,
                    '${prog.doneCount} of ${prog.count} jobs done',
                    if (prog.total > 0) projectText(prog).split(': ').last,
                  ].join(' · '),
                  style: const TextStyle(fontSize: 12),
                ),
                if (prog.total > 0 && !prog.completed) ...[
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: prog.frac,
                      minHeight: 5,
                      color: PL.green,
                      backgroundColor: PL.border,
                    ),
                  ),
                ],
              ],
            ),
            trailing: PopupMenuButton<String>(
              tooltip: 'Project menu',
              onSelected: (v) => switch (v) {
                'open' => openPage(context, WishEditor(car: car, item: p)),
                'add' => openPage(
                  context,
                  WishEditor(car: car, parent: p.id, need: 'must'),
                ),
                'move' => moveJobsInto(context, car, p),
                _ => null,
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'add', child: Text('Add a job')),
                PopupMenuItem(value: 'move', child: Text('Move jobs in here…')),
                PopupMenuItem(value: 'open', child: Text('Edit the project')),
              ],
            ),
          ),
          if (opened) ...[
            for (final k in ks) ...state._node(context, car, k, every, kids, 1),
            _AddInside(car: car, parent: p, indent: 0),
          ],
        ],
      ),
    );
  }
}

/// One job in the tree: status dot, title, Must tag, what it waits for,
/// days, and a chevron when jobs sit inside it.
class JobRow extends StatelessWidget {
  final Car car;
  final WishItem w;
  final List<WishItem> every;
  final int indent;
  final int count;
  final bool opened;
  final VoidCallback? onToggle;
  const JobRow({
    super.key,
    required this.car,
    required this.w,
    required this.every,
    this.indent = 0,
    this.count = 0,
    this.opened = false,
    this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final waits = waitsText(w, every);
    final closed = !w.active;
    return InkWell(
      onTap: () => openPage(context, WishEditor(car: car, item: w)),
      child: Padding(
        padding: EdgeInsets.fromLTRB(16.0 + 20 * indent, 8, 8, 8),
        child: Row(
          children: [
            SizedBox(
              width: 28,
              child: onToggle == null
                  ? Center(child: _dot(w))
                  : InkResponse(
                      onTap: onToggle,
                      child: Icon(
                        opened ? Icons.expand_more : Icons.chevron_right,
                        color: statusColor(w),
                      ),
                    ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    w.title,
                    style: TextStyle(
                      fontWeight: count > 0 ? FontWeight.w600 : null,
                      decoration: closed ? TextDecoration.lineThrough : null,
                      color: closed ? PL.muted : null,
                    ),
                  ),
                  if (waits.isNotEmpty)
                    Row(
                      children: [
                        const Icon(
                          Icons.hourglass_empty,
                          size: 13,
                          color: PL.orange,
                        ),
                        const SizedBox(width: 3),
                        Flexible(
                          child: Text(
                            waits,
                            style: const TextStyle(
                              fontSize: 12,
                              color: PL.orange,
                            ),
                          ),
                        ),
                      ],
                    ),
                  if (count > 0 || w.status != 'Open' || w.effort != null)
                    Text(
                      [
                        if (count > 0) '$count ${count == 1 ? 'job' : 'jobs'}',
                        if (w.status != 'Open') w.status,
                        if (w.effort != null && count == 0)
                          '${_days(w.effort!)} ${w.effort == 1 ? 'day' : 'days'}',
                      ].join(' · '),
                      style: const TextStyle(fontSize: 12, color: PL.muted),
                    ),
                ],
              ),
            ),
            // Must once per branch: not repeated under a must-do job.
            if (w.must && w.active && !_parentMust(w, every)) _mustTag(),
          ],
        ),
      ),
    );
  }
}

bool _parentMust(WishItem w, List<WishItem> every) =>
    every.any((p) => p.id == w.parent && p.must && !p.project);

class _AddInside extends StatelessWidget {
  final Car car;
  final WishItem parent;
  final int indent;
  const _AddInside({
    required this.car,
    required this.parent,
    required this.indent,
  });
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(left: 16.0 + 20 * indent + 22, bottom: 4),
    child: Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        icon: const Icon(Icons.add, size: 18),
        label: Text(
          'Add a job inside ${parent.title}',
          overflow: TextOverflow.ellipsis,
        ),
        onPressed: () => openPage(
          context,
          WishEditor(car: car, parent: parent.id, need: parent.need),
        ),
      ),
    ),
  );
}

/// Ticks open jobs and puts them inside [into] in one go (owner
/// 2026-12-19: the Mustang jobs from the vehicle record go into
/// Restoration without opening each one).
Future<void> moveJobsInto(BuildContext context, Car car, WishItem into) async {
  final st = StoreScope.of(context);
  final every = st.wishOf(car.id);
  final choices = [
    for (final w in every)
      if (w.active &&
          !w.project &&
          w.parent != into.id &&
          canNest(w, into.id, every))
        w,
  ]..sort((a, b) => pathOf(a, every).compareTo(pathOf(b, every)));
  if (choices.isEmpty) return snack(context, 'No other open jobs to move.');
  final picked = await showDialog<Set<String>>(
    context: context,
    builder: (_) => _MovePicker(into: into, choices: choices, every: every),
  );
  if (picked == null || picked.isEmpty || !context.mounted) return;
  for (final w in choices) {
    if (picked.contains(w.id)) {
      st.setWishParent(car.id, w, into.id, name: into.title);
    }
  }
  snack(
    context,
    '${picked.length} ${picked.length == 1 ? 'job' : 'jobs'} moved into '
    '${into.title}',
  );
}

class _MovePicker extends StatefulWidget {
  final WishItem into;
  final List<WishItem> choices, every;
  const _MovePicker({
    required this.into,
    required this.choices,
    required this.every,
  });
  @override
  State<_MovePicker> createState() => _MovePickerState();
}

class _MovePickerState extends State<_MovePicker> {
  final ticked = <String>{};
  String q = '';

  @override
  Widget build(BuildContext context) {
    final shown = [
      for (final w in widget.choices)
        if (q.isEmpty || w.title.toLowerCase().contains(q.toLowerCase())) w,
    ];
    return AlertDialog(
      title: Text('Move jobs into ${widget.into.title}'),
      content: SizedBox(
        width: 420,
        height: 440,
        child: Column(
          children: [
            TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search',
              ),
              onChanged: (v) => setState(() => q = v.trim()),
            ),
            Expanded(
              child: ListView(
                children: [
                  for (final w in shown)
                    CheckboxListTile(
                      dense: true,
                      value: ticked.contains(w.id),
                      onChanged: (v) => setState(
                        () =>
                            v == true ? ticked.add(w.id) : ticked.remove(w.id),
                      ),
                      title: Text(w.title),
                      subtitle: w.parent.isEmpty
                          ? null
                          : Text(
                              'Now in ${pathOf(w, widget.every).split(' › ').reversed.skip(1).toList().reversed.join(' › ')}',
                              style: const TextStyle(fontSize: 11),
                            ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: ticked.isEmpty
              ? null
              : () => Navigator.pop(context, ticked),
          child: Text('Move ${ticked.length}'),
        ),
      ],
    );
  }
}

// ---------------- timeline ----------------

/// Each open project as bars: where a job starts follows what it waits
/// for, how long follows its days.
class TimelineView extends StatelessWidget {
  final Car car;
  const TimelineView({super.key, required this.car});

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final every = st.wishOf(car.id);
    final projects = [
      for (final p in projectsOf(every))
        if (p.active) p,
    ];
    return ListView(
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Text(
            'Bars follow "Waits for" and the days given to each job (1 day '
            'when not given). Set both on a job to arrange its bar.',
            style: TextStyle(color: PL.muted, fontSize: 12),
          ),
        ),
        for (final p in projects) ...[
          SectionTitle(p.title),
          ProjectTimeline(car: car, project: p, every: every),
        ],
        if (projects.isEmpty)
          const Empty('No open project. Start one in the Projects view.'),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Wrap(
            spacing: 14,
            children: [
              _Legend(PL.green, 'Done'),
              _Legend(PL.yellow, 'Planned or in progress'),
              _Legend(PL.muted, 'Not started'),
            ],
          ),
        ),
      ],
    );
  }
}

class _Legend extends StatelessWidget {
  final Color c;
  final String t;
  const _Legend(this.c, this.t);
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(width: 14, height: 8, color: c),
      const SizedBox(width: 4),
      Text(t, style: const TextStyle(fontSize: 12, color: PL.muted)),
    ],
  );
}

class ProjectTimeline extends StatelessWidget {
  final Car car;
  final WishItem project;
  final List<WishItem> every;
  const ProjectTimeline({
    super.key,
    required this.car,
    required this.project,
    required this.every,
  });

  @override
  Widget build(BuildContext context) {
    final bars = timelineOf(project, every);
    if (bars.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Text('No jobs in this project yet.'),
      );
    }
    final total = bars.fold<double>(1, (a, b) => b.end > a ? b.end : a);
    // Grid step: about 6 to 12 lines whatever the length.
    final step = [
      1,
      5,
      10,
      20,
      50,
      100,
      200,
    ].firstWhere((s) => total / s <= 12, orElse: () => 500);
    return LayoutBuilder(
      builder: (context, c) {
        final labelW = (c.maxWidth * 0.38).clamp(110.0, 240.0);
        final barW = c.maxWidth - labelW - 28;
        final k = barW / total;
        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 16, 8),
          child: Column(
            children: [
              for (final b in bars)
                InkWell(
                  onTap: () =>
                      openPage(context, WishEditor(car: car, item: b.w)),
                  child: SizedBox(
                    height: 26,
                    child: Row(
                      children: [
                        SizedBox(
                          width: labelW,
                          child: Padding(
                            padding: EdgeInsets.only(left: 12.0 * b.depth),
                            child: Text(
                              b.w.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: b.group ? FontWeight.bold : null,
                              ),
                            ),
                          ),
                        ),
                        SizedBox(
                          width: barW,
                          height: 26,
                          child: Stack(
                            children: [
                              for (var g = 0; g <= total; g += step)
                                Positioned(
                                  left: g * k,
                                  top: 0,
                                  bottom: 0,
                                  child: Container(
                                    width: 1,
                                    color: PL.border.withValues(alpha: 0.5),
                                  ),
                                ),
                              Positioned(
                                left: b.start * k,
                                top: b.group ? 9 : 7,
                                child: Container(
                                  width: (b.days * k).clamp(3.0, barW),
                                  height: b.group ? 8 : 12,
                                  decoration: BoxDecoration(
                                    color: statusColor(b.w)
                                        .withValues(alpha: b.group ? 0.55 : 1),
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              Row(
                children: [
                  SizedBox(width: labelW),
                  Expanded(
                    child: Text(
                      'about ${_days(total)} ${total == 1 ? 'day' : 'days'} · '
                      'a line every $step '
                      '${step == 1 ? 'day' : 'days'}',
                      style: const TextStyle(fontSize: 11, color: PL.muted),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
