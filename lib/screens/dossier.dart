// A car's dossier: what opens when you tap its bay. A big picture, the name,
// and nine doors into the car's records; build sheet, timeline and gallery
// first, costs last. Plus the car's own timeline.
import 'package:material_ui/material_ui.dart';

import '../bay_picture.dart';
import '../format.dart';
import '../logos.dart';
import '../silhouettes.dart' show paintColours;
import '../models.dart';
import '../net_photo.dart';
import '../progress.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'build_sheet.dart';
import 'car_editor.dart';
import 'car_page.dart';
import 'docs.dart';
import 'jobs.dart';
import 'maint.dart';
import 'notebook.dart' show NoteEditor;
import 'photos_tab.dart';
import 'showcase.dart';
import 'spec.dart';

class DossierPage extends StatelessWidget {
  final String carId;
  const DossierPage({super.key, required this.carId});

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final car = st.car(carId);
    if (car == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('This car was deleted.')),
      );
    }
    final build = st.buildOf(car.id);
    final photos = st.photosOf(car.id);
    final off = build.where((b) => b.place == 'Off the car').length;
    final openJobs = openWork(st.wishOf(car.id), st.notesOf(car.id));
    final changed = car.spec.where((l) => l.changed).length;
    final docs = st.docsOf(car.id);
    final today = DateTime.now();
    final soon = dueSoon(docs, today);
    final ba = photos.where((p) => p.role == 'Before' || p.role == 'After');
    void open(int tab, {int log = 0, bool off = false}) => openPage(
      context,
      CarPage(carId: car.id, initialTab: tab, initialLog: log, offCar: off),
    );
    final jobsDone =
        st.jobsOf(car.id).length +
        st.wishOf(car.id).where((w) => w.status == 'Done').length;
    final tiles = <(IconData, String, String, VoidCallback)>[
      (
        Icons.assignment_outlined,
        'Build sheet',
        'Current configuration',
        () => open(1),
      ),
      (
        Icons.alt_route,
        'Factory vs now',
        changed == 0 ? 'Original & modified' : '$changed modified',
        () => openPage(context, SpecEditor(car: car)),
      ),
      (
        Icons.history,
        'Timeline',
        'Vehicle history',
        () => openPage(context, TimelinePage(carId: car.id)),
      ),
      (
        Icons.build_outlined,
        'Work & tasks',
        openJobs == 0 ? 'Restoration & service' : '$openJobs open',
        () => open(3),
      ),
      (
        Icons.inventory_2_outlined,
        'Parts',
        off == 0 ? 'Installed & removed' : '$off removed or spare',
        () => open(1, off: true),
      ),
      (
        Icons.menu_book_outlined,
        'Documents',
        soon.isNotEmpty
            ? docDueText(soon.first, today)
            : docs.isEmpty
            ? 'Papers & technical library'
            : '${docs.length} papers',
        () => openPage(context, DocsPage(carId: car.id)),
      ),
      (
        Icons.photo_library_outlined,
        'Gallery',
        'Photographic evidence',
        () => open(2),
      ),
      (
        Icons.compare,
        'Before & after',
        ba.isEmpty ? 'Restoration showcase' : '${ba.length} photos',
        () => openPage(context, ShowcasePage(carId: car.id)),
      ),
      (
        Icons.account_balance_wallet_outlined,
        'Costs',
        'Financial records',
        () => open(4),
      ),
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Vehicle dossier'),
        actions: [
          IconButton(
            tooltip: 'Present (no costs, no notes)',
            icon: const Icon(Icons.slideshow_outlined),
            onPressed: () => openPage(
              context,
              ShowcasePage(carId: car.id, presentation: true),
            ),
          ),
          IconButton(
            tooltip: 'Edit car',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => openPage(context, CarEditor(car: car)),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => quickPhoto(context, car),
        icon: const Icon(Icons.photo_camera),
        label: const Text('Take photo'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 96),
            children: [
              IdPanel(car: car),
              const SizedBox(height: 12),
              Row(
                children: [
                  for (final (i, (n, label)) in [
                    (build.length, 'Parts'),
                    (build.length - off, 'Fitted'),
                    (jobsDone, 'Work completed'),
                    (photos.length, 'Photos'),
                  ].indexed) ...[
                    if (i > 0) const SizedBox(width: 10),
                    Expanded(child: _Stat(n, label)),
                  ],
                ],
              ),
              const SizedBox(height: 18),
              for (final (g, name) in const [
                'Vehicle documentation',
                'Workshop',
                'Visual history & records',
              ].indexed) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(2, 14, 0, 8),
                  child: Text(
                    name.toUpperCase(),
                    style: const TextStyle(
                      color: PL.yellow,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
                LayoutBuilder(
                  builder: (context, box) {
                    final cols = box.maxWidth >= 560 ? 3 : 1;
                    final w = (box.maxWidth - (cols - 1) * 10) / cols;
                    return Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        for (final (icon, label, sub, go)
                            in tiles.skip(g * 3).take(3))
                          SizedBox(
                            width: w,
                            child: _Tile(icon, label, sub, go),
                          ),
                      ],
                    );
                  },
                ),
              ],
              const SizedBox(height: 14),
              _ProgressCard(car: car),
              SpecCard(car: car),
            ],
          ),
        ),
      ),
    );
  }
}

