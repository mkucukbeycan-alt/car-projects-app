// Search everything in the garage: cars, parts on the cars, notes and
// decisions, wishlist, jobs, photo captions, spare parts and the shelf.
import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'build_sheet.dart';
import 'car_page.dart';
import 'jobs.dart';
import 'notebook.dart' show NoteEditor, WishEditor;
import 'workshop.dart';

class Hit {
  final String kind;
  final IconData icon;
  final String title;
  final String sub;
  final Widget Function() page;
  const Hit(this.kind, this.icon, this.title, this.sub, this.page);
}

bool _has(String q, List<String> fields) {
  for (final f in fields) {
    if (f.toLowerCase().contains(q)) return true;
  }
  return false;
}

/// Everything that matches [query] (two letters or more), cars first.
List<Hit> searchGarage(Store st, String query) {
  final q = query.trim().toLowerCase();
  if (q.length < 2) return const [];
  final out = <Hit>[];
  for (final c in st.cars) {
    if (_has(q, [c.title, c.make, c.model, c.plate, c.vin, c.color])) {
      out.add(
        Hit(
          'Cars',
          Icons.directions_car_outlined,
          c.title,
          [c.plate, c.vin].where((x) => x.isNotEmpty).join(' · '),
          () => CarPage(carId: c.id),
        ),
      );
    }
  }
  for (final c in st.cars) {
    for (final b in st.buildOf(c.id)) {
      if (_has(q, [b.name, b.unit, b.number, b.note, b.system])) {
        out.add(
          Hit(
            'Parts on the cars',
            Icons.fact_check_outlined,
            b.name,
            [c.title, b.number, b.where].where((x) => x.isNotEmpty).join(' · '),
            () => BuildItemPage(car: c, item: b),
          ),
        );
      }
    }
  }
  for (final c in st.cars) {
    for (final n in st.notesOf(c.id)) {
      if (_has(q, [n.title, n.why, n.outcome, n.alt, n.group])) {
        out.add(
          Hit(
            n.kind == 'Change' ? 'Changes' : 'Notes and decisions',
            n.kind == 'Change' ? Icons.history : Icons.edit_note,
            n.title,
            [
              c.title,
              n.kind,
              if (n.tarih.isNotEmpty) fmtD(n.tarih),
            ].join(' · '),
            () => NoteEditor(car: c, note: n),
          ),
        );
      }
    }
  }
  for (final c in st.cars) {
    for (final w in st.wishOf(c.id)) {
      if (_has(q, [w.title, w.why, w.parts, w.note])) {
        out.add(
          Hit(
            'Wishlist',
            Icons.star_outline,
            w.title,
            '${c.title} · ${w.status}',
            () => WishEditor(car: c, item: w),
          ),
        );
      }
    }
  }
  for (final c in st.cars) {
    for (final j in st.jobsOf(c.id)) {
      if (_has(q, [j.title, j.note])) {
        out.add(
          Hit(
            'Jobs',
            Icons.handyman_outlined,
            j.title,
            [c.title, if (j.tarih.isNotEmpty) fmtD(j.tarih)].join(' · '),
            () => JobEditor(car: c, job: j),
          ),
        );
      }
    }
  }
  for (final c in st.cars) {
    for (final p in st.photosOf(c.id)) {
      if (_has(q, [p.caption, p.role, p.system])) {
        out.add(
          Hit(
            'Photos',
            Icons.photo_outlined,
            p.caption.isEmpty ? p.role : p.caption,
            [c.title, if (p.tarih.isNotEmpty) fmtD(p.tarih)].join(' · '),
            () => PhotoPage(car: c, photo: p),
          ),
        );
      }
    }
  }
  for (final p in st.parts) {
    if (_has(q, [p.name, p.partNo, p.note, p.place])) {
      out.add(
        Hit(
          'Spare parts',
          Icons.inventory_2_outlined,
          p.name,
          [p.partNo, p.status, p.place].where((x) => x.isNotEmpty).join(' · '),
          () => PartEditor(part: p),
        ),
      );
    }
  }
  for (final s in st.shelf) {
    if (_has(q, [s.name, s.brand, s.kind, s.note, s.place, s.usedOn])) {
      out.add(
        Hit(
          'Tools and supplies',
          Icons.handyman_outlined,
          s.name,
          [s.brand, s.qty, s.place].where((x) => x.isNotEmpty).join(' · '),
          () => ShelfEditor(item: s),
        ),
      );
    }
  }
  return out;
}

class SearchPage extends StatefulWidget {
  const SearchPage({super.key});
  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final ctl = TextEditingController();

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final hits = searchGarage(st, ctl.text);
    final groups = <String, List<Hit>>{};
    for (final h in hits) {
      groups.putIfAbsent(h.kind, () => []).add(h);
    }
    return Scaffold(
      appBar: AppBar(title: Text('SEARCH', style: PL.display(26))),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              controller: ctl,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: 'Part number, part, note, photo caption…',
                suffixIcon: ctl.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear',
                        icon: const Icon(Icons.close),
                        onPressed: () => setState(ctl.clear),
                      ),
              ),
            ),
          ),
          Expanded(
            child: ctl.text.trim().length < 2
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'Search every car, part, note, job, photo caption, '
                        'spare part and shelf item.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: PL.muted),
                      ),
                    ),
                  )
                : hits.isEmpty
                ? const Center(
                    child: Text(
                      'Nothing found.',
                      style: TextStyle(color: PL.muted),
                    ),
                  )
                : ListView(
                    children: [
                      for (final e in groups.entries) ...[
                        SectionTitle('${e.key} · ${e.value.length}'),
                        for (final h in e.value.take(40))
                          ListTile(
                            leading: Icon(h.icon),
                            title: Text(
                              h.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: h.sub.isEmpty
                                ? null
                                : Text(
                                    h.sub,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                            onTap: () => openPage(context, h.page()),
                          ),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
