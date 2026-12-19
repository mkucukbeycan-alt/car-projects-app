// A car's notebook (decisions, diagnostics, open questions, notes), its
// wishlist, and pasting a whole vehicle record from a chat.
import 'package:garage_money/garage_money.dart' show todayStr;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../edit.dart' show carryOver;
import '../format.dart';
import '../hdate.dart';
import '../inventory.dart' show groupItems, groupCounts, groupName;
import '../readiness.dart';
import '../models.dart';
import '../packages.dart';
import '../notebook_text.dart';
import '../build.dart' show unclearKey;
import '../record.dart';
import '../store.dart';
import '../systems.dart';
import '../theme.dart';
import '../widgets.dart';
import 'cost_editor.dart' show BudgetEditor;
import 'jobs.dart' show JobEditor;
import 'project.dart';
import 'wish_costs.dart';
import 'readiness_view.dart';
import 'job_photos.dart' show JobPhotos;
import 'wish_done.dart';
import 'wish_review.dart';
import 'ask_ai.dart';

Color noteColor(String kind) => switch (kind) {
  'Decision' => PL.blue,
  'Diagnostic' => PL.orange,
  'Question' => PL.yellow,
  'Change' => PL.purple,
  _ => PL.muted,
};

/// Rejected ideas (AI support, 2026-12-17).
const rejectedColor = Color(0xFFFF8A80);

// ---------------- notebook ----------------

/// An open question or diagnostic: what the vehicle's Investigations
/// section lists (redesign stage 1; no field added).
bool investigating(NoteEntry n) =>
    n.open && (n.kind == 'Question' || n.kind == 'Diagnostic');

class NotebookTab extends StatefulWidget {
  final Car car;

  /// The view to start on (a key of the chips); null = To do when there
  /// is open work, else All.
  final String? initialView;
  const NotebookTab({super.key, required this.car, this.initialView});
  @override
  State<NotebookTab> createState() => _NotebookTabState();
}

/// The views of the notebook, one row of chips that scrolls sideways.
const _views = [
  ('inv', 'Under investigation'),
  ('open', 'To do'),
  ('Decision', 'Decisions'),
  ('Rejected', 'Rejected'),
  ('Diagnostic', 'Diagnostics'),
  ('Question', 'Questions'),
  ('Change', 'History'),
  ('Note', 'Notes'),
  ('', 'All'),
];

class _NotebookTabState extends State<NotebookTab> {
  String? view; // null until the first build picks one
  final search = TextEditingController();

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  bool _match(NoteEntry n, String q) =>
      q.isEmpty ||
      '${n.title} ${n.group} ${n.why} ${n.outcome} ${n.alt} '
              '${n.system} ${n.also.join(' ')}'
          .toLowerCase()
          .contains(q);

  int _count(List<NoteEntry> all, String v) => v == 'inv'
      ? all.where(investigating).length
      : v == 'open'
      ? all.where((n) => n.open).length
      : v.isEmpty
      ? all.length
      : all.where((n) => _inView(n, v)).length;

  /// Rejected ideas have their own view, not under Decisions.
  bool _inView(NoteEntry n, String v) =>
      v == 'Rejected' ? n.rejected : n.kind == v && !n.rejected;

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final car = widget.car;
    final all = st.notesOf(car.id);
    final v = view ??=
        widget.initialView ?? (all.any((n) => n.open) ? 'open' : '');
    final q = search.text.trim().toLowerCase();
    final list = all
        .where(
          (n) => v == 'inv'
              ? investigating(n)
              : v == 'open'
              ? n.open
              : v.isEmpty
              ? true
              : _inView(n, v),
        )
        .where((n) => _match(n, q))
        .toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 4, 0),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: search,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    isDense: true,
                    prefixIcon: const Icon(Icons.search, size: 20),
                    hintText: 'Search the notebook',
                    suffixIcon: q.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.close, size: 18),
                            onPressed: () => setState(search.clear),
                          ),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Paste a record',
                icon: const Icon(Icons.content_paste),
                onPressed: () => openPage(context, PasteRecordPage(car: car)),
              ),
              IconButton(
                tooltip: 'Export as text',
                icon: const Icon(Icons.ios_share),
                onPressed: () => openPage(
                  context,
                  _ExportPage(
                    title: '${car.name} notebook',
                    text: notebookText(car, all, today: todayStr()),
                  ),
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 48,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            children: [
              for (final (key, label) in _views)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text('$label ${_count(all, key)}'),
                    selected: v == key,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => setState(() => view = key),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: list.isEmpty
              ? ListView(
                  children: [
                    AiCard(car: car),
                    Empty(
                      all.isEmpty
                          ? 'Nothing in the notebook yet. Add a decision or a '
                                'finding with the + button, or paste a vehicle '
                                'record.'
                          : q.isNotEmpty
                          ? 'Nothing matches "$q".'
                          : v == 'open'
                          ? 'Nothing open. Well done.'
                          : 'Nothing here yet.',
                    ),
                  ],
                )
              : ListView(
                  padding: const EdgeInsets.only(bottom: 96),
                  children: [
                    AiCard(car: car),
                    ...(v == 'open' ? _bySystem(list) : _byMonth(list)),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _head(String t, int n) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
    child: Text(
      '$t · $n',
      style: const TextStyle(
        color: PL.muted,
        fontSize: 12,
        fontWeight: FontWeight.w600,
        letterSpacing: .4,
      ),
    ),
  );

  /// Open items grouped by system, so questions about one area sit
  /// together.
  List<Widget> _bySystem(List<NoteEntry> list) => [
    // Once, under its main system; other systems show as labels on it
    // (audit AUD-18-03).
    for (final e in groupByMainSystem(list, (NoteEntry n) => n.system)) ...[
      _head(e.key.toUpperCase(), e.value.length),
      for (final n in e.value) _NoteTile(car: widget.car, n: n),
    ],
  ];

  /// Everything else newest first, under month headings.
  List<Widget> _byMonth(List<NoteEntry> list) {
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    String label(String d) {
      if (d.length < 7) return d.length == 4 ? d : 'NO DATE';
      final m = int.tryParse(d.substring(5, 7)) ?? 0;
      return m < 1 || m > 12
          ? d
          : '${months[m - 1].toUpperCase()} ${d.substring(0, 4)}';
    }

    final g = <String, List<NoteEntry>>{};
    for (final n in list) {
      g.putIfAbsent(label(n.tarih), () => []).add(n);
    }
    return [
      for (final e in g.entries) ...[
        _head(e.key, e.value.length),
        for (final n in e.value) _NoteTile(car: widget.car, n: n),
      ],
    ];
  }
}

class _ExportPage extends StatelessWidget {
  final String title;
  final String text;
  const _ExportPage({required this.title, required this.text});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(title),
      actions: [
        TextButton.icon(
          icon: const Icon(Icons.copy),
          label: const Text('Copy all'),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: text));
            if (context.mounted) snack(context, 'Copied. Paste it anywhere.');
          },
        ),
      ],
    ),
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: SelectableText(
        text,
        style: const TextStyle(fontSize: 13, height: 1.4),
      ),
    ),
  );
}