/// A count in the row under the identification panel.
class _Stat extends StatelessWidget {
  final int n;
  final String label;
  const _Stat(this.n, this.label);
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
    decoration: BoxDecoration(
      color: PL.surface,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FittedBox(
          child: Text(
            '$n',
            style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w500),
          ),
        ),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: PL.muted, fontSize: 13),
        ),
      ],
    ),
  );
}

/// The swatch colour for a car: its paint, else a named colour in its
/// colour text, else grey.
Color swatchOf(Car c) {
  if (c.paint != null) return Color(c.paint!);
  final t = c.color.toLowerCase();
  for (final (name, v) in paintColours.reversed) {
    if (t.contains(name.toLowerCase())) return Color(v);
  }
  return PL.muted;
}

/// The top of the dossier: the car's own photo beside the facts that
/// identify it (make, model, year, generation, colour, engine, gearbox,
/// drive), changes marked against the factory.
class IdPanel extends StatelessWidget {
  final Car car;
  const IdPanel({super.key, required this.car});

  String _now(String key) {
    final l = car.spec.where((l) => l.key == key).firstOrNull;
    if (l == null) return '';
    return l.now.isNotEmpty ? l.now : l.factory;
  }

  @override
  Widget build(BuildContext context) {
    final brand = Logos.forCar(car.logo, car.make);
    final model = car.model.isNotEmpty ? car.model : car.name;
    final body = _now('Body');
    final sub = [
      if (car.year != null) '${car.year}',
      [
        car.generation,
        body,
      ].where((x) => x.isNotEmpty && !model.contains(x)).join(' '),
    ].where((x) => x.isNotEmpty).join(' · ');
    final mech = [
      _now('Engine'),
      _now('Gearbox'),
    ].where((x) => x.isNotEmpty).join(' · ');
    final drive = car.spec.where((l) => l.key == 'Drive').firstOrNull;
    final changedMech = [
      for (final l in car.spec)
        if (l.changed && const ['Engine', 'Gearbox', 'Drive'].contains(l.key))
          l,
    ];
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (brand != null) ...[
          LogoBadge(brand, size: 44),
          const SizedBox(height: 8),
        ],
        Text(
          model.isEmpty ? car.title : model,
          style: const TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w700,
            height: 1.1,
          ),
        ),
        if (sub.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(sub, style: const TextStyle(color: PL.muted, fontSize: 15)),
        ],
        if (car.color.isNotEmpty) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  color: swatchOf(car),
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: PL.border),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(car.color, style: const TextStyle(fontSize: 15)),
              ),
            ],
          ),
        ],
        if (mech.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(mech, style: const TextStyle(fontSize: 15)),
        ],
        for (final l in changedMech) ...[
          const SizedBox(height: 6),
          Text(
            '${l.now} · Modified from ${l.factory}',
            style: const TextStyle(color: PL.yellow, fontSize: 15),
          ),
        ],
        if (drive != null && !drive.changed && drive.factory.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(drive.factory, style: const TextStyle(fontSize: 15)),
        ],
        if (car.plate.isNotEmpty || car.km != null) ...[
          const SizedBox(height: 6),
          Text(
            [
              if (car.plate.isNotEmpty) car.plate,
              if (car.km != null) '${nf(car.km)} km',
              if (car.status != CarStatus.garage) car.status.label,
            ].join(' · '),
            style: const TextStyle(color: PL.muted, fontSize: 13),
          ),
        ],
      ],
    );
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: PL.surface,
        borderRadius: BorderRadius.circular(10),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final photo = _Hero(car: car);
          if (box.maxWidth < 620) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                photo,
                const SizedBox(height: 12),
                Padding(padding: const EdgeInsets.all(4), child: info),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(flex: 11, child: photo),
              const SizedBox(width: 16),
              Expanded(flex: 9, child: info),
            ],
          );
        },
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  final Car car;
  const _Hero({required this.car});
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(12),
    child: AspectRatio(
      aspectRatio: 16 / 9.5,
      child: car.photo.isNotEmpty
          ? NetPhoto(imageUrl: car.photo, fit: BoxFit.cover)
          : DecoratedBox(
              decoration: const BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(0, -.4),
                  radius: 1.1,
                  colors: [Color(0xFF3A3D43), PL.bg],
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
                child: BayPicture(car),
              ),
            ),
    ),
  );
}

