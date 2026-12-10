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
import 'car_photos.dart';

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
  final parts = st.buildOf(car.id);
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

class _PhotosTabState extends State<PhotosTab> {
  String role = ''; // '' = all; 'Inbox' = not described yet
  String sys = '';
  String q = '';

  static const _months = [
    'January', 'February', 'March', 'April', 'May', 'June', 'July', //
    'August', 'September', 'October', 'November', 'December',
  ];

  String _month(String d) {
    if (d.length == 4) return d; // year only
    if (d.length < 7) return 'No date';
    final m = int.tryParse(d.substring(5, 7)) ?? 0;
    return m < 1 || m > 12 ? d : '${_months[m - 1]} ${d.substring(0, 4)}';
  }

  @override
  Widget build(BuildContext context) {
    final car = widget.car;
    final st = StoreScope.of(context);
    final parts = {for (final b in st.buildOf(car.id)) b.id: b};
    // By when the scene was taken when known, else when it was uploaded.
    final all = [...st.photosOf(car.id)]
      ..sort((a, b) => histSortKey(b.when).compareTo(histSortKey(a.when)));
    final words = q.toLowerCase().split(RegExp(r'\s+'))..remove('');
    final shown = all.where((p) {
      if (role == 'Inbox' && !p.inInbox) return false;
      if (role.isNotEmpty && role != 'Inbox' && !p.allRoles.contains(role)) {
        return false;
      }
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
    final byMonth = <String, List<CarPhoto>>{};
    for (final p in shown) {
      byMonth.putIfAbsent(_month(p.when), () => []).add(p);
    }
    int count(String r) => r == 'Inbox'
        ? all.where((p) => p.inInbox).length
        : all.where((p) => p.allRoles.contains(r)).length;
    Widget chip(String label, bool sel, VoidCallback tap, {IconData? icon}) =>
        Padding(
          padding: const EdgeInsets.only(right: 6),
          child: FilterChip(
            avatar: icon == null ? null : Icon(icon, size: 16),
            label: Text(label),
            selected: sel,
            onSelected: (_) => tap(),
          ),
        );
    Widget box(Widget w) => SliverToBoxAdapter(child: w);
    return CustomScrollView(
      slivers: [
        box(
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Find photos: part, number, caption',
                isDense: true,
              ),
              onChanged: (v) => setState(() => q = v),
            ),
          ),
        ),
        box(
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Row(
              children: [
                chip('All ${all.length}', role.isEmpty, () {
                  setState(() => role = '');
                }),
                for (final r in [...photoRoles, 'Inbox'])
                  if (count(r) > 0)
                    chip(
                      '${r == 'Inbox' ? 'Not described' : r} ${count(r)}',
                      role == r,
                      () => setState(() => role = role == r ? '' : r),
                    ),
              ],
            ),
          ),
        ),
        box(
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
        ),
        // Thumbnails in a grid, built only as they scroll into view.
        for (final e in byMonth.entries) ...[
          box(SectionTitle('${e.key} (${e.value.length})')),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            sliver: SliverGrid.builder(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 150,
                mainAxisSpacing: 6,
                crossAxisSpacing: 6,
              ),
              itemCount: e.value.length,
              itemBuilder: (context, i) => LayoutBuilder(
                builder: (context, b) => PhotoTile(
                  e.value[i],
                  size: b.maxWidth,
                  // Full screen, to swipe through every photo shown here
                  // in this order (owner 2026-12-10).
                  onTap: () {
                    final flat = [for (final l in byMonth.values) ...l];
                    openCarPhotos(
                      context,
                      car,
                      flat,
                      index: flat.indexOf(e.value[i]),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
        if (all.isEmpty)
          box(
            const Empty(
              'No photos yet. Tap "Take photo": pick what it shows and the '
              'system, then shoot. Before, progress and after photos build '
              'the car\'s story.',
            ),
          )
        else if (shown.isEmpty)
          box(const Empty('No photos match.')),
        const SliverPadding(padding: EdgeInsets.only(bottom: 96)),
      ],
    );
  }
}
