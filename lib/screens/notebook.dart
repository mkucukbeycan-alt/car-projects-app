// A car's notebook (decisions, diagnostics, open questions, notes), its
// wishlist, and pasting a whole vehicle record from a chat.
import 'package:garage_money/garage_money.dart' show todayStr;
import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../models.dart';
import '../record.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'build_sheet.dart' show confidenceColor;

Color noteColor(String kind) => switch (kind) {
  'Decision' => PL.blue,
  'Diagnostic' => PL.orange,
  'Question' => PL.yellow,
  'Change' => PL.purple,
  _ => PL.muted,
};

String _kindLabel(String k) => switch (k) {
  'Decision' => 'Decisions',
  'Diagnostic' => 'Diagnostics',
  'Question' => 'Questions',
  'Change' => 'Changes',
  _ => 'Notes',
};

// ---------------- notebook ----------------

class NotebookTab extends StatefulWidget {
  final Car car;
  const NotebookTab({super.key, required this.car});
  @override
  State<NotebookTab> createState() => _NotebookTabState();
}

class _NotebookTabState extends State<NotebookTab> {
  String kind = ''; // '' = all
  bool openOnly = false;

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final all = st.notesOf(widget.car.id);
    final list = all
        .where((n) => kind.isEmpty || n.kind == kind)
        .where((n) => !openOnly || n.open)
        .toList();
    final open = list.where((n) => n.open).toList();
    final settled = list.where((n) => !n.open).toList();
    Widget chip(String label, bool on, VoidCallback tap, [Color? c]) =>
        FilterChip(
          label: Text(label),
          selected: on,
          selectedColor: (c ?? PL.red).withValues(alpha: .25),
          onSelected: (_) => tap(),
        );
    return ListView(
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
          child: Wrap(
            spacing: 22,
            runSpacing: 10,
            children: [
              Stat(
                '${all.where((n) => n.kind == 'Decision').length}',
                'Decisions',
                color: PL.blue,
              ),
              Stat(
                '${all.where((n) => n.open).length}',
                'Open',
                color: PL.yellow,
              ),
              Stat('${all.length}', 'Entries', size: 20),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              chip('All', kind.isEmpty, () => setState(() => kind = '')),
              for (final k in noteKinds)
                chip(
                  '${_kindLabel(k)} · ${all.where((n) => n.kind == k).length}',
                  kind == k,
                  () => setState(() => kind = kind == k ? '' : k),
                  noteColor(k),
                ),
              chip(
                'Open only',
                openOnly,
                () => setState(() => openOnly = !openOnly),
                PL.yellow,
              ),
              ActionChip(
                avatar: const Icon(Icons.content_paste, size: 16),
                label: const Text('Paste a record'),
                onPressed: () =>
                    openPage(context, PasteRecordPage(car: widget.car)),
              ),
            ],
          ),
        ),
        if (open.isNotEmpty) SectionTitle('Open (${open.length})'),
        ..._grouped(open),
        if (settled.isNotEmpty) SectionTitle('Settled (${settled.length})'),
        for (final n in settled) _NoteTile(car: widget.car, n: n),
        if (all.isEmpty)
          const Empty(
            'Nothing in the notebook yet. Add a decision or a finding with '
            'the + button, or paste a vehicle record from a chat.',
          ),
      ],
    );
  }

  /// Open entries grouped by system, so questions about one area sit
  /// together.
  List<Widget> _grouped(List<NoteEntry> list) {
    final g = <String, List<NoteEntry>>{};
    for (final n in list) {
      g.putIfAbsent(n.group, () => []).add(n);
    }
    return [
      for (final e in g.entries) ...[
        if (e.key.isNotEmpty && g.length > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
            child: Text(
              e.key,
              style: const TextStyle(color: PL.muted, fontSize: 12),
            ),
          ),
        for (final n in e.value) _NoteTile(car: widget.car, n: n),
      ],
    ];
  }
}