class _Tile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String sub;
  final VoidCallback onTap;
  const _Tile(this.icon, this.label, this.sub, this.onTap);
  @override
  Widget build(BuildContext context) => Material(
    color: PL.surface,
    borderRadius: BorderRadius.circular(8),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        constraints: const BoxConstraints(minHeight: 64),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            Icon(icon, color: PL.yellow, size: 24),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: PL.muted, fontSize: 13),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: PL.muted, size: 20),
          ],
        ),
      ),
    ),
  );
}

/// One thing that happened to the car.
class TimelineEntry {
  final String tarih;
  final String kind; // Change, Note, Job, Maintenance, Photo
  final String title;
  final String sub;
  final IconData icon;
  final Widget Function()? page;
  final CarPhoto? photo;
  const TimelineEntry(
    this.tarih,
    this.kind,
    this.title,
    this.sub,
    this.icon, {
    this.page,
    this.photo,
  });
}

/// Everything dated on one car, newest first. Costs stay out.
List<TimelineEntry> timelineOf(Store st, Car car) {
  final out = <TimelineEntry>[
    for (final n in st.notesOf(car.id))
      TimelineEntry(
        n.tarih,
        n.kind == 'Change' ? 'Changes' : 'Notes',
        n.title,
        [n.kind, if (n.outcome.isNotEmpty) n.outcome].join(' · '),
        n.kind == 'Change' ? Icons.edit_outlined : Icons.edit_note,
        page: () => NoteEditor(car: car, note: n),
      ),
    for (final j in st.jobsOf(car.id))
      TimelineEntry(
        j.tarih,
        'Work',
        j.title,
        [for (final l in j.lines) l.item].take(3).join(', '),
        Icons.build_outlined,
        page: () => JobEditor(car: car, job: j),
      ),
    for (final m in st.maintOf(car.id))
      for (final (d, km) in m.entries)
        TimelineEntry(
          d,
          'Work',
          m.item,
          ['Maintenance', if (km != null) '${nf(km)} km'].join(' · '),
          Icons.check_circle_outline,
          page: () => MaintEditor(car: car, item: m),
        ),
    for (final p in st.photosOf(car.id))
      TimelineEntry(
        p.tarih,
        'Photos',
        p.caption.isEmpty ? p.role : p.caption,
        p.role,
        Icons.photo_outlined,
        page: () => PhotoPage(car: car, photo: p),
        photo: p,
      ),
  ];
  out.sort((a, b) => b.tarih.compareTo(a.tarih));
  return out;
}