class _NoteTile extends StatelessWidget {
  final Car car;
  final NoteEntry n;
  const _NoteTile({required this.car, required this.n});

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final sub = n.kind == 'Decision' ? n.why : n.outcome;
    final color = n.rejected ? rejectedColor : noteColor(n.kind);
    final meta = [
      n.rejected
          ? 'Rejected'
          : n.kind == 'Change'
          ? 'History'
          : n.kind,
      if (n.tarih.isNotEmpty && n.open) fmtD(n.tarih),
      if (n.confidence == 'Hypothesis') 'not confirmed',
      if (n.from.isNotEmpty && n.from != 'app') n.from,
      if (n.approved.isNotEmpty) 'approved by you ${fmtD(n.approved)}',
      if (n.also.isNotEmpty) 'also ${n.also.join(', ')}',
    ].join(' · ');
    return InkWell(
      onTap: () => openPage(context, NoteEditor(car: car, note: n)),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: PL.border)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 5, right: 12),
              child: Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    n.title,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 15, height: 1.3),
                  ),
                  if (sub.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(
                        sub,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13, color: PL.muted),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      [if (n.task) 'Task', meta].join(' · '),
                      style: TextStyle(fontSize: 11, color: color),
                    ),
                  ),
                ],
              ),
            ),
            if (n.open)
              IconButton(
                tooltip: 'Mark settled',
                icon: const Icon(Icons.check_circle_outline, size: 22),
                onPressed: () {
                  st.notesRef(car.id).doc(n.id).update({'status': 'Settled'});
                  snack(context, 'Settled. Tap it to add the outcome.');
                },
              ),
          ],
        ),
      ),
    );
  }
}

class NoteEditor extends StatefulWidget {
  final Car car;
  final NoteEntry? note;
  final String kind;
  const NoteEditor({
    super.key,
    required this.car,
    this.note,
    this.kind = 'Decision',
  });
  @override
  State<NoteEditor> createState() => _NoteEditorState();
}

class _NoteEditorState extends State<NoteEditor> {
  late final n = widget.note;
  late String kind = n?.kind ?? widget.kind;
  late String date = n?.tarih ?? todayStr();
  late String confidence = n?.confidence ?? 'Confirmed';
  late String status =
      n?.status ?? (widget.kind == 'Question' ? 'Open' : 'Settled');
  late final title = TextEditingController(text: n?.title);
  late final group = TextEditingController(text: n?.group);
  late String? system = n?.system; // null = guessed from the text
  late final also = {...?n?.also};
  late final why = TextEditingController(text: n?.why);
  late final alt = TextEditingController(text: n?.alt);
  late final outcome = TextEditingController(text: n?.outcome);
  late final from = TextEditingController(text: n?.from);
  late bool task = n?.task ?? false;

  void _save() {
    if (title.text.trim().isEmpty) return snack(context, 'Write what it is.');
    final st = StoreScope.of(context);
    st.saveDoc(st.notesRef(widget.car.id), {
      'kind': kind,
      'tarih': date,
      'title': title.text,
      'group': group.text,
      'system': system ?? systemOf(group.text, title.text),
      'also': alsoToSave(also, system ?? systemOf(group.text, title.text)),
      'why': why.text,
      'alt': alt.text,
      'outcome': outcome.text,
      'confidence': confidence,
      'status': status,
      'from': from.text,
      'src': n?.src,
      'task': task,
    }, id: n?.id);
    Navigator.pop(context);
  }

  @override
  void dispose() {
    title.dispose();
    group.dispose();
    why.dispose();
    alt.dispose();
    outcome.dispose();
    from.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(n == null ? 'Add to notebook' : kind),
        actions: [
          if (n != null)
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                if (!await confirm(context, 'Delete this entry?', n!.title)) {
                  return;
                }
                if (!context.mounted) return;
                st.deleteDoc(st.notesRef(widget.car.id), n!.id);
                Navigator.pop(context);
              },
            ),
          TextButton(onPressed: _save, child: const Text('Save')),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ChoiceRow(noteKinds, kind, (v) => setState(() => kind = v)),
          tf(
            title,
            switch (kind) {
              'Decision' => 'What was decided',
              'Diagnostic' => 'What was seen or measured',
              'Question' => 'What is not known yet',
              'Change' => 'What changed',
              _ => 'Note',
            },
            lines: 4,
            autofocus: n == null,
          ),
          Row(
            children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.event),
                label: Text(date.isEmpty ? 'No date' : fmtD(date)),
                onPressed: () async {
                  final p = await pickHistDate(context, date);
                  if (p != null) setState(() => date = p);
                },
              ),
              if (date.isNotEmpty)
                TextButton(
                  onPressed: () => setState(() => date = ''),
                  child: const Text('No date'),
                ),
            ],
          ),
          const SizedBox(height: 12),
          const Text('System'),
          const SizedBox(height: 6),
          ChoiceRow(
            systems,
            system ?? systemOf(group.text, title.text),
            (v) => setState(() => system = v),
          ),
          AlsoInSystems(
            main: system ?? systemOf(group.text, title.text),
            also: also,
            onChanged: () => setState(() {}),
          ),
          tf(group, 'Detail (optional)', help: 'e.g. Battery, Cooling'),
          if (kind == 'Decision') ...[
            tf(why, 'Why', lines: 3),
            tf(alt, 'Alternatives rejected', lines: 3),
          ],
          if (kind != 'Decision') tf(outcome, 'Outcome or answer', lines: 3),
          const Text('How sure', style: TextStyle(color: PL.muted)),
          const SizedBox(height: 6),
          ChoiceRow(
            confidences,
            confidence,
            (v) => setState(() => confidence = v),
          ),
          const Text('Status', style: TextStyle(color: PL.muted)),
          const SizedBox(height: 6),
          ChoiceRow(noteStatuses, status, (v) => setState(() => status = v)),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('This is a task'),
            subtitle: const Text(
              'Counts as outstanding work on the job board while open.',
            ),
            value: task,
            onChanged: (v) => setState(() => task = v),
          ),
          tf(from, 'Came from (optional)', help: 'e.g. ChatGPT, Gemini, me'),
        ],
      ),
    );
  }
}

