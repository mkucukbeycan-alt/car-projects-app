// A car's dossier: what opens when you tap its bay. A big picture, the name,
// and nine doors into the car's records; build sheet, timeline and gallery
// first, costs last. Plus the car's own timeline.
import 'package:material_ui/material_ui.dart';

import '../bay_picture.dart';
import '../format.dart';
import '../logos.dart';
import '../silhouettes.dart' show namedPaint;
import 'project.dart' show projectBar;
import '../models.dart';
import '../net_photo.dart';
import '../progress.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'build_sheet.dart';
import 'car_editor.dart' show CarEditor;
import 'spec.dart' show SpecEditor;
import 'vehicle.dart';
import 'docs.dart';
import 'jobs.dart';
import 'maint.dart';
import 'notebook.dart' show NoteEditor;
import 'part_record.dart';

/// The old vehicle dossier: now the Home of the vehicle page.
class DossierPage extends StatelessWidget {
  final String carId;
  const DossierPage({super.key, required this.carId});

  @override
  Widget build(BuildContext context) => VehiclePage(carId: carId);
}

/// The swatch colour for a car: its paint, else a named colour in its
/// colour text, else grey.
Color swatchOf(Car c) {
  if (c.paint != null) return Color(c.paint!);
  final v = namedPaint(c.color);
  return v == null ? PL.muted : Color(v);
}

/// The top of the dossier: the car's own photo beside the facts that
/// identify it (make, model, year, generation, colour, engine, gearbox,
/// drive), changes marked against the factory.
class IdPanel extends StatelessWidget {
  final Car car;

  /// Inside the vehicle page (redesign stage 1 polish): no logo or name
  /// (the bar above has them), photo beside the facts on a phone, and one
  /// sentence of status instead of counts and the progress bar (the
  /// dashboard's project block has it).
  final bool compact;
  final String status;
  const IdPanel({
    super.key,
    required this.car,
    this.compact = false,
    this.status = '',
  });

  String _now(String key) {
    final l = car.spec.where((l) => l.key == key).firstOrNull;
    if (l == null) return '';
    return l.now.isNotEmpty ? l.now : l.factory;
  }

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final fs = compact ? 13.5 : 15.0;
    final showCond =
        car.condition.isNotEmpty && !(compact && status.isNotEmpty);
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
        if (brand != null && !compact) ...[
          LogoBadge(brand, size: 44),
          const SizedBox(height: 8),
        ],
        if (!compact)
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
          Text(
            sub,
            style: TextStyle(color: PL.muted, fontSize: fs),
          ),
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
                child: Text(car.color, style: TextStyle(fontSize: fs)),
              ),
            ],
          ),
        ],
        if (mech.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(mech, style: TextStyle(fontSize: fs)),
        ],
        for (final l in changedMech) ...[
          const SizedBox(height: 6),
          Text(
            '${l.now} · Modified from ${l.factory}',
            style: TextStyle(color: PL.yellow, fontSize: fs),
          ),
        ],
        if (drive != null && !drive.changed && drive.factory.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(drive.factory, style: TextStyle(fontSize: fs)),
        ],
        // In the compact panel the status sentence starts with the
        // condition, so the condition pill would repeat it.
        if (showCond || car.status != CarStatus.garage) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (showCond)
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
        if (compact) ...[
          if (status.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              status,
              style: const TextStyle(fontSize: 14, color: PL.yellow),
            ),
          ],
          // Owner 2026-12-17: the car's details could not be changed from
          // the simple Home; the facts are now a door to both editors.
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
              icon: const Icon(Icons.edit, size: 18),
              label: const Text('Edit car details'),
              onPressed: () => editCarDetails(context, car),
            ),
          ),
        ] else ...[
          const SizedBox(height: 10),
          ?projectBar(st.wishOf(car.id), size: 13.5),
          Text(
            outstandingText(st.wishOf(car.id)),
            style: const TextStyle(fontSize: 13.5),
          ),
        ],
      ],
    );
    final panel = Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: PL.surface,
        borderRadius: BorderRadius.circular(10),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final photo = _Hero(car: car);
          // Phone: the picture large on top, the facts under it (owner
          // UAT V-27).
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
    if (!compact) return panel;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => editCarDetails(context, car),
        child: panel,
      ),
    );
  }
}

/// What can be changed about the car itself, in two places: the car record
/// (name, year, colour, plate, km, photo) and the spec lines (engine,
/// gearbox, body, drive, factory and now). Opened from the Home facts.
Future<void> editCarDetails(BuildContext context, Car car) async {
  final pick = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(
              'Change car details',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.directions_car_outlined),
            title: const Text('Name, year, colour, plate, km, photo'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.pop(c, 'car'),
          ),
          ListTile(
            leading: const Icon(Icons.alt_route),
            title: const Text('Engine, gearbox, body, drive'),
            subtitle: const Text('As it left the factory and as it is now'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.pop(c, 'spec'),
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
  if (!context.mounted || pick == null) return;
  openPage(
    context,
    pick == 'spec' ? SpecEditor(car: car) : CarEditor(car: car),
  );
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
        p.when,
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
    if (car == null) return const DeletedCarPage();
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