class TimelinePage extends StatelessWidget {
  final String carId;
  const TimelinePage({super.key, required this.carId});

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final car = st.car(carId);
    if (car == null) return const Scaffold();
    final all = timelineOf(st, car);
    return Scaffold(
      appBar: AppBar(title: Text('Timeline · ${car.title}')),
      body: Searchable(
        hint: 'Search this car\'s history',
        chips: const ['Work', 'Photos', 'Notes', 'Changes'],
        builder: (q, chip) {
          final list = [
            for (final e in all)
              if ((chip.isEmpty || e.kind == chip) &&
                  matchesQuery(q, [e.title, e.sub, e.tarih]))
                e,
          ];
          if (list.isEmpty) {
            return const Center(
              child: Text(
                'Nothing here yet.',
                style: TextStyle(color: PL.muted),
              ),
            );
          }
          String month(String d) =>
              d.length >= 7 ? d.substring(0, 7) : 'Undated';
          final rows = <Widget>[];
          String? last;
          for (final e in list) {
            final m = month(e.tarih);
            if (m != last) {
              rows.add(SectionTitle(m == 'Undated' ? m : fmtMonth(m)));
              last = m;
            }
            rows.add(
              ListTile(
                leading: e.photo != null
                    ? PhotoTile(e.photo!, size: 44)
                    : Icon(e.icon),
                title: Text(
                  e.title.isEmpty ? e.kind : e.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  [
                    if (e.tarih.isNotEmpty) fmtD(e.tarih),
                    e.sub,
                  ].where((x) => x.isNotEmpty).join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: e.page == null
                    ? null
                    : () => openPage(context, e.page!()),
              ),
            );
          }
          return ListView(
            padding: const EdgeInsets.only(bottom: 40),
            children: rows,
          );
        },
      ),
    );
  }
}

/// Four things kept apart: how far the restoration is, what work is
/// outstanding, how well the car is documented, and what is missing or
/// unverified.
class _ProgressCard extends StatelessWidget {
  final Car car;
  const _ProgressCard({required this.car});

  Widget _bar(String label, Progress p, Color colour) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(label)),
            Text(
              '${(p.frac * 100).round()}%  ·  ${p.done}/${p.total}',
              style: const TextStyle(color: PL.muted, fontSize: 12),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            value: p.frac,
            minHeight: 6,
            color: colour,
            backgroundColor: PL.border,
          ),
        ),
      ],
    ),
  );

  Widget _head(String t, {Widget? trailing}) => Padding(
    padding: const EdgeInsets.only(top: 6, bottom: 10),
    child: Row(
      children: [
        Expanded(child: Text(t, style: PL.heading(15))),
        ?trailing,
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final wishes = st.wishOf(car.id);
    final notes = st.notesOf(car.id);
    final overall = restorationProgress(
      car,
      wishes,
      st.budgetOf(car.id),
      st.costsOf(car.id),
      st.money,
    );
    final areas = areaProgress(
      wishes,
      st.budgetOf(car.id),
      st.costsOf(car.id),
      st.money,
    );
    final docs = documentation(st.buildOf(car.id), st.photosOf(car.id));
    final work = openWork(wishes, notes);
    final missing = missingInfo(car, st.buildOf(car.id), notes);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _head(
              'RESTORATION PROGRESS',
              trailing: TextButton(
                onPressed: () =>
                    openPage(context, MilestonesPage(carId: car.id)),
                child: const Text('Milestones'),
              ),
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  overall.total == 0 ? '—' : '${(overall.frac * 100).round()}%',
                  style: PL.display(34, color: PL.green),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      overall.total == 0
                          ? 'Nothing planned yet. Add milestones, or set it '
                                'by hand.'
                          : progressBasis(car, overall),
                      style: const TextStyle(color: PL.muted),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (final m in car.milestones)
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: m.done,
                title: Text(m.name),
                onChanged: (v) {
                  st.saveCar({
                    'milestones': [
                      for (final x in car.milestones)
                        if (identical(x, m))
                          Milestone({'name': x.name, 'done': v == true}).toMap()
                        else
                          x.toMap(),
                    ],
                  }, id: car.id);
                  st.logChange(
                    car.id,
                    'Milestone ${v == true ? 'reached' : 'reopened'}: '
                    '${m.name}',
                    group: 'Progress',
                  );
                },
              ),
            if (car.milestones.isEmpty && car.progressManual == null)
              for (final e in areas.entries) _bar(e.key, e.value, PL.green),
            const Divider(height: 22),
            _head('OUTSTANDING WORK'),
            InkWell(
              onTap: () =>
                  openPage(context, CarPage(carId: car.id, initialTab: 3)),
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    Text('$work', style: PL.display(28, color: PL.yellow)),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'open wishlist items and notes marked as a task',
                        style: TextStyle(color: PL.muted),
                      ),
                    ),
                    const Icon(Icons.chevron_right, color: PL.muted),
                  ],
                ),
              ),
            ),
            const Divider(height: 22),
            _head('DOCUMENTATION'),
            for (final e in docs.entries) _bar(e.key, e.value, PL.metal),
            const Divider(height: 22),
            _head('MISSING OR UNVERIFIED'),
            Wrap(
              spacing: 18,
              runSpacing: 8,
              children: [
                for (final e in missing.entries)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('${e.value}', style: PL.display(22)),
                      Text(
                        e.key,
                        style: const TextStyle(color: PL.muted, fontSize: 12),
                      ),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }
}

