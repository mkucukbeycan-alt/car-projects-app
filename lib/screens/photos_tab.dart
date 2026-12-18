// A car's photos: quick capture (what it shows + which system, then shoot),
// and every photo by month, filterable by kind, system and words.
import 'package:material_ui/material_ui.dart';

import '../hdate.dart';
import '../models.dart';
import '../store.dart';
import '../systems.dart';
import '../theme.dart';
import '../widgets.dart';
import 'build_sheet.dart';
import '../format.dart';
import 'car_photos.dart';
import 'inventory.dart' show pickBuildPosition;
import 'job_photos.dart' show pickJobFor;

/// What a quick photo can be evidence of.
const quickRoles = [
  'Part identification',
  'Condition',
  'Before',
  'During',
  'After',
  'Installation proof',
  'Part number',
];

/// Three taps: what it proves, which system, shoot. The part, its number
/// and a note are optional. One photo is then found in the gallery, under
/// its system, on the part and in the timeline, without copies.
Future<void> quickPhoto(
  BuildContext context,
  Car car, {
  BuildItem? part,
}) async {
  final st = StoreScope.of(context);
  var role = 'During';
  var system = part?.system ?? '';
  BuildItem? item = part;
  final caption = TextEditingController();
  final partNo = TextEditingController(text: part?.number ?? '');
  final note = TextEditingController();
  final parts = st.buildAllOf(car.id);
  final go = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          16 + MediaQuery.of(c).viewInsets.bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('PHOTO EVIDENCE', style: PL.heading(20)),
              Text(car.title, style: TextStyle(color: PL.muted, fontSize: 13)),
              const SizedBox(height: 10),
              // Simple by default (owner 2026-12-08): capture first,
              // purpose and component later or never.
              if (st.showAll) ...[
                const Text('Purpose'),
                const SizedBox(height: 6),
                ChoiceRow(quickRoles, role, (v) => set(() => role = v)),
                const Text('Component'),
                const SizedBox(height: 6),
                if (item != null)
                  InputChip(
                    avatar: Icon(systemIcons[item!.system], size: 16),
                    label: Text(item!.name),
                    onDeleted: () => set(() => item = null),
                  )
                else
                  Autocomplete<BuildItem>(
                    displayStringForOption: (b) => b.name,
                    optionsBuilder: (v) {
                      final t = v.text.trim();
                      if (t.isEmpty) return const [];
                      return parts
                          .where(
                            (b) => matchesQuery(t, [b.name, b.unit, b.number]),
                          )
                          .take(12);
                    },
                    onSelected: (b) => set(() {
                      item = b;
                      system = b.system;
                      if (partNo.text.isEmpty) partNo.text = b.number;
                    }),
                    fieldViewBuilder: (c, ctl, focus, done) => TextField(
                      controller: ctl,
                      focusNode: focus,
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        hintText: 'Find the part on the build sheet (optional)',
                        isDense: true,
                      ),
                    ),
                  ),
                const SizedBox(height: 10),
                const Text('System'),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final s in systems)
                      ChoiceChip(
                        avatar: Icon(systemIcons[s], size: 16),
                        label: Text(s),
                        selected: system == s,
                        onSelected: (_) =>
                            set(() => system = system == s ? '' : s),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: caption,
                decoration: const InputDecoration(
                  labelText: 'What is it? (optional)',
                  hintText: 'e.g. engine mounts',
                ),
              ),
              TextField(
                controller: partNo,
                decoration: const InputDecoration(
                  labelText: 'Part number (optional)',
                  hintText: 'as stamped or on the label',
                ),
              ),
              TextField(
                controller: note,
                minLines: 1,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Notes (optional)',
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      icon: const Icon(Icons.photo_camera),
                      label: const Text('Take photo'),
                      onPressed: () => Navigator.pop(c, 'camera'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.photo_library_outlined),
                      label: const Text('From gallery (many)'),
                      onPressed: () => Navigator.pop(c, 'gallery'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
  if (go == null || !context.mounted) return;
  await addPhoto(
    context,
    st,
    car,
    role: role,
    system: system,
    caption: caption.text.trim(),
    items: [if (item != null) item!.id],
    partNo: partNo.text.trim(),
    note: note.text.trim(),
    camera: go == 'camera',
    many: go == 'gallery',
  );
}

/// A photo's system: picked on the photo, else that of the first part in it.
String photoSystem(CarPhoto p, Map<String, BuildItem> parts) =>
    p.system.isNotEmpty
    ? p.system
    : p.items.map((i) => parts[i]?.system).nonNulls.firstOrNull ?? '';

class PhotosTab extends StatefulWidget {
  final Car car;
  const PhotosTab({super.key, required this.car});
  @override
  State<PhotosTab> createState() => _PhotosTabState();
}

/// One day of photos in the gallery. [day] is the stored date ('' when
/// none), [label] what the header says.
class _Day {
  final String day, label;
  final List<CarPhoto> photos;
  _Day(this.day, this.label, this.photos);
}

/// One month of photos, its days newest first.
class _Month {
  final String label;
  final List<_Day> days;
  _Month(this.label, this.days);
  Iterable<CarPhoto> get photos => days.expand((d) => d.photos);
  int get count => days.fold(0, (n, d) => n + d.photos.length);
}

class _PhotosTabState extends State<PhotosTab> {
  String role = ''; // purpose filter, '' = any

  /// Which photos: 'todo' (still to sort), 'done' or 'all'. null = To sort
  /// while any are left, else all (v0.31.0, owner 2026-12-12: with 500
  /// photos he could not tell which ones he had already done).
  String? view;
  String sys = '';
  String q = '';

  /// Choosing several photos (v0.30.0, owner 2026-12-12: 500+ Mustang
  /// photos): a long press starts it, taps then tick and untick.
  bool picking = false;
  final sel = <String>{};

  final scroll = ScrollController();
  final topKey = GlobalKey();

  /// The fast scroller's handle is being dragged.
  bool dragging = false;

  static const _monthH = 52.0, _dayH = 34.0, _gap = 6.0, _maxTile = 150.0;

  static const _months = [
    'January', 'February', 'March', 'April', 'May', 'June', 'July', //
    'August', 'September', 'October', 'November', 'December',
  ];
  static const _wd = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  String _month(String d) {
    if (d.length == 4) return d; // year only
    if (d.length < 7) return 'No date';
    final m = int.tryParse(d.substring(5, 7)) ?? 0;
    return m < 1 || m > 12 ? d : '${_months[m - 1]} ${d.substring(0, 4)}';
  }

  String _dayLabel(String d) {
    if (d.length < 10) {
      return d.length == 7 ? 'Month only, no day' : 'No day';
    }
    final t = DateTime.tryParse(d.substring(0, 10));
    if (t == null) return d;
    return '${_wd[t.weekday - 1]} ${t.day} ${_months[t.month - 1].substring(0, 3)}';
  }

  /// Photos still to sort: not linked to a part or a Work done record,
  /// and not marked Done.
  static bool unsorted(CarPhoto p, Set<String> inJobs) =>
      !p.done && p.items.isEmpty && p.parts.isEmpty && !inJobs.contains(p.id);

  void _pickNone() => setState(() {
    picking = false;
    sel.clear();
  });

  void _toggle(Iterable<CarPhoto> ps) => setState(() {
    final ids = [for (final p in ps) p.id];
    if (ids.every(sel.contains)) {
      sel.removeAll(ids);
    } else {
      sel.addAll(ids);
    }
    picking = true;
  });

  String _n(int n) => n == 1 ? '1 photo' : '$n photos';

  Future<void> _linkJob(Store st, List<CarPhoto> ps) async {
    final car = widget.car;
    final jobs = st.jobsOf(car.id);
    if (jobs.isEmpty) {
      snack(context, 'No Work done records on this car yet.');
      return;
    }
    final id = await pickJobFor(context, jobs);
    if (id == null || !mounted) return;
    st.linkPhotosToJob(car.id, id, [for (final p in ps) p.id]);
    final t = jobs.where((j) => j.id == id).firstOrNull?.title ?? '';
    snack(context, '${_n(ps.length)} linked to Work done "$t"');
    _pickNone();
  }

  Future<void> _linkPart(Store st, List<CarPhoto> ps) async {
    final car = widget.car;
    final b = await pickBuildPosition(context, st, car, title: 'Which part?');
    if (b == null || !mounted) return;
    st.linkPhotosToPart(car.id, b.id, [for (final p in ps) p.id]);
    snack(context, '${_n(ps.length)} linked to ${b.name}');
    _pickNone();
  }

  Future<void> _setDate(Store st, List<CarPhoto> ps) async {
    final d = await pickHistDate(
      context,
      '',
      title: 'When were ${ps.length == 1 ? 'it' : 'they'} taken?',
    );
    if (d == null || !mounted) return;
    st.setPhotosTaken(widget.car.id, d, [for (final p in ps) p.id]);
    snack(
      context,
      d.isEmpty ? 'Taken date cleared' : '${_n(ps.length)}: taken ${fmtD(d)}',
    );
    _pickNone();
  }

  /// Purpose, system and words keep the photos chosen, so several can be
  /// set before Done or a link.
  Future<void> _setRole(Store st, List<CarPhoto> ps) async {
    final r = await showDialog<String>(
      context: context,
      builder: (d) => SimpleDialog(
        title: Text('Purpose of ${_n(ps.length)}'),
        children: [
          for (final r in photoRoles)
            SimpleDialogOption(
              key: ValueKey('photo-role-$r'),
              onPressed: () => Navigator.pop(d, r),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(r),
              ),
            ),
        ],
      ),
    );
    if (r == null || !mounted) return;
    st.setPhotosRole(widget.car.id, r, [for (final p in ps) p.id]);
    snack(context, '${_n(ps.length)}: $r');
  }

  Future<void> _setSystem(Store st, List<CarPhoto> ps) async {
    final s = await showDialog<String>(
      context: context,
      builder: (d) => SimpleDialog(
        title: Text('System of ${_n(ps.length)}'),
        children: [
          for (final s in systems)
            SimpleDialogOption(
              key: ValueKey('photo-system-$s'),
              onPressed: () => Navigator.pop(d, s),
              child: Row(
                children: [
                  Icon(systemIcons[s], size: 20),
                  const SizedBox(width: 12),
                  Text(s),
                ],
              ),
            ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(d, ''),
            child: const Text('No system', style: TextStyle(color: PL.muted)),
          ),
        ],
      ),
    );
    if (s == null || !mounted) return;
    st.setPhotosSystem(widget.car.id, s, [for (final p in ps) p.id]);
    snack(context, '${_n(ps.length)}: ${s.isEmpty ? 'no system' : s}');
  }

  Future<void> _addWords(Store st, List<CarPhoto> ps) async {
    final w = await askText(context, 'Words to add, for example V6 or V8', '');
    if (w == null || w.trim().isEmpty || !mounted) return;
    st.addPhotosWords(widget.car.id, w, [for (final p in ps) p.id]);
    snack(context, '${_n(ps.length)}: "${w.trim()}" added to notes');
  }

  void _markDone(Store st, List<CarPhoto> ps, bool done) {
    st.setPhotosDone(widget.car.id, done, [for (final p in ps) p.id]);
    snack(
      context,
      done ? '${_n(ps.length)} done' : '${_n(ps.length)} back to sort',
    );
    _pickNone();
  }

  Future<void> _delete(Store st, List<CarPhoto> ps) async {
    if (await deleteCarPhotos(context, st, widget.car, ps) && mounted) {
      snack(context, '${_n(ps.length)} deleted');
      _pickNone();
    }
  }

  /// The bar shown while choosing: how many, select all, and what to do.
  Widget _pickBar(Store st, List<CarPhoto> shown, List<CarPhoto> all) {
    final chosen = [
      for (final p in all)
        if (sel.contains(p.id)) p,
    ];
    final none = chosen.isEmpty;
    // All chosen were marked Done: the button puts them back to sort.
    final undo = !none && chosen.every((p) => p.done);
    final allIn = shown.isNotEmpty && shown.every((p) => sel.contains(p.id));
    Widget act(
      String key,
      IconData i,
      String label,
      VoidCallback f, {
      Color? color,
    }) => Expanded(
      // Four equal buttons a row, icon over word, so all fit on a phone.
      child: TextButton(
        key: ValueKey(key),
        style: TextButton.styleFrom(
          foregroundColor: color ?? PL.text,
          padding: const EdgeInsets.symmetric(vertical: 6),
        ),
        onPressed: none ? null : f,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(i, size: 22),
            const SizedBox(height: 2),
            Text(label, style: const TextStyle(fontSize: 12)),
          ],
        ),
      ),
    );
    return Material(
      key: const ValueKey('photo-pick-bar'),
      color: PL.surface,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Stop choosing',
                icon: const Icon(Icons.close),
                onPressed: _pickNone,
              ),
              Expanded(
                child: Text(
                  none ? 'Tap photos to choose' : '${chosen.length} chosen',
                  style: PL.heading(18),
                ),
              ),
              TextButton(
                key: const ValueKey('photo-pick-all'),
                onPressed: () => setState(() {
                  if (allIn) {
                    sel.removeAll(shown.map((p) => p.id));
                  } else {
                    sel.addAll(shown.map((p) => p.id));
                  }
                }),
                child: Text(allIn ? 'Clear all' : 'All ${shown.length}'),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 0),
            child: Row(
              children: [
                act(
                  'photo-pick-job',
                  Icons.handyman_outlined,
                  'Work done',
                  () => _linkJob(st, chosen),
                ),
                act(
                  'photo-pick-part',
                  Icons.settings_outlined,
                  'Part',
                  () => _linkPart(st, chosen),
                ),
                act(
                  'photo-pick-role',
                  Icons.label_outline,
                  'Purpose',
                  () => _setRole(st, chosen),
                ),
                act(
                  'photo-pick-system',
                  Icons.category_outlined,
                  'System',
                  () => _setSystem(st, chosen),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
            child: Row(
              children: [
                act(
                  'photo-pick-words',
                  Icons.sell_outlined,
                  'Words',
                  () => _addWords(st, chosen),
                ),
                act(
                  'photo-pick-date',
                  Icons.event_outlined,
                  'Taken date',
                  () => _setDate(st, chosen),
                ),
                if (undo)
                  act(
                    'photo-pick-undone',
                    Icons.undo,
                    'To sort',
                    () => _markDone(st, chosen, false),
                  )
                else
                  act(
                    'photo-pick-done',
                    Icons.check_circle_outline,
                    'Done',
                    () => _markDone(st, chosen, true),
                    color: PL.green,
                  ),
                act(
                  'photo-pick-delete',
                  Icons.delete_outline,
                  'Delete',
                  () => _delete(st, chosen),
                  color: PL.red,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final car = widget.car;
    final st = StoreScope.of(context);
    final parts = {for (final b in st.buildAllOf(car.id)) b.id: b};
    // Photos on Work done or on a wishlist item count as sorted.
    final inJobs = {
      for (final j in st.jobsOf(car.id)) ...j.photos,
      for (final w in st.wishOf(car.id)) ...w.photos,
    };
    // By when the scene was taken when known, else when it was uploaded.
    final all = [...st.photosOf(car.id)]
      ..sort((a, b) => histSortKey(b.when).compareTo(histSortKey(a.when)));
    // Chosen photos deleted meanwhile drop out of the choice.
    sel.retainAll(all.map((p) => p.id));
    final nUnsorted = all.where((p) => unsorted(p, inJobs)).length;
    final v = view ?? (nUnsorted > 0 ? 'todo' : 'all');
    final words = q.toLowerCase().split(RegExp(r'\s+'))..remove('');
    final shown = all.where((p) {
      if (v == 'todo' && !unsorted(p, inJobs)) return false;
      if (v == 'done' && unsorted(p, inJobs)) return false;
      if (role.isNotEmpty && !p.allRoles.contains(role)) return false;
      if (sys.isNotEmpty &&
          photoSystem(p, parts) != sys &&
          !p.also.contains(sys)) {
        return false;
      }
      final hay = [
        p.caption,
        p.role,
        p.system,
        p.partNo,
        p.note,
        for (final i in p.items) ...[
          parts[i]?.name ?? '',
          parts[i]?.number ?? '',
          parts[i]?.unit ?? '',
        ],
      ].join(' ').toLowerCase();
      return words.every(hay.contains);
    }).toList();
    // Grouped by month, then by day taken (owner 2026-12-12).
    final months = <_Month>[];
    for (final p in shown) {
      final m = _month(p.when);
      if (months.isEmpty || months.last.label != m) {
        months.add(_Month(m, []));
      }
      final days = months.last.days;
      final d = p.when.length >= 10 ? p.when.substring(0, 10) : p.when;
      if (days.isEmpty || days.last.day != d) {
        days.add(_Day(d, _dayLabel(d), []));
      }
      days.last.photos.add(p);
    }
    final flat = [for (final m in months) ...m.photos];
    int count(String r) => all.where((p) => p.allRoles.contains(r)).length;
    Widget chip(
      String label,
      bool sel,
      VoidCallback tap, {
      IconData? icon,
      Key? key,
    }) => Padding(
      padding: const EdgeInsets.only(right: 6),
      child: FilterChip(
        key: key,
        avatar: icon == null ? null : Icon(icon, size: 16),
        label: Text(label),
        selected: sel,
        onSelected: (_) => tap(),
      ),
    );
    Widget box(Widget w) => SliverToBoxAdapter(child: w);
    // A tick on a header while choosing: all, some or none of its photos.
    Widget? tick(Iterable<CarPhoto> ps) {
      if (!picking) return null;
      final n = ps.where((p) => sel.contains(p.id)).length;
      return Icon(
        n == 0
            ? Icons.radio_button_unchecked
            : n == ps.length
            ? Icons.check_circle
            : Icons.remove_circle_outline,
        color: n == 0 ? PL.muted : PL.red,
      );
    }

    final top = Column(
      key: topKey,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Find photos: part, number, caption',
                    isDense: true,
                  ),
                  onChanged: (v) => setState(() => q = v),
                ),
              ),
              if (all.isNotEmpty && !picking)
                IconButton(
                  key: const ValueKey('photo-pick-start'),
                  tooltip: 'Choose several photos',
                  icon: const Icon(Icons.checklist),
                  onPressed: () => setState(() => picking = true),
                ),
            ],
          ),
        ),
        // To sort / Done / All across the width, always all three in view.
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
          child: SizedBox(
            width: double.infinity,
            child: SegmentedButton<String>(
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                selectedBackgroundColor: PL.red,
                selectedForegroundColor: Colors.white,
              ),
              segments: [
                ButtonSegment(
                  value: 'todo',
                  label: Text(
                    'To sort $nUnsorted',
                    key: const ValueKey('photo-unsorted'),
                    maxLines: 1,
                    softWrap: false,
                  ),
                ),
                ButtonSegment(
                  value: 'done',
                  label: Text(
                    'Done ${all.length - nUnsorted}',
                    key: const ValueKey('photo-view-done'),
                    maxLines: 1,
                    softWrap: false,
                  ),
                ),
                ButtonSegment(
                  value: 'all',
                  label: Text(
                    'All ${all.length}',
                    key: const ValueKey('photo-view-all'),
                    maxLines: 1,
                    softWrap: false,
                  ),
                ),
              ],
              selected: {v},
              onSelectionChanged: (x) => setState(() => view = x.first),
            ),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
          child: Row(
            children: [
              for (final r in photoRoles)
                if (count(r) > 0)
                  chip(
                    '$r ${count(r)}',
                    role == r,
                    () => setState(() => role = role == r ? '' : r),
                  ),
            ],
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
          child: Row(
            children: [
              for (final s in systems)
                if (all.any((p) => photoSystem(p, parts) == s))
                  chip(
                    s,
                    sys == s,
                    () => setState(() => sys = sys == s ? '' : s),
                    icon: systemIcons[s],
                  ),
            ],
          ),
        ),
        if (v == 'todo' && all.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Text(
              'Photos not sorted yet. Choose several, then link them to a '
              'Work done or a part, or tap Done; they leave this list.',
              style: TextStyle(color: PL.muted, fontSize: 13),
            ),
          ),
      ],
    );

    return PopScope(
      // Back first stops choosing.
      canPop: !picking,
      onPopInvokedWithResult: (did, _) {
        if (!did && picking) _pickNone();
      },
      child: Column(
        children: [
          if (picking) _pickBar(st, shown, all),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box0) {
                final layout = _Layout(box0.maxWidth - 24);
                return Stack(
                  children: [
                    CustomScrollView(
                      controller: scroll,
                      slivers: [
                        box(top),
                        for (final m in months) ...[
                          box(
                            InkWell(
                              key: ValueKey('photo-month-${m.label}'),
                              onTap: picking ? () => _toggle(m.photos) : null,
                              onLongPress: () => _toggle(m.photos),
                              child: SizedBox(
                                height: _monthH,
                                child: SectionTitle(
                                  '${m.label} (${m.count})',
                                  trailing: tick(m.photos),
                                ),
                              ),
                            ),
                          ),
                          for (final d in m.days) ...[
                            box(
                              InkWell(
                                key: ValueKey('photo-day-${m.label}-${d.day}'),
                                onTap: picking ? () => _toggle(d.photos) : null,
                                onLongPress: () => _toggle(d.photos),
                                child: SizedBox(
                                  height: _dayH,
                                  child: Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      16,
                                      8,
                                      16,
                                      4,
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            '${d.label} · ${d.photos.length}',
                                            style: TextStyle(
                                              color: PL.muted,
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                        if (tick(d.photos) case final t?)
                                          SizedBox(
                                            height: 20,
                                            child: FittedBox(child: t),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            SliverPadding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              // Built only as they scroll into view.
                              sliver: SliverGrid.builder(
                                gridDelegate:
                                    const SliverGridDelegateWithMaxCrossAxisExtent(
                                      maxCrossAxisExtent: _maxTile,
                                      mainAxisSpacing: _gap,
                                      crossAxisSpacing: _gap,
                                    ),
                                itemCount: d.photos.length,
                                itemBuilder: (context, i) {
                                  final p = d.photos[i];
                                  return LayoutBuilder(
                                    builder: (context, b) => PhotoTile(
                                      p,
                                      key: ValueKey('photo-tile-${p.id}'),
                                      size: b.maxWidth,
                                      selected: picking
                                          ? sel.contains(p.id)
                                          : null,
                                      // In All: which ones are done.
                                      sorted:
                                          v == 'all' && !unsorted(p, inJobs),
                                      onLongPress: () => _toggle([p]),
                                      // Full screen, to swipe through every
                                      // photo shown here in this order
                                      // (owner 2026-12-10).
                                      onTap: picking
                                          ? () => _toggle([p])
                                          : () => openCarPhotos(
                                              context,
                                              car,
                                              flat,
                                              index: flat.indexOf(p),
                                            ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                        ],
                        if (all.isEmpty)
                          box(
                            const Empty(
                              'No photos yet. Tap "Take photo": pick what it '
                              'shows and the system, then shoot. Before, '
                              'progress and after photos build the car\'s '
                              'story.',
                            ),
                          )
                        else if (shown.isEmpty)
                          box(
                            Empty(
                              v == 'todo' && nUnsorted == 0
                                  ? 'All photos are sorted.'
                                  : 'No photos match.',
                            ),
                          ),
                        const SliverPadding(
                          padding: EdgeInsets.only(bottom: 96),
                        ),
                      ],
                    ),
                    if (shown.length > 40)
                      _FastScroller(
                        controller: scroll,
                        dragging: dragging,
                        onDrag: (d) => setState(() => dragging = d),
                        labelAt: (offset) => _labelAt(offset, months, layout),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  /// The month on show at scroll [offset], from the fixed header heights
  /// and the grid's row height.
  String _labelAt(double offset, List<_Month> months, _Layout l) {
    final topH =
        (topKey.currentContext?.findRenderObject() as RenderBox?)
            ?.size
            .height ??
        120;
    var y = topH;
    var label = months.isEmpty ? '' : months.first.label;
    for (final m in months) {
      if (y > offset + 1) break;
      label = m.label;
      y += _monthH;
      for (final d in m.days) {
        y += _dayH + l.gridHeight(d.photos.length);
      }
    }
    return label;
  }
}

/// The photo grid's geometry for a given width (as the grid delegate
/// works it out).
class _Layout {
  final int cols;
  final double tile;
  _Layout._(this.cols, this.tile);
  factory _Layout(double w) {
    const g = _PhotosTabState._gap;
    if (w <= 0) return _Layout._(1, 0);
    final cols = (w / (_PhotosTabState._maxTile + g)).ceil();
    return _Layout._(cols, (w - g * (cols - 1)) / cols);
  }

  double gridHeight(int n) {
    final rows = (n / cols).ceil();
    return rows == 0 ? 0 : rows * tile + (rows - 1) * _PhotosTabState._gap;
  }
}

/// A handle on the right edge to drag through hundreds of photos at
/// once; while dragged it shows the month (owner 2026-12-12).
class _FastScroller extends StatelessWidget {
  final ScrollController controller;
  final bool dragging;
  final ValueChanged<bool> onDrag;
  final String Function(double offset) labelAt;
  const _FastScroller({
    required this.controller,
    required this.dragging,
    required this.onDrag,
    required this.labelAt,
  });

  static const _h = 52.0;

  @override
  Widget build(BuildContext context) => Positioned(
    right: 0,
    top: 0,
    // Clear of the Add button at the bottom.
    bottom: 88,
    child: LayoutBuilder(
      builder: (context, b) {
        final track = b.maxHeight - _h;
        return AnimatedBuilder(
          animation: controller,
          builder: (context, _) {
            if (!controller.hasClients ||
                !controller.position.hasContentDimensions) {
              return const SizedBox(width: 1);
            }
            final max = controller.position.maxScrollExtent;
            // At the top it would cover the search and filters: it shows
            // once the list is scrolled, or while dragged.
            if (max <= 0 ||
                track <= 0 ||
                (controller.offset < 120 && !dragging)) {
              return const SizedBox(width: 1);
            }
            final at = (controller.offset / max).clamp(0.0, 1.0) * track;
            void go(double y) {
              final f = ((y - _h / 2) / track).clamp(0.0, 1.0);
              controller.jumpTo(f * max);
            }

            return SizedBox(
              width: dragging ? 220 : 44,
              child: Stack(
                children: [
                  Positioned(
                    top: at,
                    right: 0,
                    child: Row(
                      children: [
                        if (dragging)
                          Container(
                            key: const ValueKey('photo-scroll-label'),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            margin: const EdgeInsets.only(right: 6),
                            decoration: BoxDecoration(
                              color: PL.red,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              labelAt(controller.offset),
                              style: PL.heading(16),
                            ),
                          ),
                        GestureDetector(
                          key: const ValueKey('photo-fast-scroll'),
                          behavior: HitTestBehavior.opaque,
                          onVerticalDragStart: (d) {
                            onDrag(true);
                          },
                          onVerticalDragUpdate: (d) {
                            final box =
                                context.findRenderObject() as RenderBox?;
                            if (box == null) return;
                            go(box.globalToLocal(d.globalPosition).dy);
                          },
                          onVerticalDragEnd: (_) => onDrag(false),
                          onVerticalDragCancel: () => onDrag(false),
                          child: Container(
                            width: 36,
                            height: _h,
                            margin: const EdgeInsets.only(right: 4),
                            decoration: BoxDecoration(
                              color: dragging ? PL.red : PL.surface,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: PL.border),
                            ),
                            child: const Icon(Icons.unfold_more, size: 22),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    ),
  );
}