// ---------------- wishlist ----------------

class WishTab extends StatelessWidget {
  final Car car;
  const WishTab({super.key, required this.car});

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final every = st.wishOf(car.id);
    return Searchable(
      hint: 'Search the wishlist',
      chips: [
        'Must do',
        'Better to do',
        'Wishlist',
        'Planned',
        'Done',
        'Dropped',
        if (every.any((w) => w.merged)) 'Merged',
      ],
      builder: (q, chip) {
        final flat = q.trim().isNotEmpty || chip.isNotEmpty;
        final all = [
          for (final w in every)
            if (matchesQuery(q, [w.title, w.why, w.parts, w.note]) &&
                (chip == 'Merged') == w.merged &&
                (flat || !childOfKnown(w, every)) &&
                switch (chip) {
                  'Must do' => w.status == 'Open' && w.need == 'must',
                  'Better to do' => w.status == 'Open' && w.need == 'better',
                  'Wishlist' => w.status == 'Open' && w.need == 'wish',
                  'Planned' =>
                    w.status == 'Planned' || w.status == 'In progress',
                  'Done' => w.status == 'Done',
                  'Dropped' => w.status == 'Dropped',
                  'Merged' => true,
                  _ => true,
                })
              w,
        ];
        return _wishList(context, every, all, nest: !flat);
      },
    );
  }

  Widget _wishList(
    BuildContext context,
    List<WishItem> every,
    List<WishItem> all, {
    bool nest = false,
  }) {
    final kids = nest ? childrenOf(every) : const <String, List<WishItem>>{};
    Widget tile(WishItem w) => (kids[w.id]?.isNotEmpty ?? false)
        ? WishPackageTile(car: car, w: w, kids: kids[w.id]!)
        : _WishTile(car: car, w: w);
    final open = all.where((w) => w.status == 'Open');
    final must = open.where((w) => w.need == 'must').toList();
    final better = open.where((w) => w.need == 'better').toList();
    final nice = open.where((w) => w.need == 'wish').toList();
    final planned = all
        .where((w) => w.status == 'Planned' || w.status == 'In progress')
        .toList();
    final closed = all.where((w) => !w.active).toList();
    final proj = carProject(every);
    return ListView(
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        if (nest)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: proj == null || proj.completed
                ? OutlinedButton.icon(
                    icon: const Icon(Icons.flag_outlined),
                    label: const Text('Start a restoration project'),
                    onPressed: () =>
                        openPage(context, StartProjectPage(car: car)),
                  )
                : projectBar(every)!,
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
          child: Wrap(
            spacing: 22,
            runSpacing: 10,
            children: [
              // Tasks, not rows: a package is counted by its tasks
              // (audit AUD-18-04/06).
              Stat(
                '${taskCount(every, (w) => w.status == 'Open' && w.must)}',
                'Must-do tasks',
                color: PL.red,
              ),
              Stat(
                '${taskCount(every, (w) => w.status == 'Open' && w.need == 'better')}',
                'Better to do',
                color: PL.yellow,
              ),
              Stat(
                '${taskCount(every, (w) => w.status == 'Open' && w.need == 'wish')}',
                'Wishlist',
                color: PL.blue,
              ),
              Stat(
                '${taskCount(every, (w) => w.status == 'Planned' || w.status == 'In progress')}',
                'Planned work',
                color: PL.yellow,
                size: 20,
              ),
              Stat(
                '${taskCount(every, (w) => w.status == 'Done')}',
                'Done',
                color: PL.green,
                size: 20,
              ),
            ],
          ),
        ),
        if (must.isNotEmpty) const SectionTitle('Must do'),
        for (final w in must) tile(w),
        if (better.isNotEmpty) const SectionTitle('Better to do'),
        for (final w in better) tile(w),
        if (nice.isNotEmpty) const SectionTitle('Wishlist'),
        for (final w in nice) tile(w),
        if (planned.isNotEmpty) const SectionTitle('Planned work'),
        for (final w in planned) tile(w),
        if (closed.isNotEmpty)
          SectionTitle(
            all.every((w) => w.merged) ? 'Merged' : 'Done or dropped',
          ),
        for (final w in closed) tile(w),
        if (all.isEmpty)
          Empty(
            every.isEmpty
                ? 'No wishlist yet. Add planned work with the + button, or '
                      'paste a vehicle record in the Notebook tab.'
                : 'Nothing matches.',
          ),
      ],
    );
  }
}

/// True when [w] is a task of a package that exists.
bool childOfKnown(WishItem w, List<WishItem> every) =>
    w.parent.isNotEmpty && every.any((p) => p.id == w.parent && !p.merged);

/// A work package with its tasks, collapsed until opened.
/// A package and its tasks, the same on the wishlist and the Plan page
/// (audit AUD-18-04/06): the row says "3 tasks · 1 done", the tasks open
/// under it. [shown] limits the tasks listed (all by default), [extra] is
/// added to the summary and [task] draws one task.
class WishPackageTile extends StatelessWidget {
  final Car car;
  final WishItem w;
  final List<WishItem> kids;
  final List<WishItem>? shown;
  final String? extra;
  final Widget Function(WishItem)? task;
  const WishPackageTile({
    super.key,
    required this.car,
    required this.w,
    required this.kids,
    this.shown,
    this.extra,
    this.task,
  });

  @override
  Widget build(BuildContext context) {
    return ExpansionTile(
      leading: const Icon(Icons.folder_open_outlined, color: PL.yellow),
      title: Text(w.title),
      subtitle: Text(
        [
          packageSummary(kids),
          if (w.status != 'Open') w.status,
          ?extra,
        ].join(' · '),
        style: const TextStyle(fontSize: 12),
      ),
      childrenPadding: const EdgeInsets.only(left: 24),
      children: [
        ListTile(
          dense: true,
          leading: const Icon(Icons.edit_outlined, size: 18),
          title: const Text('Open the package'),
          onTap: () => openPage(context, WishEditor(car: car, item: w)),
        ),
        for (final k in shown ?? kids)
          task?.call(k) ?? _WishTile(car: car, w: k),
      ],
    );
  }
}

