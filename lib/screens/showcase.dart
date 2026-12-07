// Before and after: the restoration shown by area (exterior, engine bay,
// interior). Presentation mode is for showing the car to others: big
// pictures and the work, never costs, invoices or private notes.
import 'package:material_ui/material_ui.dart';

import '../brand.dart';
import '../format.dart';
import '../models.dart';
import '../net_photo.dart';
import '../progress.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'build_sheet.dart';
import 'photos_tab.dart';

/// A before photo and an after photo of the same thing.
class BeforeAfter {
  final String title;
  final CarPhoto? before;
  final CarPhoto? after;
  const BeforeAfter(this.title, this.before, this.after);
}

/// The pairs of an area: one per part that has both a before and an after
/// photo, then the area as a whole (first before, last after).
/// In [presentation], photos the owner left out are skipped before
/// pairing, so a left-out photo is never shown and never replaced by an
/// unrelated one (UX-02).
Map<String, List<BeforeAfter>> showcaseOf(
  Store st,
  Car car, {
  bool presentation = false,
}) {
  final parts = {for (final b in st.buildOf(car.id)) b.id: b};
  final photos = [
    for (final p in st.photosOf(car.id))
      if (!presentation || !p.leaveOut) p,
  ]..sort((a, b) => a.when.compareTo(b.when));
  bool ba(String r) => r == 'Before' || r == 'After';
  final out = <String, List<BeforeAfter>>{};
  for (final area in showcaseAreas) {
    final mine = photos.where((p) {
      if (!p.allRoles.any(ba)) return false;
      return {
        photoSystem(p, parts),
        ...p.also,
      }.any((s) => showcaseAreaOf(s) == area);
    }).toList();
    if (mine.isEmpty) continue;
    final pairs = <BeforeAfter>[];
    final used = <String>{};
    // Pairs per part, by the purpose each photo has for that part: one
    // photo can be After for one part and Before for another.
    for (final id in {for (final p in mine) ...p.items}) {
      final b = mine.where(
        (p) => p.items.contains(id) && p.roleFor(id) == 'Before',
      );
      final a = mine.where(
        (p) => p.items.contains(id) && p.roleFor(id) == 'After',
      );
      if (b.isEmpty || a.isEmpty || b.first.id == a.last.id) continue;
      pairs.add(BeforeAfter(parts[id]?.name ?? area, b.first, a.last));
      used
        ..add(b.first.id)
        ..add(a.last.id);
    }
    // Photos without a matching part are shown on their own, never
    // paired with an unrelated picture.
    for (final p in mine.where((p) => !used.contains(p.id))) {
      final r = ba(p.role) ? p.role : p.roles.values.firstWhere(ba);
      final title = p.caption.isNotEmpty
          ? p.caption
          : p.items.map((i) => parts[i]?.name).nonNulls.firstOrNull ?? area;
      pairs.add(
        BeforeAfter(title, r == 'Before' ? p : null, r == 'After' ? p : null),
      );
    }
    out[area] = pairs;
  }
  return out;
}

/// The warning shown before presenting (UX-02): what is shown as typed or
/// photographed, what is never shown, and how many photos are left out.
String presentationWarning(int leftOut) => [
  'Presentation shows big photos, the car\'s name, part names and Work '
      'done titles exactly as entered.',
  'The registration (plate) and VIN fields, costs, invoices and notes are '
      'never displayed.',
  'Information inside a photo or typed into a title is not automatically '
      'redacted: a number plate, a VIN, a face or private text there will be '
      'visible. Nothing is blurred.',
  leftOut == 0
      ? 'No photos are left out. To leave one out, open it and switch on '
            '"Leave out of presentation".'
      : '$leftOut photo${leftOut == 1 ? ' is' : 's are'} left out '
            '(switch on the photo).',
].join('\n\n');

/// Asks first, with the warning, then opens presentation mode.
Future<void> startPresentation(BuildContext context, Store st, Car car) async {
  final n = st.photosOf(car.id).where((p) => p.leaveOut).length;
  final ok = await confirm(
    context,
    'Before you present',
    presentationWarning(n),
    ok: 'Present',
  );
  if (ok && context.mounted) {
    await openPage(context, ShowcasePage(carId: car.id, presentation: true));
  }
}

