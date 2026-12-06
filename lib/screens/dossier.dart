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
    final openJobs =
        st.wishOf(car.id).where((w) => w.status == 'Open').length +
        st.notesOf(car.id).where((n) => n.open && n.kind != 'Change').length;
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

/// Restoration progress by area, and, apart from it, how well the car is
/// documented.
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

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final areas = areaProgress(
      st.wishOf(car.id),
      st.budgetOf(car.id),
      st.costsOf(car.id),
      st.money,
    );
    final docs = documentation(st.buildOf(car.id), st.photosOf(car.id));
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('RESTORATION PROGRESS', style: PL.heading(15)),
            const SizedBox(height: 10),
            if (areas.isEmpty)
              const Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: Text(
                  'Nothing planned yet. Add wishlist items or budget lines.',
                  style: TextStyle(color: PL.muted),
                ),
              ),
            for (final e in areas.entries) _bar(e.key, e.value, PL.green),
            const SizedBox(height: 6),
            Text('DOCUMENTATION', style: PL.heading(15)),
            const SizedBox(height: 10),
            for (final e in docs.entries) _bar(e.key, e.value, PL.yellow),
          ],
        ),
      ),
    );
  }
}