class _WishTile extends StatelessWidget {
  final Car car;
  final WishItem w;
  const _WishTile({required this.car, required this.w});

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final closed = !w.active;
    return ListTile(
      onTap: () => openPage(context, WishEditor(car: car, item: w)),
      leading: Checkbox(
        value: w.status == 'Done',
        onChanged: (v) => v == true
            ? tickWishDone(context, st, car, w)
            : st.setWishStatus(car.id, w, 'Open'),
      ),
      title: Text(
        w.title,
        style: closed
            ? const TextStyle(
                decoration: TextDecoration.lineThrough,
                color: PL.muted,
              )
            : null,
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Stage 3: readiness, derived on read (nothing when not assessed).
          ?readinessLine(st, car.id, w),
          Text(
            [
              if (w.why.isNotEmpty) w.why,
              if (w.parts.isNotEmpty) 'Parts: ${w.parts}',
              if (w.status != 'Open' && w.status != 'Done') w.status,
              if (w.job.isNotEmpty) 'Recorded as Work done',
            ].join('\n'),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12),
          ),
        ],
      ),
      trailing: w.budget.isEmpty
          ? null
          : const Tooltip(
              message: 'Has a budget line',
              child: Icon(Icons.account_balance_wallet_outlined, size: 18),
            ),
    );
  }
}

class WishEditor extends StatefulWidget {
  final Car car;
  final WishItem? item;

  /// For a new job: the job or project it goes inside, and its need.
  final String parent;
  final String? need;
  const WishEditor({
    super.key,
    required this.car,
    this.item,
    this.parent = '',
    this.need,
  });
  @override
  State<WishEditor> createState() => _WishEditorState();
}

class _WishEditorState extends State<WishEditor> {
  late final w = widget.item;
  late final title = TextEditingController(text: w?.title);
  late final why = TextEditingController(text: w?.why);
  late final parts = TextEditingController(text: w?.parts);
  late final note = TextEditingController(text: w?.note);
  late String need = w?.need ?? widget.need ?? 'wish';
  late String whenKind = w?.whenKind ?? '';
  late final whenText = TextEditingController(text: w?.when);
  late String due = w?.due ?? '';
  late bool visit = w?.visit ?? false;
  late String status = w?.status ?? 'Open';
  late List<String> photos = [...?w?.photos];
  late var lines = [for (final l in w?.lines ?? const <JobLine>[]) l.toMap()];
  late String budget = w?.budget ?? '';
  late String parent = w?.parent ?? widget.parent;
  late bool project = w?.project ?? false;
  late final effort = TextEditingController(
    text: w?.effort == null
        ? ''
        : '${w!.effort}'.replaceFirst(RegExp(r'\.0$'), ''),
  );

  // Stage 3 (DB-2): parts needed, what it waits for, sequential project,
  // "no parts needed". All optional.
  late var needs = [for (final n in w?.needs ?? const <PartNeed>[]) n.toMap()];
  late var waitFor = <Map<String, dynamic>>[
    for (final (k, id) in w?.waitFor ?? const <(String, String)>[])
      {'kind': k, 'id': id},
  ];
  late bool sequential = w?.sequential ?? false;
  late bool partsNone = w?.partsNone ?? false;

  Future<void> _save() async {
    if (title.text.trim().isEmpty) return snack(context, 'Name the job.');
    final st = StoreScope.of(context);
    // Becoming Done (owner 2026-12-15): offer to record it as Work done.
    WishDone? done;
    if (status == 'Done' && w?.status != 'Done' && (w?.job.isEmpty ?? true)) {
      done = await askWishDone(
        context,
        st,
        widget.car,
        WishItem(w?.id ?? '', {
          ...?w?.data,
          'title': title.text.trim(),
          'photos': photos,
          'lines': lines,
        }),
      );
      if (done == null || !mounted) return;
    }
    final data = carryOver(w?.data, {
      'title': title.text,
      // DB-1: `must` is written in step with `need`, so every count and
      // rule that reads `must` stays right.
      'need': need,
      'must': need == 'must',
      'whenKind': whenKind,
      'when': whenText.text.trim(),
      'due': whenKind == 'opportunistic' ? '' : due,
      'visit': visit && parent.isEmpty,
      'why': why.text,
      'parts': parts.text,
      'note': note.text,
      'status': status,
      'photos': photos,
      'lines': lines,
      'budget': budget,
      'parent': parent,
      'project': project && parent.isEmpty,
      'effort': double.tryParse(effort.text.replaceAll(',', '.')),
      'needs': needs,
      'waitFor': waitFor,
      'sequential': sequential && project && parent.isEmpty,
      'partsNone': partsNone && needs.isEmpty,
      'from': w?.from,
      'src': w?.src,
      'ord': w?.ord ?? DateTime.now().millisecondsSinceEpoch,
    });
    final r = await st.saveWishChecked(widget.car.id, data, id: w?.id);
    if (!mounted || !linkSaved(context, r)) return;
    if (done case RecordDone(:final date, :final type)) {
      final saved = WishItem(r.id, data);
      await st.wishToWork(
        widget.car.id,
        saved,
        date: date,
        type: type,
        src: 'wish',
      );
      if (!mounted) return;
      snack(context, 'Recorded as Work done: ${saved.title}');
    }
    if (!mounted) return;
    Navigator.pop(context);
  }

  @override
  void dispose() {
    title.dispose();
    why.dispose();
    parts.dispose();
    note.dispose();
    effort.dispose();
    whenText.dispose();
    super.dispose();
  }