/// A car's restoration milestones, and the % by hand when that fits better.
class MilestonesPage extends StatefulWidget {
  final String carId;
  const MilestonesPage({super.key, required this.carId});
  @override
  State<MilestonesPage> createState() => _MilestonesPageState();
}

class _MilestonesPageState extends State<MilestonesPage> {
  late final Car car = StoreScope.of(context).car(widget.carId)!;
  late final list = [
    for (final m in car.milestones)
      (TextEditingController(text: m.name), m.done),
  ];
  late bool manual = car.progressManual != null;
  late double pct = (car.progressManual ?? 0).toDouble();

  void _save() {
    final st = StoreScope.of(context);
    st.saveCar({
      'milestones': [
        for (final (c, done) in list)
          if (c.text.trim().isNotEmpty)
            Milestone({'name': c.text.trim(), 'done': done}).toMap(),
      ],
      'progressManual': manual ? pct.round() : null,
    }, id: car.id);
    st.logChange(
      car.id,
      manual
          ? 'Progress set by hand: ${pct.round()}%'
          : 'Milestones updated (${list.length})',
      group: 'Progress',
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Restoration progress')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Milestones are the big steps, e.g. Body stripped, Paint done, '
          'Engine running, MOT passed. Tick them as they are reached.',
          style: TextStyle(color: PL.muted),
        ),
        const SizedBox(height: 10),
        for (final (i, (c, done)) in list.indexed)
          Row(
            children: [
              Checkbox(
                value: done,
                onChanged: (v) => setState(() => list[i] = (c, v == true)),
              ),
              Expanded(
                child: TextField(
                  controller: c,
                  decoration: const InputDecoration(isDense: true),
                ),
              ),
              IconButton(
                tooltip: 'Remove',
                icon: const Icon(Icons.close),
                onPressed: () => setState(() => list.removeAt(i)),
              ),
            ],
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            icon: const Icon(Icons.add),
            label: const Text('Add milestone'),
            onPressed: () =>
                setState(() => list.add((TextEditingController(), false))),
          ),
        ),
        const Divider(height: 28),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Set the % by hand'),
          subtitle: const Text('Overrides the milestones and planned work.'),
          value: manual,
          onChanged: (v) => setState(() => manual = v),
        ),
        if (manual)
          Row(
            children: [
              Expanded(
                child: Slider(
                  value: pct,
                  max: 100,
                  divisions: 20,
                  label: '${pct.round()}%',
                  onChanged: (v) => setState(() => pct = v),
                ),
              ),
              Text('${pct.round()}%'),
            ],
          ),
        const SizedBox(height: 20),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    ),
  );
}
