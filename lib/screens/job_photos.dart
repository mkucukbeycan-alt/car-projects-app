// Photos of a Work done record (owner 2026-12-11: "How can I add photos
// under a work done activity"). The job keeps the ids of car photos, so a
// photo lives once in the car's gallery and can show several jobs. New
// photos are taken or picked here and filed in the gallery as "During".
import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../models.dart';
import '../net_photo.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'build_sheet.dart' show addPhoto;
import 'car_photos.dart' show openCarPhotos;

/// The Photos section of the Work done editor.
class JobPhotos extends StatelessWidget {
  final Car car;
  final List<String> ids;
  final ValueChanged<List<String>> onChanged;

  /// What new photos are called in the gallery (the job's title).
  final String Function() caption;
  const JobPhotos({
    super.key,
    required this.car,
    required this.ids,
    required this.onChanged,
    required this.caption,
  });

  Future<void> _add(BuildContext context, {required bool camera}) async {
    final st = StoreScope.of(context);
    final got = await addPhoto(
      context,
      st,
      car,
      role: 'During',
      caption: caption().trim(),
      camera: camera,
      many: !camera,
    );
    if (got.isNotEmpty) onChanged([...ids, ...got]);
  }

  Future<void> _link(BuildContext context) async {
    final st = StoreScope.of(context);
    final picked = await pickCarPhotos(
      context,
      st.photosOf(car.id),
      already: ids.toSet(),
    );
    if (picked != null && picked.isNotEmpty) onChanged([...ids, ...picked]);
  }

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final byId = {for (final p in st.photosOf(car.id)) p.id: p};
    final shown = [for (final id in ids) ?byId[id]];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          'Photos',
          trailing: PopupMenuButton<String>(
            key: const ValueKey('job-photos-add'),
            tooltip: 'Add photos',
            onSelected: (v) => switch (v) {
              'camera' => _add(context, camera: true),
              'gallery' => _add(context, camera: false),
              _ => _link(context),
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'camera',
                child: ListTile(
                  leading: Icon(Icons.photo_camera_outlined),
                  title: Text('Take photo'),
                ),
              ),
              PopupMenuItem(
                value: 'gallery',
                child: ListTile(
                  leading: Icon(Icons.photo_library_outlined),
                  title: Text('From phone gallery'),
                ),
              ),
              PopupMenuItem(
                value: 'link',
                child: ListTile(
                  leading: Icon(Icons.add_link),
                  title: Text('Choose from car photos'),
                ),
              ),
            ],
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.add_a_photo_outlined, color: PL.red, size: 20),
                  SizedBox(width: 6),
                  Text('Add', style: TextStyle(color: PL.red)),
                ],
              ),
            ),
          ),
        ),
        if (shown.isEmpty)
          const Text(
            'No photos yet. Take or pick photos of this work; they are also '
            'kept in the car\'s photos.',
            style: TextStyle(color: PL.muted, fontSize: 12),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (i, p) in shown.indexed)
                _Thumb(
                  key: ValueKey('job-photo-${p.id}'),
                  photo: p,
                  onTap: () => openCarPhotos(context, car, shown, index: i),
                  onRemove: () async {
                    if (await confirm(
                      context,
                      'Take this photo off the work?',
                      'It stays in the car\'s photos.',
                      ok: 'Take off',
                    )) {
                      onChanged([...ids]..remove(p.id));
                    }
                  },
                ),
            ],
          ),
      ],
    );
  }
}

class _Thumb extends StatelessWidget {
  final CarPhoto photo;
  final VoidCallback onTap, onRemove;
  const _Thumb({
    super.key,
    required this.photo,
    required this.onTap,
    required this.onRemove,
  });
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 96,
    height: 96,
    child: Stack(
      children: [
        Positioned.fill(
          child: InkWell(
            onTap: onTap,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: NetPhoto(
                imageUrl: photo.thumb.isNotEmpty ? photo.thumb : photo.url,
                fit: BoxFit.cover,
              ),
            ),
          ),
        ),
        Positioned(
          right: 0,
          top: 0,
          child: IconButton(
            tooltip: 'Take off this work',
            visualDensity: VisualDensity.compact,
            style: IconButton.styleFrom(backgroundColor: Colors.black54),
            icon: const Icon(Icons.close, size: 16, color: Colors.white),
            onPressed: onRemove,
          ),
        ),
      ],
    ),
  );
}

/// Lets you tick car photos, newest first; returns their ids.
Future<List<String>?> pickCarPhotos(
  BuildContext context,
  List<CarPhoto> photos, {
  Set<String> already = const {},
}) {
  final list = [
    for (final p in photos)
      if (!already.contains(p.id)) p,
  ]..sort((a, b) => b.when.compareTo(a.when));
  return Navigator.of(context)
      .push<List<String>>(MaterialPageRoute(builder: (_) => _PickPhotos(list)));
}

class _PickPhotos extends StatefulWidget {
  final List<CarPhoto> photos;
  const _PickPhotos(this.photos);
  @override
  State<_PickPhotos> createState() => _PickPhotosState();
}

class _PickPhotosState extends State<_PickPhotos> {
  final chosen = <String>[];
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Choose car photos')),
    body: widget.photos.isEmpty
        ? const Empty('No other photos of this car yet.')
        : GridView.extent(
            maxCrossAxisExtent: 120,
            padding: const EdgeInsets.all(8),
            mainAxisSpacing: 6,
            crossAxisSpacing: 6,
            children: [
              for (final p in widget.photos)
                GestureDetector(
                  key: ValueKey('pick-${p.id}'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(
                    () => chosen.contains(p.id)
                        ? chosen.remove(p.id)
                        : chosen.add(p.id),
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      const ColoredBox(color: PL.surface2),
                      NetPhoto(
                        imageUrl: p.thumb.isNotEmpty ? p.thumb : p.url,
                        fit: BoxFit.cover,
                      ),
                      if (chosen.contains(p.id))
                        Container(
                          color: Colors.black45,
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.check_circle,
                            color: PL.green,
                            size: 36,
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
    bottomNavigationBar: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: FilledButton(
          key: const ValueKey('pick-photos-done'),
          onPressed: chosen.isEmpty
              ? null
              : () => Navigator.pop(context, chosen),
          child: Text(
            chosen.isEmpty
                ? 'Tick the photos to add'
                : 'Add ${chosen.length} photo${chosen.length == 1 ? '' : 's'}',
          ),
        ),
      ),
    ),
  );
}

/// Lets you pick a Work done record of the car, newest first, leaving out
/// [already]. Returns its id.
Future<String?> pickJobFor(
  BuildContext context,
  List<Job> jobs, {
  Set<String> already = const {},
}) {
  final list = [
    for (final j in jobs)
      if (!already.contains(j.id)) j,
  ]..sort((a, b) => b.tarih.compareTo(a.tarih));
  return showDialog<String>(
    context: context,
    builder: (d) => SimpleDialog(
      title: const Text('Which Work done?'),
      children: [
        for (final j in list)
          SimpleDialogOption(
            key: ValueKey('pick-job-${j.id}'),
            onPressed: () => Navigator.pop(d, j.id),
            child: Text('${fmtD(j.tarih)} · ${j.title}'),
          ),
        if (list.isEmpty)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('No other Work done records yet.'),
          ),
      ],
    ),
  );
}
