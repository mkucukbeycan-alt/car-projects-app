// Evidence references (Phase 4, used by Factory vs now in Phase 6): a
// pointer to a document, photo or library item that already exists, so
// nothing is uploaded twice. Stored as 'doc:<id>', 'photo:<id>' or
// 'lib:<id>' on the record that cites it.
import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../models.dart';
import '../net_photo.dart';
import '../store.dart';
import '../widgets.dart';

/// What [ref] points at, for a list: (kind, title, date), or null when the
/// record is gone (the reference checker lists those).
(String, String, String)? evidenceOf(Store st, String carId, String ref) {
  final i = ref.indexOf(':');
  if (i < 1) return null;
  final kind = ref.substring(0, i), id = ref.substring(i + 1);
  switch (kind) {
    case 'doc':
      final d = st.docsOf(carId).where((x) => x.id == id).firstOrNull;
      return d == null
          ? null
          : ('Document', d.title.isEmpty ? d.kind : d.title, d.tarih);
    case 'photo':
      final p = st.photosOf(carId).where((x) => x.id == id).firstOrNull;
      return p == null
          ? null
          : ('Photo', p.caption.isEmpty ? p.role : p.caption, p.when);
    case 'lib':
      final l = st.library.where((x) => x.id == id).firstOrNull;
      return l == null ? null : ('Library', l.title, '');
  }
  return null;
}

/// Lets you pick an existing document, photo or library item of [car].
/// Returns its reference, or null when cancelled.
Future<String?> pickEvidence(BuildContext context, Store st, Car car) {
  final refs = <(String, String, String, String, String)>[
    for (final d in st.docsOf(car.id))
      (
        'doc:${d.id}',
        'Document',
        d.title.isEmpty ? d.kind : d.title,
        d.tarih,
        d.thumb,
      ),
    for (final p in st.photosOf(car.id))
      (
        'photo:${p.id}',
        'Photo',
        [p.caption, p.role].where((x) => x.isNotEmpty).join(' · '),
        p.when,
        p.thumb,
      ),
    // Linked library documents are listed above as this car's documents;
    // general ones (no car) can be picked too.
    for (final l in st.library)
      if (l.cars.isEmpty) ('lib:${l.id}', 'Library', l.title, '', l.thumb),
  ];
  return showDialog<String>(
    context: context,
    builder: (d) => _Pick(refs: refs),
  );
}

class _Pick extends StatefulWidget {
  final List<(String, String, String, String, String)> refs;
  const _Pick({required this.refs});
  @override
  State<_Pick> createState() => _PickState();
}

class _PickState extends State<_Pick> {
  String q = '';
  String kind = '';
  @override
  Widget build(BuildContext context) {
    final shown = [
      for (final r in widget.refs)
        if ((kind.isEmpty || r.$2 == kind) && matchesQuery(q, [r.$3, r.$4])) r,
    ];
    return AlertDialog(
      title: const Text('Which document or photo?'),
      content: SizedBox(
        width: 520,
        height: 460,
        child: Column(
          children: [
            TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search',
              ),
              onChanged: (v) => setState(() => q = v),
            ),
            ChoiceRow(
              const ['Document', 'Photo', 'Library'],
              kind,
              (v) => setState(() => kind = kind == v ? '' : v),
            ),
            Expanded(
              child: shown.isEmpty
                  ? const Center(child: Text('Nothing matches.'))
                  : ListView(
                      children: [
                        for (final r in shown.take(200))
                          ListTile(
                            dense: true,
                            leading: SizedBox(
                              width: 44,
                              height: 44,
                              child: r.$5.isEmpty
                                  ? Icon(
                                      r.$2 == 'Photo'
                                          ? Icons.photo_outlined
                                          : Icons.description_outlined,
                                    )
                                  : NetPhoto(imageUrl: r.$5, fit: BoxFit.cover),
                            ),
                            title: Text(r.$3.isEmpty ? r.$2 : r.$3),
                            subtitle: Text(
                              [
                                r.$2,
                                if (r.$4.isNotEmpty) fmtD(r.$4),
                              ].join(' · '),
                            ),
                            onTap: () => Navigator.pop(context, r.$1),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}
