// A car's dossier: what opens when you tap its bay. A big picture, the name,
// and nine doors into the car's records; build sheet, timeline and gallery
// first, costs last. Plus the car's own timeline.
import 'package:material_ui/material_ui.dart';

import '../brand.dart';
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
import 'part_record.dart';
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
    final build = st.buildOf(car.id).where((b) => b.isPart).toList();
    final photos = st.photosOf(car.id);
    final off = build.where((b) => b.place == 'Off the car').length;
    final fitted = build.where((b) => b.place == 'Fitted').length;
    final openJobs = openWork(st.wishOf(car.id), st.notesOf(car.id));
    final changed = car.spec
        .where((l) => l.changed && l.factory.isNotEmpty)
        .length;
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
    final costs = st.costsOf(car.id).length;
    // Your order: build sheet, timeline and gallery first; costs last.
    final tiles = <(IconData, String, String, VoidCallback)>[
      (
        Icons.assignment_outlined,
        'Build sheet',
        '${build.length} parts · $fitted fitted',
        () => open(1),
      ),
      (
        Icons.history,
        'Timeline',
        '${timelineOf(st, car).length} dated records',
        () => openPage(context, TimelinePage(carId: car.id)),
      ),
      (
        Icons.photo_library_outlined,
        'Gallery',
        '${photos.length} photos',
        () => open(2),
      ),
      (
        Icons.build_outlined,
        'Work & tasks',
        '$openJobs open · $jobsDone done',
        () => open(3),
      ),
      (
        Icons.inventory_2_outlined,
        'Parts',
        '$off removed or spare',
        () => open(1, off: true),
      ),
      (
        Icons.menu_book_outlined,
        'Documents',
        soon.isNotEmpty
            ? docDueText(soon.first, today)
            : '${docs.length + car.specSheets.length} documents',
        () => openPage(context, DocsPage(carId: car.id)),
      ),
      (
        Icons.alt_route,
        'Factory vs now',
        changed == 0 ? 'No changes recorded' : '$changed modified',
        () => openPage(context, FactoryVsNowPage(carId: car.id)),
      ),
      (
        Icons.compare,
        'Before & after',
        '${ba.length} photos',
        () => openPage(context, ShowcasePage(carId: car.id)),
      ),
      (
        Icons.account_balance_wallet_outlined,
        'Costs',
        '$costs payments',
        () => open(4),
      ),
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            BrandIcon(size: 28),
            SizedBox(width: 10),
            Flexible(child: Text('Vehicle dossier')),
          ],
        ),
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
                    (fitted, 'Fitted'),
                    (jobsDone, 'Jobs done'),
                    (photos.length, 'Photos'),
                  ].indexed) ...[
                    if (i > 0) const SizedBox(width: 10),
                    Expanded(child: _Stat(n, label)),
                  ],
                ],
              ),
              const SizedBox(height: 18),
              LayoutBuilder(
                builder: (context, box) {
                  final cols = box.maxWidth >= 640 ? 3 : 2;
                  final w = (box.maxWidth - (cols - 1) * 10) / cols;
                  return Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final (i, (icon, label, sub, go)) in tiles.indexed)
                        SizedBox(
                          width: w,
                          child: _Tile(
                            icon,
                            label,
                            sub,
                            go,
                            quiet: i == tiles.length - 1,
                          ),
                        ),
                    ],
                  );
                },
              ),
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
          fit: BoxFit.scaleDown,
          child: Text('$n', style: PL.display(30)),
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
    final st = StoreScope.of(context);
    final prog = restorationProgress(
      car,
      st.wishOf(car.id),
      st.budgetOf(car.id),
      st.costsOf(car.id),
      st.money,
    );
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
        if (l.changed &&
            l.factory.isNotEmpty &&
            const ['Engine', 'Gearbox', 'Drive'].contains(l.key))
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
        if (car.condition.isNotEmpty || car.status != CarStatus.garage) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (car.condition.isNotEmpty)
                Pill(
                  car.condition,
                  car.condition == 'Running' ? PL.green : PL.yellow,
                ),
              if (car.status != CarStatus.garage)
                Pill(car.status.label, statusColor(car.status)),
            ],
          ),
        ],
        if (car.plate.isNotEmpty || car.km != null) ...[
          const SizedBox(height: 8),
          Text(
            [
              if (car.km != null)
                car.kmTarih.isEmpty
                    ? '${nf(car.km)} km'
                    : '${nf(car.km)} km on ${fmtD(car.kmTarih)}',
              if (car.plate.isNotEmpty) car.plate,
            ].join(' · '),
            style: const TextStyle(color: PL.muted, fontSize: 13),
          ),
        ],
        const SizedBox(height: 10),
        Text(
          progressText(prog),
          style: TextStyle(
            color: prog.total == 0 ? PL.muted : null,
            fontSize: 13.5,
          ),
        ),
        if (prog.total > 0) ...[
          const SizedBox(height: 5),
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
          ? GestureDetector(
              onTap: () => showPhotoFull(context, car.photo, car.title),
              child: NetPhoto(imageUrl: car.photo, fit: BoxFit.cover),
            )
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
  final bool quiet; // secondary, e.g. costs
  const _Tile(
    this.icon,
    this.label,
    this.sub,
    this.onTap, {
    this.quiet = false,
  });
  @override
  Widget build(BuildContext context) => Material(
    color: quiet ? PL.surface2 : PL.surface,
    borderRadius: BorderRadius.circular(8),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        constraints: const BoxConstraints(minHeight: 88),
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: quiet ? PL.muted : PL.yellow, size: 24),
            const SizedBox(height: 8),
            Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 15,
                color: quiet ? PL.muted : PL.text,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              sub,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: PL.muted, fontSize: 13),
            ),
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
    for (final b in st.buildOf(car.id)) ...[
      if (b.fittedOn.isNotEmpty)
        TimelineEntry(
          b.fittedOn,
          'Work',
          b.name,
          ['Installed', if (b.number.isNotEmpty) b.number].join(' · '),
          Icons.settings_outlined,
          page: () => PartRecordPage(car: car, itemId: b.id),
        ),
      if (b.removedOn.isNotEmpty)
        TimelineEntry(
          b.removedOn,
          'Work',
          b.name,
          ['Removed', if (b.number.isNotEmpty) b.number].join(' · '),
          Icons.settings_outlined,
          page: () => PartRecordPage(car: car, itemId: b.id),
        ),
    ],
    for (final d in st.docsOf(car.id))
      if (d.tarih.isNotEmpty)
        TimelineEntry(
          d.tarih,
          'Documents',
          d.title.isEmpty ? d.kind : d.title,
          d.kind,
          Icons.description_outlined,
          page: () => DocsPage(carId: car.id),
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
        chips: const ['Work', 'Photos', 'Notes', 'Documents', 'Changes'],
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
          return ListView.builder(
            padding: const EdgeInsets.only(bottom: 40),
            itemCount: rows.length,
            itemBuilder: (_, i) => rows[i],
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
            _head('RESTORATION PROGRESS'),
            Text(
              progressText(overall),
              style: TextStyle(
                color: overall.total == 0 ? PL.muted : PL.text,
                fontSize: 15,
              ),
            ),
            const SizedBox(height: 8),
            if (overall.total > 0) ...[
              _bar('All planned work', overall, PL.green),
              for (final e in areas.entries) _bar(e.key, e.value, PL.green),
            ],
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