  /// When (DB-3): optional kind, text and due date.
  List<Widget> _timing(BuildContext context) => [
    const SizedBox(height: 8),
    const Text('When (optional)', style: TextStyle(color: PL.muted)),
    const SizedBox(height: 6),
    Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final e in whenKinds.entries)
          ChoiceChip(
            label: Text(e.value),
            selected: whenKind == e.key,
            onSelected: (on) => setState(() {
              whenKind = on ? e.key : '';
              // No deadline for work done when the chance comes (UAT V-28).
              if (whenKind == 'opportunistic') due = '';
            }),
          ),
      ],
    ),
    const SizedBox(height: 6),
    Row(
      children: [
        Expanded(
          child: TextField(
            controller: whenText,
            decoration: const InputDecoration(
              labelText: 'In words, e.g. before the spring service',
            ),
          ),
        ),
        if (whenKind != 'opportunistic') ...[
          const SizedBox(width: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.event, size: 18),
            label: Text(due.isEmpty ? 'Due date' : 'By ${fmtD(due)}'),
            onPressed: () async {
              final p = await pickHistDate(context, due);
              if (p != null) setState(() => due = p);
            },
          ),
          if (due.isNotEmpty)
            IconButton(
              tooltip: 'No due date',
              icon: const Icon(Icons.close, size: 18),
              onPressed: () => setState(() => due = ''),
            ),
        ],
      ],
    ),
    if (due.isNotEmpty && precisionOf(due) != DatePrecision.day)
      const Padding(
        padding: EdgeInsets.only(top: 4),
        child: Text(
          'A month or year counts as due at the end of that period.',
          style: TextStyle(color: PL.muted, fontSize: 12),
        ),
      ),
  ];

  // ---------------- Stage 3: readiness, parts needed, waits for ----------

  /// This item as edited now, for its readiness line.
  WishItem _asEdited() => WishItem(w?.id ?? '', {
    ...?w?.data,
    'item': title.text,
    'need': need,
    'whenKind': whenKind,
    'due': due,
    'status': status,
    'parent': parent,
    'needs': needs,
    'waitFor': waitFor,
    'partsNone': partsNone && needs.isEmpty,
  });

  List<Widget> _readiness(BuildContext context) {
    final st = StoreScope.of(context);
    final r = readinessFor(st, widget.car.id, _asEdited());
    return [
      Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 4),
        child: Text(
          'Readiness: ${r.label.label}',
          style: TextStyle(color: readyColor(r.label)),
        ),
      ),
      for (final x in r.reasons)
        Text('· $x', style: const TextStyle(color: PL.muted, fontSize: 12)),
      for (final x in r.stale)
        Text(
          '· To review: $x',
          style: const TextStyle(color: PL.orange, fontSize: 12),
        ),
    ];
  }

  List<Widget> _needsSection(BuildContext context) {
    final st = StoreScope.of(context);
    final items = itemsById(st);
    final claims = claimsOf(st);
    final shelf = shelfById(st);
    return [
      SectionTitle(
        'Parts needed',
        trailing: TextButton.icon(
          icon: const Icon(Icons.add),
          label: const Text('Add'),
          onPressed: () => _addNeed(context, st),
        ),
      ),
      for (final (k, m) in needs.indexed)
        Builder(
          builder: (_) {
            final n = PartNeed(m);
            final s = needState(n, items, claims, shelf: shelf);
            return ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                s.met ? Icons.check_circle_outline : Icons.pending_outlined,
                color: s.met ? PL.green : PL.orange,
                size: 20,
              ),
              title: Text('${n.name}${n.qty > 1 ? ' × ${n.qty}' : ''}'),
              subtitle: Text(
                [
                  s.met
                      ? (n.items.isNotEmpty
                            ? '${s.inHand} in hand'
                            : n.shelf.isNotEmpty
                            ? 'on the shelf'
                            : 'workshop supplies it')
                      : s.why,
                  if (n.route.isNotEmpty) needRoutes[n.route] ?? '',
                  'fit: ${fitLabels[n.fit] ?? 'not checked'}',
                ].join(' · '),
              ),
              onTap: () => _editNeed(context, k),
              trailing: IconButton(
                tooltip: 'Remove',
                icon: const Icon(Icons.close),
                onPressed: () =>
                    setState(() => needs = [...needs]..removeAt(k)),
              ),
            );
          },
        ),
      if (needs.isEmpty)
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('No parts needed'),
          value: partsNone,
          onChanged: (v) => setState(() => partsNone = v),
        ),
    ];
  }

  String _nextNeedKey() {
    var n = 1;
    final used = {for (final m in needs) '${m['k']}'};
    while (used.contains('n$n')) {
      n++;
    }
    return 'n$n';
  }

  Future<void> _addNeed(BuildContext context, Store st) async {
    final how = await showDialog<String>(
      context: context,
      builder: (d) => SimpleDialog(
        title: const Text('Add a part needed'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(d, 'inv'),
            child: const Text('A part I have (inventory)'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(d, 'shelf'),
            child: const Text('Something on the shelf'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(d, 'name'),
            child: const Text('Just a name (to buy or find)'),
          ),
        ],
      ),
    );
    if (how == null || !context.mounted) return;
    if (how == 'inv') {
      // Groups of identical pieces in hand; taking some never asks which.
      final free = [
        for (final i in st.items)
          if (inHandStates.contains(i.state) || i.state == 'Ordered') i,
      ];
      final g = await showDialog<List<Item>>(
        context: context,
        builder: (d) => SimpleDialog(
          title: const Text('Which part?'),
          children: [
            for (final g in groupItems(free))
              SimpleDialogOption(
                onPressed: () => Navigator.pop(d, g),
                child: Text(
                  '${groupName(g)}${g.length > 1 ? ' × ${g.length}' : ''}'
                  '${g.first.partNo.isEmpty ? '' : ' · ${g.first.partNo}'}'
                  ' · ${groupCounts(g)}',
                ),
              ),
          ],
        ),
      );
      if (g == null || !context.mounted) return;
      var n = 1;
      if (g.length > 1) {
        final c = await showDialog<int>(
          context: context,
          builder: (d) => SimpleDialog(
            title: Text('How many of ${g.length}?'),
            children: [
              for (var k = 1; k <= g.length && k <= 20; k++)
                SimpleDialogOption(
                  onPressed: () => Navigator.pop(d, k),
                  child: Text('$k'),
                ),
            ],
          ),
        );
        if (c == null) return;
        n = c;
      }
      // Pieces not claimed by another active need first.
      final claims = claimsOf(st);
      final pick = [...g]
        ..sort(
          (a, b) =>
              (claims[a.id]?.length ?? 0).compareTo(claims[b.id]?.length ?? 0),
        );
      setState(() {
        needs = [
          ...needs,
          PartNeed({
            'k': _nextNeedKey(),
            'name': g.first.name,
            'partNo': g.first.partNo,
            'qty': n,
            'items': [for (final i in pick.take(n)) i.id],
          }).toMap(),
        ];
      });
      return;
    }
    if (how == 'shelf') {
      final x = await showDialog<ShelfItem>(
        context: context,
        builder: (d) => SimpleDialog(
          title: const Text('Which shelf item?'),
          children: [
            for (final x in st.shelf)
              if (!x.isUsedUp)
                SimpleDialogOption(
                  onPressed: () => Navigator.pop(d, x),
                  child: Text(x.name),
                ),
          ],
        ),
      );
      if (x == null) return;
      setState(() {
        needs = [
          ...needs,
          PartNeed({'k': _nextNeedKey(), 'name': x.name, 'shelf': x.id})
              .toMap(),
        ];
      });
      return;
    }
    final name = await askText(context, 'Part needed', '');
    if (name == null || name.trim().isEmpty) return;
    setState(() {
      needs = [
        ...needs,
        PartNeed({'k': _nextNeedKey(), 'name': name.trim()}).toMap(),
      ];
    });
  }

  /// Route and fit of a need (physical availability and technical
  /// suitability stay apart).
  Future<void> _editNeed(BuildContext context, int k) async {
    var m = {...needs[k]};
    await showDialog<void>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, set) => AlertDialog(
          title: Text('${m['name']}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('How it comes', style: TextStyle(color: PL.muted)),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final e in needRoutes.entries)
                      ChoiceChip(
                        label: Text(e.value),
                        selected: '${m['route'] ?? ''}' == e.key,
                        onSelected: (_) =>
                            set(() => m = {...m, 'route': e.key}),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text('Does it fit?', style: TextStyle(color: PL.muted)),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final e in fitLabels.entries)
                      ChoiceChip(
                        label: Text(e.value),
                        selected: '${m['fit'] ?? ''}' == e.key,
                        onSelected: (_) => set(() => m = {...m, 'fit': e.key}),
                      ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d),
              child: const Text('Done'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    setState(() => needs = [...needs]..[k] = PartNeed(m).toMap());
  }

  List<Widget> _waitsSection(BuildContext context) {
    final st = StoreScope.of(context);
    final wishes = st.wishOf(widget.car.id);
    final notes = st.notesOf(widget.car.id);
    String name(Map<String, dynamic> x) => x['kind'] == 'note'
        ? notes.where((n) => n.id == x['id']).firstOrNull?.title ??
              '(entry no longer there)'
        : wishes.where((o) => o.id == x['id']).firstOrNull?.title ??
              '(item no longer there)';
    return [
      SectionTitle(
        'Waits for',
        trailing: TextButton.icon(
          icon: const Icon(Icons.add_link),
          label: const Text('Add'),
          onPressed: () => _addWait(context, st),
        ),
      ),
      if (waitFor.isNotEmpty)
        Wrap(
          spacing: 6,
          children: [
            for (final (k, x) in waitFor.indexed)
              InputChip(
                avatar: Icon(
                  x['kind'] == 'note' ? Icons.search : Icons.build_outlined,
                  size: 16,
                ),
                label: Text(name(x)),
                onDeleted: () =>
                    setState(() => waitFor = [...waitFor]..removeAt(k)),
              ),
          ],
        ),
    ];
  }

  Future<void> _addWait(BuildContext context, Store st) async {
    final wishes = st.wishOf(widget.car.id);
    final have = {for (final x in waitFor) '${x['id']}'};
    final picked = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (d) => SimpleDialog(
        title: const Text('Waits for…'),
        children: [
          for (final n in st.notesOf(widget.car.id))
            if (n.status == 'Open' && !have.contains(n.id))
              SimpleDialogOption(
                onPressed: () => Navigator.pop(d, {'kind': 'note', 'id': n.id}),
                child: Text('${n.kind}: ${n.title}'),
              ),
          for (final o in wishes)
            if (o.active && o.id != w?.id && !have.contains(o.id))
              SimpleDialogOption(
                onPressed: () => Navigator.pop(d, {'kind': 'wish', 'id': o.id}),
                child: Text(o.title),
              ),
        ],
      ),
    );
    if (picked == null || !context.mounted) return;
    // Refuse a loop (A↔B, A→B→C→A, or through milestone order).
    if (picked['kind'] == 'wish' &&
        w != null &&
        waitCycle(
          w!.id,
          ['${picked['id']}'],
          [
            for (final o in wishes)
              if (o.id == w!.id) _asEdited() else o,
          ],
        )) {
      return snack(
        context,
        'That would make a loop: it already waits for this item.',
      );
    }
    setState(() => waitFor = [...waitFor, picked]);
  }

  /// A merged item: where it went, and undo.
  List<Widget> _mergedBanner(BuildContext context) {
    if (w == null || !w!.merged) return const [];
    final st = StoreScope.of(context);
    final into = st
        .wishOf(widget.car.id)
        .where((x) => x.id == w!.mergedInto)
        .firstOrNull;
    return [
      Card(
        child: ListTile(
          leading: const Icon(Icons.call_merge, color: PL.yellow),
          title: Text('Merged into ${into?.title ?? 'another item'}'),
          subtitle: Text(
            'Kept for its history and source; not in To do or progress.'
            '${w!.data['merged'] == null ? '' : ' Since ${w!.data['merged']}.'}',
          ),
          trailing: TextButton(
            onPressed: () async {
              if (await undoCombineFlow(context, st, widget.car.id, w!) &&
                  context.mounted) {
                Navigator.pop(context);
              }
            },
            child: const Text('Undo'),
          ),
        ),
      ),
    ];
  }

  /// What was combined into this item, with links to the budget lines and
  /// Work done records that came with it (audit ARC-14). Display only.
  List<Widget> _combinedFrom(BuildContext context) {
    if (w == null) return const [];
    final from = combinedFrom(w!);
    if (from.isEmpty) return const [];
    final st = StoreScope.of(context);
    final car = widget.car;
    return [
      const Padding(
        padding: EdgeInsets.only(top: 8),
        child: Text('Combined from', style: TextStyle(color: PL.muted)),
      ),
      for (final f in from) ...[
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.call_merge, size: 18),
          title: Text(f.title.isEmpty ? 'An item' : f.title),
          subtitle: f.when.isEmpty ? null : Text('Combined ${f.when}'),
          onTap: () {
            final x = st.wishOf(car.id).where((x) => x.id == f.id).firstOrNull;
            if (x != null) openPage(context, WishEditor(car: car, item: x));
          },
        ),
        if (st.budgetOf(car.id).where((b) => b.id == f.budget).firstOrNull
            case final b?)
          ListTile(
            dense: true,
            contentPadding: const EdgeInsets.only(left: 32),
            leading: const Icon(
              Icons.account_balance_wallet_outlined,
              size: 18,
            ),
            title: Text('Budget line: ${b.item}'),
            subtitle: const Text('Counted once, on the budget line'),
            onTap: () => openPage(context, BudgetEditor(car: car, budget: b)),
          ),
        if (st.jobsOf(car.id).where((j) => j.id == f.job).firstOrNull
            case final j?)
          ListTile(
            dense: true,
            contentPadding: const EdgeInsets.only(left: 32),
            leading: const Icon(Icons.build_outlined, size: 18),
            title: Text('Work done: ${j.title}'),
            onTap: () => openPage(context, JobEditor(car: car, job: j)),
          ),
      ],
    ];
  }

  /// A package: its tasks, and the suggestion to close it when all are done.
  List<Widget> _packageTasks(BuildContext context) {
    if (w == null) return const [];
    final st = StoreScope.of(context);
    final kids = childrenOf(st.wishOf(widget.car.id))[w!.id] ?? const [];
    if (kids.isEmpty) return const [];
    final done = kids.where((k) => k.status == 'Done').length;
    return [
      Text(
        'Tasks in this package ($done of ${kids.length} done)',
        style: const TextStyle(color: PL.muted),
      ),
      for (final k in kids)
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          leading: Icon(
            k.status == 'Done'
                ? Icons.check_box
                : Icons.check_box_outline_blank,
            size: 18,
          ),
          title: Text(k.title),
          subtitle: Text(k.status),
          onTap: () => openPage(context, WishEditor(car: widget.car, item: k)),
        ),
      if (suggestPackageDone(w!, kids) && status != 'Done')
        Card(
          child: ListTile(
            title: const Text('All tasks are done or dropped.'),
            subtitle: const Text('Mark the package Done? (Save to keep it.)'),
            trailing: TextButton(
              onPressed: () => setState(() => status = 'Done'),
              child: const Text('Mark Done'),
            ),
          ),
        ),
      const Divider(height: 24),
    ];
  }

  bool _hasJobs(BuildContext context) =>
      w != null &&
      (childrenOf(
            StoreScope.of(context).wishOf(widget.car.id),
          )[w!.id]?.isNotEmpty ??
          false);

  /// Which job or project this item sits inside (any depth).
  List<Widget> _partOf(BuildContext context) {
    if (w?.merged ?? false) return const [];
    final st = StoreScope.of(context);
    final choices = parentChoices(w, st.wishOf(widget.car.id));
    if (choices.isEmpty && parent.isEmpty) return const [];
    final ids = {for (final c in choices) c.id};
    return [
      DropdownButtonFormField<String>(
        initialValue: ids.contains(parent) ? parent : '',
        isExpanded: true,
        decoration: const InputDecoration(
          labelText: 'Inside a project or larger job (optional)',
        ),
        items: [
          const DropdownMenuItem(value: '', child: Text('None')),
          for (final c in choices)
            DropdownMenuItem(
              value: c.id,
              child: Text(
                pathOf(c, st.wishOf(widget.car.id)),
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        onChanged: (x) => setState(() => parent = x ?? ''),
      ),
    ];
  }

  /// Other active planned-work items on the chosen budget line: usually
  /// the same work recorded twice. Offers to delete the other one (with a
  /// confirmation); nothing happens on its own.
  List<Widget> _sameBudget(BuildContext context) {
    if (budget.isEmpty) return const [];
    final st = StoreScope.of(context);
    final others = [
      for (final o in st.wishOf(widget.car.id))
        if (o.budget == budget && o.active && o.id != w?.id) o,
    ];
    if (others.isEmpty) return const [];
    return [
      const Padding(
        padding: EdgeInsets.only(top: 8),
        child: Text(
          'This budget line is also on another planned-work item. Several '
          'items may share one budget line; its amount counts once.',
          style: TextStyle(color: PL.yellow, fontSize: 12),
        ),
      ),
      for (final o in others)
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text(o.title),
          subtitle: Text(o.status),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    // Simple by default (owner 2026-12-08): what, how needed, why, note,
    // status. The rest waits behind Settings > Show everything; hidden
    // fields keep their values.
    final all = st.showAll;
    final budgets = st
        .budgetOf(widget.car.id)
        .where((b) => !b.cancelled || b.id == budget)
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(w == null ? 'Add to wishlist' : 'Wishlist'),
        actions: [
          if (w != null)
            IconButton(
              tooltip: 'Ask an AI about this',
              icon: const Icon(Icons.auto_awesome),
              onPressed: () => openPage(
                context,
                AskAiPage(
                  car: widget.car,
                  system: systemOf('', '${w!.title} ${w!.parts}') == 'General'
                      ? null
                      : systemOf('', '${w!.title} ${w!.parts}'),
                  from: 'Wishlist: ${w!.title}',
                  focus: [
                    'Wishlist line: ${w!.title}',
                    if (w!.must) 'Must do',
                    if (w!.why.isNotEmpty) 'Why: ${w!.why}',
                    if (w!.parts.isNotEmpty) 'Parts: ${w!.parts}',
                    if (w!.note.isNotEmpty) 'Note: ${w!.note}',
                  ].join('\n'),
                ),
              ),
            ),
          if (w != null)
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                if (!await confirm(context, 'Delete this item?', w!.title)) {
                  return;
                }
                if (!context.mounted) return;
                st.deleteWish(widget.car.id, w!);
                Navigator.pop(context);
              },
            ),
          TextButton(onPressed: _save, child: const Text('Save')),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ..._mergedBanner(context),
          ..._packageTasks(context),
          ..._combinedFrom(context),
          tf(title, 'Job, part or upgrade', autofocus: w == null),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: [
              for (final e in needLevels.entries)
                ButtonSegment(value: e.key, label: Text(e.value)),
            ],
            selected: {need},
            showSelectedIcon: false,
            onSelectionChanged: (v) => setState(() => need = v.first),
          ),
          if (all) ..._timing(context),
          tf(why, 'Why', lines: 3),
          if (all) ..._readiness(context),
          if (all) ..._needsSection(context),
          if (all || parts.text.isNotEmpty) tf(parts, 'Parts notes', lines: 2),
          if (all || parent.isNotEmpty || project || waitFor.isNotEmpty)
            ..._waitsSection(context),
          tf(note, 'Note', lines: 4),
          // Photos while it is planned or under way (owner 2026-12-15);
          // recording it as Work done carries them over.
          JobPhotos(
            car: widget.car,
            ids: photos,
            caption: () => title.text,
            onChanged: (v) => setState(() => photos = v),
          ),
          // Paid ahead for this work (owner 2026-12-19); recording it as
          // Work done moves them there.
          WishCosts(
            car: widget.car,
            wishId: w?.id ?? '',
            lines: lines,
            onChanged: (v) => setState(() => lines = v),
          ),
          const SizedBox(height: 8),
          const Text('Status', style: TextStyle(color: PL.muted)),
          const SizedBox(height: 6),
          ChoiceRow(wishStatuses, status, (v) => setState(() => status = v)),
          if (all || budget.isNotEmpty)
            DropdownButtonFormField<String>(
              initialValue: budget,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Budget line (optional)',
              ),
              items: [
                const DropdownMenuItem(value: '', child: Text('None')),
                for (final b in budgets)
                  DropdownMenuItem(
                    value: b.id,
                    child: Text(b.item, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (x) => setState(() => budget = x ?? ''),
            ),
          ..._sameBudget(context),
          // Projects and jobs inside jobs, in the simple view too (owner
          // 2026-12-19).
          ..._partOf(context),
          if (parent.isEmpty &&
              !(w?.merged ?? false) &&
              (all || project || _hasJobs(context)))
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('This is a project'),
              subtitle: const Text(
                'Big or small (a restoration, a recolour). Its jobs are the '
                'milestones; progress = done days ÷ all days',
              ),
              value: project,
              onChanged: (v) => setState(() => project = v),
            ),
          if (project && parent.isEmpty)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Jobs in order'),
              subtitle: const Text('Each job waits for the earlier ones'),
              value: sequential,
              onChanged: (v) => setState(() => sequential = v),
            ),
          if (all && parent.isEmpty && !(w?.merged ?? false) && !project)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Workshop visit'),
              subtitle: const Text(
                'A package of work done in one visit; put tasks in it with '
                '"Part of a larger job"',
              ),
              value: visit,
              onChanged: (v) => setState(() => visit = v),
            ),
          if (parent.isNotEmpty)
            tf(
              effort,
              'Days it takes (optional)',
              kb: const TextInputType.numberWithOptions(decimal: true),
              help:
                  'Length of its bar on the timeline and its weight in '
                  'progress; empty = 1 day',
            ),
          if (all && w != null && !w!.merged)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                icon: const Icon(Icons.compare_arrows),
                label: const Text('Compare with another item…'),
                onPressed: () async {
                  final o = await pickOtherWish(
                    context,
                    w!,
                    st.wishOf(widget.car.id),
                  );
                  if (o == null || !context.mounted) return;
                  await reviewPair(context, widget.car, w!, o);
                  if (context.mounted) Navigator.pop(context);
                },
              ),
            ),
          if (w != null && w!.job.isNotEmpty)
            if (StoreScope.of(context)
                    .jobsOf(widget.car.id)
                    .where((j) => j.id == w!.job)
                    .firstOrNull
                case final j?)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.build_circle, color: PL.green),
                title: Text('Work done: ${j.title}'),
                subtitle: Text(
                  j.tarih.isEmpty ? 'Date not known' : fmtD(j.tarih),
                ),
                onTap: () =>
                    openPage(context, JobEditor(car: widget.car, job: j)),
              ),
          if (w != null && w!.from.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                'From ${w!.from}',
                style: const TextStyle(color: PL.muted, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }
}

