// One part's record: its photo and identity on top, then the facts
// (system, maker, position, dates, factory and current configuration),
// then its photo evidence, work history and catalogue reference.
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../format.dart';
import '../models.dart';
import '../net_photo.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'build_sheet.dart';
import 'car_photos.dart';

/// Work and changes that name this part: the automatic history, notes and
/// jobs, newest first. Costs are left out.
List<(String, String, String)> partHistory(Store st, Car car, BuildItem b) {
  final n = b.name.toLowerCase();
  if (n.isEmpty) return const [];
  final out = <(String, String, String)>[];
  for (final x in st.notesOf(car.id)) {
    final t = '${x.title} ${x.outcome}'.toLowerCase();
    if (t.contains(n)) out.add((x.tarih, x.kind, x.title));
  }
  for (final j in st.jobsOf(car.id)) {
    final t = [
      j.title,
      j.note,
      for (final l in j.lines) l.item,
    ].join(' ').toLowerCase();
    if (t.contains(n)) out.add((j.tarih, 'Job', j.title));
  }
  out.sort((a, b) => b.$1.compareTo(a.$1));
  return out;
}

class PartRecordPage extends StatelessWidget {
  final Car car;
  final String itemId;
  const PartRecordPage({super.key, required this.car, required this.itemId});

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final b = st.buildOf(car.id).where((x) => x.id == itemId).firstOrNull;
    if (b == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('This part was removed.')),
      );
    }
    final ph = st.photosOfItem(car.id, b.id);
    final cover =
        ph
            .where(
              (p) =>
                  p.role == 'Part identification' ||
                  p.role == 'Installation proof',
            )
            .firstOrNull ??
        ph.firstOrNull;
    final hist = partHistory(st, car, b);
    final facts = <(String, String)>[
      (
        'System',
        [b.system, if (b.subcomponent.isNotEmpty) b.subcomponent].join(' / '),
      ),
      if (b.also.isNotEmpty) ('Also in', b.also.join(', ')),
      if (b.unit.isNotEmpty) ('Detail', b.unit),
      if (b.brand.isNotEmpty) ('Manufacturer', b.brand),
      if (b.position.isNotEmpty) ('Position', b.position),
      if (b.fittedOn.isNotEmpty) ('Installation date', fmtD(b.fittedOn)),
      if (b.removedOn.isNotEmpty) ('Removal date', fmtD(b.removedOn)),
      ('Originality', b.originality),
      ('Installation', b.where == 'Fitted' ? 'Installed' : b.where),
      ('Verification', b.confidence),
      if (b.catRef.isNotEmpty) ('Catalogue', b.catRef),
      for (final i in st.items.where((i) => b.items.contains(i.id)))
        (
          'Physical part',
          [i.name, if (i.partNo.isNotEmpty) i.partNo, i.state].join(' · '),
        ),
    ];
    final head = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          b.name,
          style: const TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w700,
            height: 1.15,
          ),
        ),
        if (b.brand.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(b.brand, style: const TextStyle(color: PL.muted, fontSize: 15)),
        ],
        if (b.number.isNotEmpty) ...[
          const SizedBox(height: 6),
          SelectableText(
            b.number,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
        ],
        const SizedBox(height: 8),
        PartBadges(b),
      ],
    );
    final picture = ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: AspectRatio(
        aspectRatio: 4 / 3,
        child: cover == null
            ? Container(
                color: PL.surface,
                child: InkWell(
                  onTap: () => addPhoto(
                    context,
                    st,
                    car,
                    items: [b.id],
                    role: 'Part identification',
                    system: b.system,
                  ),
                  child: const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.add_a_photo_outlined,
                        size: 36,
                        color: PL.muted,
                      ),
                      SizedBox(height: 6),
                      Text(
                        'Add a photo of this part',
                        style: TextStyle(color: PL.muted),
                      ),
                    ],
                  ),
                ),
              )
            : InkWell(
                onTap: () =>
                    openPage(context, PhotoPage(car: car, photo: cover)),
                child: NetPhoto(imageUrl: cover.url, fit: BoxFit.cover),
              ),
      ),
    );
    return Scaffold(
      appBar: AppBar(
        title: const Text('Component record'),
        actions: [
          IconButton(
            tooltip: 'Edit',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () =>
                openPage(context, BuildItemPage(car: car, item: b)),
          ),
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'replace') await replacePart(context, car, b);
              if (v == 'move' && context.mounted) {
                await quickPlace(context, car, b);
              }
            },
            itemBuilder: (c) => [
              if (b.place == 'Fitted')
                const PopupMenuItem(
                  value: 'replace',
                  child: Text('Replace with a new part'),
                ),
              const PopupMenuItem(
                value: 'move',
                child: Text('Change installation status'),
              ),
            ],
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
            children: [
              LayoutBuilder(
                builder: (context, box) => box.maxWidth < 560
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [picture, const SizedBox(height: 14), head],
                      )
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(flex: 9, child: picture),
                          const SizedBox(width: 18),
                          Expanded(flex: 11, child: head),
                        ],
                      ),
              ),
              const Divider(height: 32),
              for (final (k, v) in facts)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 140,
                        child: Text(k, style: const TextStyle(color: PL.muted)),
                      ),
                      Expanded(child: Text(v, textAlign: TextAlign.right)),
                    ],
                  ),
                ),
              if (b.note.isNotEmpty) ...[
                const Divider(height: 28),
                const Text('Notes', style: TextStyle(color: PL.muted)),
                const SizedBox(height: 6),
                Text(b.note),
              ],
              const Divider(height: 32),
              Row(
                children: [
                  for (final (i, (icon, label, go)) in [
                    (
                      Icons.photo_camera_outlined,
                      'Photo evidence (${ph.length})',
                      () => _photos(context, st, b),
                    ),
                    (
                      Icons.history,
                      'Work history (${hist.length})',
                      () => _history(context, hist),
                    ),
                    (
                      Icons.menu_book_outlined,
                      'Catalog reference',
                      () => _catalog(context, b),
                    ),
                  ].indexed) ...[
                    if (i > 0) const SizedBox(width: 10),
                    Expanded(
                      child: Material(
                        color: PL.surface,
                        borderRadius: BorderRadius.circular(8),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: go,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: 16,
                              horizontal: 6,
                            ),
                            child: Column(
                              children: [
                                Icon(icon, color: PL.yellow),
                                const SizedBox(height: 8),
                                Text(
                                  label,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(fontSize: 13.5),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _photos(BuildContext context, Store st, BuildItem b) => openPage(
    context,
    Scaffold(
      appBar: AppBar(title: Text('Photos · ${b.name}')),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add_a_photo_outlined),
        label: const Text('Add photo'),
        onPressed: () => addPhoto(
          context,
          st,
          car,
          items: [b.id],
          role: 'Installation proof',
          system: b.system,
        ),
      ),
      body: ListenableBuilder(
        listenable: st,
        builder: (context, _) {
          final ph = st.photosOfItem(car.id, b.id);
          if (ph.isEmpty) {
            return const Empty('No photos of this part yet.');
          }
          return GridView.extent(
            maxCrossAxisExtent: 180,
            padding: const EdgeInsets.all(12),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            children: [
              for (final (i, p) in ph.indexed)
                PhotoTile(
                  p,
                  size: 180,
                  onTap: () => openCarPhotos(context, car, ph, index: i),
                ),
            ],
          );
        },
      ),
    ),
  );

  void _history(BuildContext context, List<(String, String, String)> h) =>
      openPage(
        context,
        Scaffold(
          appBar: AppBar(title: const Text('Work history')),
          body: h.isEmpty
              ? const Empty(
                  'Nothing recorded for this part yet. Jobs and notes that '
                  'name it show up here.',
                )
              : ListView(
                  children: [
                    for (final (d, kind, title) in h)
                      ListTile(
                        leading: Icon(
                          kind == 'Job'
                              ? Icons.build_outlined
                              : kind == 'Change'
                              ? Icons.change_history
                              : Icons.sticky_note_2_outlined,
                        ),
                        title: Text(title),
                        subtitle: Text(
                          [if (d.isNotEmpty) fmtD(d), kind].join(' · '),
                        ),
                      ),
                  ],
                ),
        ),
      );

  Future<void> _catalog(BuildContext context, BuildItem b) async {
    final r = b.catRef.trim();
    if (r.startsWith('http')) {
      await launchUrl(Uri.parse(r), mode: LaunchMode.externalApplication);
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Catalog reference'),
        content: Text(
          r.isEmpty
              ? 'No catalogue reference yet. Add one with Edit (e.g. the '
                    'PET page and item number, or a link).'
              : r,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}