class _NoteTile extends StatelessWidget {
  final Car car;
  final NoteEntry n;
  const _NoteTile({required this.car, required this.n});

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () => openPage(context, NoteEditor(car: car, note: n)),
    child: Container(
      padding: const EdgeInsets.fromLTRB(0, 8, 16, 8),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: PL.border)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(width: 4, height: 40, color: noteColor(n.kind)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(n.title, maxLines: 3, overflow: TextOverflow.ellipsis),
                if (n.why.isNotEmpty || n.outcome.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      n.kind == 'Decision' ? n.why : n.outcome,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: PL.muted),
                    ),
                  ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Pill(n.kind, noteColor(n.kind)),
                    if (n.confidence != 'Unknown')
                      Pill(n.confidence, confidenceColor(n.confidence)),
                    Text(
                      [
                        if (n.tarih.isNotEmpty) fmtD(n.tarih),
                        if (n.group.isNotEmpty && n.kind != 'Question') n.group,
                        if (n.from.isNotEmpty) 'from ${n.from}',
                      ].join(' · '),
                      style: const TextStyle(fontSize: 11, color: PL.muted),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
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
  late final why = TextEditingController(text: n?.why);
  late final alt = TextEditingController(text: n?.alt);
  late final outcome = TextEditingController(text: n?.outcome);
  late final from = TextEditingController(text: n?.from);

  void _save() {
    if (title.text.trim().isEmpty) return snack(context, 'Write what it is.');
    final st = StoreScope.of(context);
    st.saveDoc(st.notesRef(widget.car.id), {
      'kind': kind,
      'tarih': date,
      'title': title.text,
      'group': group.text,
      'why': why.text,
      'alt': alt.text,
      'outcome': outcome.text,
      'confidence': confidence,
      'status': status,
      'from': from.text,
      'src': n?.src,
    }, id: n?.id);
    Navigator.pop(context);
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
                  final p = await pickDate(context, date);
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
          tf(group, 'System or area (optional)', help: 'e.g. Battery, Cooling'),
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
    final all = st.wishOf(car.id);
    final open = all.where((w) => w.status == 'Open');
    final must = open.where((w) => w.must).toList();
    final nice = open.where((w) => !w.must).toList();
    final closed = all.where((w) => w.status != 'Open').toList();
    return ListView(
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
          child: Wrap(
            spacing: 22,
            runSpacing: 10,
            children: [
              Stat('${must.length}', 'Must do', color: PL.red),
              Stat('${nice.length}', 'Nice to have', color: PL.blue),
              Stat(
                '${all.where((w) => w.status == 'Done').length}',
                'Done',
                color: PL.green,
                size: 20,
              ),
            ],
          ),
        ),
        if (must.isNotEmpty) const SectionTitle('Must do'),
        for (final w in must) _WishTile(car: car, w: w),
        if (nice.isNotEmpty) const SectionTitle('Nice to have'),
        for (final w in nice) _WishTile(car: car, w: w),
        if (closed.isNotEmpty) const SectionTitle('Done or dropped'),
        for (final w in closed) _WishTile(car: car, w: w),
        if (all.isEmpty)
          const Empty(
            'No wishlist yet. Add planned work with the + button, or paste a '
            'vehicle record in the Notebook tab.',
          ),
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
    final closed = w.status != 'Open';
    return ListTile(
      onTap: () => openPage(context, WishEditor(car: car, item: w)),
      leading: Checkbox(
        value: w.status == 'Done',
        onChanged: (v) =>
            st.setWishStatus(car.id, w, v == true ? 'Done' : 'Open'),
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
      subtitle: Text(
        [
          if (w.why.isNotEmpty) w.why,
          if (w.parts.isNotEmpty) 'Parts: ${w.parts}',
          if (w.status == 'Dropped') 'Dropped',
        ].join('\n'),
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 12),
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
  const WishEditor({super.key, required this.car, this.item});
  @override
  State<WishEditor> createState() => _WishEditorState();
}

class _WishEditorState extends State<WishEditor> {
  late final w = widget.item;
  late final title = TextEditingController(text: w?.title);
  late final why = TextEditingController(text: w?.why);
  late final parts = TextEditingController(text: w?.parts);
  late final note = TextEditingController(text: w?.note);
  late bool must = w?.must ?? false;
  late String status = w?.status ?? 'Open';
  late String budget = w?.budget ?? '';

  void _save() {
    if (title.text.trim().isEmpty) return snack(context, 'Name the job.');
    final st = StoreScope.of(context);
    st.saveWish(widget.car.id, {
      'title': title.text,
      'must': must,
      'why': why.text,
      'parts': parts.text,
      'note': note.text,
      'status': status,
      'budget': budget,
      'from': w?.from,
      'src': w?.src,
      'ord': w?.ord ?? DateTime.now().millisecondsSinceEpoch,
    }, id: w?.id);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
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
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                if (!await confirm(context, 'Delete this item?', w!.title)) {
                  return;
                }
                if (!context.mounted) return;
                st.deleteDoc(st.wishRef(widget.car.id), w!.id);
                Navigator.pop(context);
              },
            ),
          TextButton(onPressed: _save, child: const Text('Save')),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          tf(title, 'Job, part or upgrade', autofocus: w == null),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Must do'),
            subtitle: const Text('Off: nice to have'),
            value: must,
            onChanged: (v) => setState(() => must = v),
          ),
          tf(why, 'Why', lines: 3),
          tf(parts, 'Parts needed', lines: 3),
          tf(note, 'Note', lines: 4),
          const Text('Status', style: TextStyle(color: PL.muted)),
          const SizedBox(height: 6),
          ChoiceRow(wishStatuses, status, (v) => setState(() => status = v)),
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
              'parts fitted, off the car or spare',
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
              'jobs on a day the Excel already covers are left out',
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
