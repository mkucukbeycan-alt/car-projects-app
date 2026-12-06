// A car's dossier: what opens when you tap its bay. A big picture, the name,
// and nine doors into the car's records; build sheet, timeline and gallery
// first, costs last. Plus the car's own timeline.
import 'package:material_ui/material_ui.dart';

import '../bay_picture.dart';
import '../format.dart';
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
    final tiles = <(IconData, String, String, VoidCallback)>[
      (
        Icons.fact_check_outlined,
        'Build sheet',
        '${build.length - off} fitted · current configuration',
        () => open(1),
      ),
      (
        Icons.history,
        'Timeline',
        'Vehicle history',
        () => openPage(context, TimelinePage(carId: car.id)),
      ),
      (
        Icons.photo_library_outlined,
        'Gallery',
        '${photos.length} photos · evidence',
        () => open(2),
      ),
      (
        Icons.build_outlined,
        'Work & tasks',
        '$openJobs open · ${st.jobsOf(car.id).length} done',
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
            : '${docs.length} papers · registration, insurance',
        () => openPage(context, DocsPage(carId: car.id)),
      ),
      (
        Icons.compare_arrows,
        'Factory vs now',
        changed == 0 ? 'Modifications' : '$changed modified',
        () => openPage(context, SpecEditor(car: car)),
      ),
      (
        Icons.auto_awesome_outlined,
        'Before & after',
        '${ba.length} photos',
        () => openPage(context, ShowcasePage(carId: car.id)),
      ),
      (
        Icons.account_balance_wallet_outlined,
        'Costs',
        'Project expenditure',
        () => open(4),
      ),
    ];
    final title = [
      if (car.year != null) '${car.year}',
      car.make,
      car.model,
    ].where((x) => x.isNotEmpty).join(' ');
    return Scaffold(
      appBar: AppBar(
        title: Text(car.name.isEmpty ? title : car.name),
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
          constraints: const BoxConstraints(maxWidth: 900),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 96),
            children: [
              _Hero(car: car),
              const SizedBox(height: 14),
              Text(
                title.isEmpty ? car.title : title,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                [
                  'Vehicle dossier',
                  if (car.color.isNotEmpty) car.color,
                  if (car.plate.isNotEmpty) car.plate,
                  if (car.status != CarStatus.garage) car.status.label,
                ].join(' · '),
                style: const TextStyle(color: PL.muted),
              ),
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (context, box) {
                  final cols = box.maxWidth >= 560 ? 3 : 2;
                  final w = (box.maxWidth - (cols - 1) * 10) / cols;
                  return Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final (icon, label, sub, go) in tiles)
                        SizedBox(width: w, child: _Tile(icon, label, sub, go)),
                    ],
                  );
                },
              ),
              const SizedBox(height: 8),
              _ProgressCard(car: car),
              SpecCard(car: car),
            ],
          ),
        ),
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
      aspectRatio: 16 / 9,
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
    color: PL.surface2,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(8),
      side: const BorderSide(color: PL.border),
    ),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        constraints: const BoxConstraints(minHeight: 96),
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: PL.text),
            const SizedBox(height: 8),
            Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
            ),
            const SizedBox(height: 2),
            Text(
              sub,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: PL.muted, fontSize: 12.5),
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