// ---------------- paste a whole record ----------------

const recordSources = ['ChatGPT', 'Gemini', 'Claude', 'Me'];

class PasteRecordPage extends StatefulWidget {
  final Car car;
  const PasteRecordPage({super.key, required this.car});
  @override
  State<PasteRecordPage> createState() => _PasteRecordPageState();
}

class _PasteRecordPageState extends State<PasteRecordPage> {
  final text = TextEditingController();
  String from = 'ChatGPT';
  final on = {
    'build': true,
    'notes': true,
    'wish': true,
    'jobs': true,
    'spares': true,
  };
  bool busy = false;
  String _parsedFor = '';
  RecordImport? _raw;

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final car = widget.car;
    if (_raw == null || _parsedFor != text.text) {
      _parsedFor = text.text;
      _raw = parseRecord(text.text);
    }
    final raw = _raw!;
    final rec = withoutKnown(
      raw,
      notes: [for (final n in st.notesOf(car.id)) (n.kind, n.title)],
      wish: [for (final w in st.wishOf(car.id)) w.title],
      jobs: [
        for (final j in st.jobsOf(car.id)) (j.tarih, j.title, j.src == 'xlsx'),
      ],
      parts: [
        for (final p in st.parts.where((p) => p.carId == car.id))
          '${p.name}${p.partNo}',
      ],
      build: [for (final b in st.buildOf(car.id)) '${b.unit}|${b.name}'],
    );
    final pick = rec.copyWith(
      build: on['build']! ? null : const [],
      notes: on['notes']! ? null : const [],
      wish: on['wish']! ? null : const [],
      jobs: on['jobs']! ? null : const [],
      spares: on['spares']! ? null : const [],
    );
    int nk(String k) => rec.notes.where((n) => n['kind'] == k).length;
    Widget row(String key, String title, int n, int had, String what) =>
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: on[key]! && n > 0,
          onChanged: n == 0 ? null : (v) => setState(() => on[key] = v),
          title: Text('$title: $n new'),
          subtitle: Text(
            [
              what,
              if (had > n) '${had - n} already in the app',
            ].where((s) => s.isNotEmpty).join(' · '),
          ),
        );
    final total =
        pick.build.length +
        pick.notes.length +
        pick.wish.length +
        pick.jobs.length +
        pick.spares.length;
    return Scaffold(
      appBar: AppBar(title: Text('Paste a record · ${car.name}')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Paste the whole vehicle record from a chat. Each part goes to '
            'its place: build sheet, notebook (decisions, diagnostics, open '
            'questions), wishlist, jobs and spare parts on the shelf. Things '
            'the app already has are left out, so pasting again is safe.',
            style: TextStyle(color: PL.muted),
          ),
          const SizedBox(height: 12),
          const Text('Where it came from', style: TextStyle(color: PL.muted)),
          const SizedBox(height: 6),
          ChoiceRow(recordSources, from, (v) => setState(() => from = v)),
          TextField(
            controller: text,
            minLines: 6,
            maxLines: 14,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Paste here',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 8),
          if (raw.isEmpty && text.text.trim().isNotEmpty)
            const Text('Nothing recognised yet.'),
          if (!raw.isEmpty) ...[
            row(
              'build',
              'Build sheet',
              rec.build.length,
              raw.build.length,
              [
                'parts fitted, off the car or spare',
                if (rec.build.any((r) => r[unclearKey] == true))
                  '${rec.build.where((r) => r[unclearKey] == true).length} '
                      'with an unclear status, set to Fitted: check them',
              ].join(' · '),
            ),
            row(
              'notes',
              'Notebook',
              rec.notes.length,
              raw.notes.length,
              '${nk('Decision')} decisions, ${nk('Diagnostic')} diagnostics, '
                  '${nk('Question')} open questions',
            ),
            row(
              'wish',
              'Wishlist',
              rec.wish.length,
              raw.wish.length,
              '${rec.wish.where((w) => w['must'] == true).length} must do',
            ),
            row(
              'jobs',
              'Work done',
              rec.jobs.length,
              raw.jobs.length,
              'jobs on or a day next to an Excel job are left out',
            ),
            row(
              'spares',
              'Spare parts on the shelf',
              rec.spares.length,
              raw.spares.length,
              raw.otherParts > 0
                  ? '${raw.otherParts} bought-and-fitted or not-yet-bought '
                        'rows left out'
                  : '',
            ),
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(
                'Maintenance intervals and sources are not imported: the '
                'maintenance plan comes from your workbook.',
                style: TextStyle(color: PL.muted, fontSize: 12),
              ),
            ),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: total == 0 || busy
                ? null
                : () async {
                    setState(() => busy = true);
                    await st.addRecord(car.id, pick, from);
                    if (context.mounted) {
                      snack(context, 'Added $total entries');
                      Navigator.pop(context);
                    }
                  },
            child: Text('Add $total'),
          ),
        ],
      ),
    );
  }
}