class ShowcasePage extends StatelessWidget {
  final String carId;
  final bool presentation; // for others: no costs, no notes, no editing
  const ShowcasePage({
    super.key,
    required this.carId,
    this.presentation = false,
  });

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final car = st.car(carId);
    if (car == null) return const DeletedCarPage();
    final areas = showcaseOf(st, car, presentation: presentation);
    final title = [
      if (car.year != null) '${car.year}',
      car.make,
      car.model,
    ].where((x) => x.isNotEmpty).join(' ');
    final changed = st
        .buildOf(car.id)
        .where((b) => b.changed && b.place == 'Fitted')
        .toList();
    final jobs = [...st.jobsOf(car.id)]
      ..sort((a, b) => b.tarih.compareTo(a.tarih));
    return Scaffold(
      appBar: AppBar(
        title: presentation
            ? Row(
                children: [
                  const BrandIcon(size: 28),
                  const SizedBox(width: 10),
                  Flexible(child: Text(title)),
                ],
              )
            : const Text('Before & after'),
        actions: [
          if (!presentation)
            TextButton.icon(
              icon: const Icon(Icons.slideshow_outlined),
              label: const Text('Present'),
              onPressed: () => startPresentation(context, st, car),
            ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 40),
            children: [
              if (presentation) ...[
                const Center(child: SizedBox(height: 110, child: BrandLogo())),
                const SizedBox(height: 8),
                Text(
                  car.name.isEmpty ? title : car.name,
                  style: PL.display(30),
                ),
                Text(
                  [
                    if (car.color.isNotEmpty) car.color,
                    'restoration',
                  ].join(' · '),
                  style: const TextStyle(color: PL.muted),
                ),
                const SizedBox(height: 8),
              ],
              if (areas.isEmpty)
                const Empty(
                  'No before or after photos yet. Take a photo and pick '
                  'Before or After, with the system or the part.',
                ),
              for (final e in areas.entries) ...[
                SectionTitle(e.key),
                for (final pair in e.value)
                  _PairCard(car: car, pair: pair, presentation: presentation),
              ],
              if (presentation && changed.isNotEmpty) ...[
                const SectionTitle('What was changed'),
                for (final b in changed)
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.check, color: PL.green),
                    title: Text(b.name),
                    subtitle: Text(
                      [
                        b.system,
                        b.origin,
                      ].where((x) => x.isNotEmpty).join(' · '),
                    ),
                  ),
              ],
              if (presentation && jobs.isNotEmpty) ...[
                const SectionTitle('Work done'),
                for (final j in jobs.take(30))
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.build_outlined, size: 18),
                    title: Text(j.title),
                    subtitle: Text(fmtD(j.tarih)),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _PairCard extends StatelessWidget {
  final Car car;
  final BeforeAfter pair;
  final bool presentation;
  const _PairCard({
    required this.car,
    required this.pair,
    required this.presentation,
  });

  @override
  Widget build(BuildContext context) {
    final b = pair.before, a = pair.after;
    return Card(
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (b != null && a != null && MediaQuery.sizeOf(context).width >= 760)
            Row(
              children: [
                Expanded(
                  child: AspectRatio(
                    aspectRatio: 4 / 3,
                    child: _One(b, 'BEFORE · ${fmtD(b.when)}'),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: AspectRatio(
                    aspectRatio: 4 / 3,
                    child: _One(a, 'AFTER · ${fmtD(a.when)}'),
                  ),
                ),
              ],
            )
          else
            AspectRatio(
              aspectRatio: 4 / 3,
              child: b != null && a != null
                  ? BeforeAfterSlider(before: b, after: a)
                  : _One(b ?? a!, b != null ? 'BEFORE' : 'AFTER'),
            ),
          ListTile(
            title: Text(pair.title),
            subtitle: Text(
              [
                if (b != null) 'Before ${fmtD(b.when)}',
                if (a != null) 'After ${fmtD(a.when)}',
              ].join(' · '),
            ),
            trailing: presentation ? null : const Icon(Icons.chevron_right),
            onTap: presentation
                ? null
                : () =>
                      openPage(context, PhotoPage(car: car, photo: (a ?? b)!)),
          ),
        ],
      ),
    );
  }
}

class _One extends StatelessWidget {
  final CarPhoto p;
  final String label;
  const _One(this.p, this.label);
  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      NetPhoto(imageUrl: p.url, fit: BoxFit.cover),
      Positioned(left: 8, top: 8, child: _Tag(label)),
      // Only reachable in the owner's view: presentation skips these.
      if (p.leaveOut)
        const Positioned(
          right: 8,
          bottom: 8,
          child: _Tag('NOT IN PRESENTATION'),
        ),
    ],
  );
}

class _Tag extends StatelessWidget {
  final String text;
  const _Tag(this.text);
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: .6),
      borderRadius: BorderRadius.circular(4),
    ),
    child: Text(
      text,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: .8,
      ),
    ),
  );
}

/// Drag the line to wipe between the before and the after photo.
class BeforeAfterSlider extends StatefulWidget {
  final CarPhoto before;
  final CarPhoto after;
  const BeforeAfterSlider({
    super.key,
    required this.before,
    required this.after,
  });
  @override
  State<BeforeAfterSlider> createState() => _BeforeAfterSliderState();
}

class _BeforeAfterSliderState extends State<BeforeAfterSlider> {
  double x = .5;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) => GestureDetector(
      onHorizontalDragUpdate: (d) =>
          setState(() => x = (d.localPosition.dx / c.maxWidth).clamp(0.0, 1.0)),
      onTapDown: (d) =>
          setState(() => x = (d.localPosition.dx / c.maxWidth).clamp(0.0, 1.0)),
      child: Stack(
        fit: StackFit.expand,
        children: [
          NetPhoto(imageUrl: widget.after.url, fit: BoxFit.cover),
          ClipRect(
            clipper: _LeftOf(x),
            child: NetPhoto(imageUrl: widget.before.url, fit: BoxFit.cover),
          ),
          Positioned(
            left: c.maxWidth * x - 1,
            top: 0,
            bottom: 0,
            child: Container(width: 2, color: Colors.white),
          ),
          Positioned(
            left: c.maxWidth * x - 16,
            top: c.maxHeight / 2 - 16,
            child: const CircleAvatar(
              radius: 16,
              backgroundColor: Colors.white,
              child: Icon(Icons.compare_arrows, size: 18, color: PL.bg),
            ),
          ),
          const Positioned(left: 8, top: 8, child: _Tag('BEFORE')),
          const Positioned(right: 8, top: 8, child: _Tag('AFTER')),
        ],
      ),
    ),
  );
}

class _LeftOf extends CustomClipper<Rect> {
  final double x;
  _LeftOf(this.x);
  @override
  Rect getClip(Size s) => Rect.fromLTWH(0, 0, s.width * x, s.height);
  @override
  bool shouldReclip(_LeftOf old) => old.x != x;
}
