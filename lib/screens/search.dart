// Search everything in the garage: cars, parts on the cars, notes and
// decisions, wishlist, jobs, photo captions, spare parts and the shelf, and
// (UAT-3) costs, budget lines, maintenance, car documents, garage running
// costs and Factory vs now lines. Costs show only here, in the owner's app;
// presentation mode has no search.
import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../plan.dart' show doneHistory;
import '../store.dart';
import '../systems.dart';
import '../tidy_parts.dart';
import '../theme.dart';
import '../widgets.dart';
import 'build_sheet.dart';
import 'cost_editor.dart';
import 'docs.dart' show DocEditor;
import 'car_page.dart';
import 'jobs.dart';
import 'library.dart';
import 'maint.dart' show MaintEditor;
import 'notebook.dart' show NoteEditor, WishEditor;
import 'part_record.dart';
import 'spec.dart' show FactoryVsNowPage;
import 'inventory.dart' show ItemPage;
import 'workshop.dart';
import '../privacy.dart';

class Hit {
  final String kind;
  final IconData icon;
  final String title;
  final String sub;
  final Widget Function() page;
  final String carId; // '' for garage things (spares, shelf)
  /// Parts: the system they are listed under in the results.
  final String system;
  const Hit(
    this.kind,
    this.icon,
    this.title,
    this.sub,
    this.page, [
    this.carId = '',
    this.system = '',
  ]);
}

/// Result groups split by system on the page (owner 2026-12-15).
const _bySystem = {'Parts on the cars', 'Car facts'};

/// What the type filter offers, and which result groups each covers.
const searchKinds = {
  'Parts': ['Parts on the cars'],
  'Facts': ['Car facts'],
  'Notes': ['Notes and decisions', 'Changes'],
  'Photos': ['Photos'],
  'Work done': ['Work done'],
  'Maintenance': ['Maintenance plan'],
  'Wishlist': ['Wishlist'],
  'Costs': ['Costs', 'Budget', 'Garage running costs'],
  'Documents': ['Documents', 'Factory vs now'],
  'Spares & shelf': ['Spare parts', 'Tools and supplies'],
  'Library': ['Library'],
};

bool _has(String q, List<String> fields) {
  if (q.isEmpty) return true;
  for (final f in fields) {
    if (f.toLowerCase().contains(q)) return true;
  }
  return false;
}

/// Everything that matches [query] (two letters or more), cars first.
/// [car] keeps one car's things (and spares fitted to it); [kind] is a key
/// of [searchKinds]. With a filter set, an empty query lists everything.
List<Hit> searchGarage(
  Store st,
  String query, {
  String car = '',
  String kind = '',
  bool finances = false,
}) {
  final q = query.trim().toLowerCase();
  // Private finances (lib/privacy.dart) only when the lock is opened, even
  // with the Costs type picked (owner UAT V-28).
  final money = finances;
  if (q.length < 2 && car.isEmpty && kind.isEmpty) return const [];
  if (q.length == 1) return const [];
  final all = _search(st, q);
  return [
    for (final h in all)
      if ((car.isEmpty || h.carId == car) &&
          (kind.isEmpty || (searchKinds[kind] ?? []).contains(h.kind)) &&
          (kind.isNotEmpty || q.isNotEmpty || h.kind != 'Changes') &&
          (money || !privateSearchGroups.contains(h.kind)))
        h,
  ];
}

List<Hit> _search(Store st, String q) {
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
          c.id,
        ),
      );
    }
  }
  for (final c in st.cars) {
    final lines = st.buildOf(c.id);
    final byId = {for (final b in lines) b.id: b};
    // Units first, each followed by what sits on it, then the rest.
    final order = [
      for (final b in lines)
        if (isUnitLine(b, lines)) ...[b, ...allLinesOn(b.id, lines)],
    ];
    final seen = {for (final b in order) b.id};
    for (final b in [...order, ...lines.where((b) => !seen.contains(b.id))]) {
      final unit = byId[b.on];
      if (_has(q, [
        b.name,
        b.unit,
        b.number,
        b.note,
        b.system,
        b.subcomponent,
        ...b.also,
        unit?.name ?? '',
      ])) {
        out.add(
          Hit(
            b.isFact ? 'Car facts' : 'Parts on the cars',
            b.isFact
                ? Icons.info_outline
                : isUnitLine(b, lines)
                ? systemIcons[unitSystem(b)] ?? Icons.settings
                : unit != null
                ? Icons.subdirectory_arrow_right
                : systemIcons[b.system] ?? Icons.build_outlined,
            b.name,
            [
              c.title,
              if (unit != null) 'on ${unit.name}',
              b.number,
              if (!b.isFact) b.status,
            ].where((x) => x.isNotEmpty).join(' · '),
            () => PartRecordPage(car: c, itemId: b.id),
            c.id,
            unit != null ? unitSystem(unit) : b.system,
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
            c.id,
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
            c.id,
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
            'Work done',
            Icons.handyman_outlined,
            j.title,
            [c.title, if (j.tarih.isNotEmpty) fmtD(j.tarih)].join(' · '),
            () => JobEditor(car: c, job: j),
            c.id,
          ),
        );
      }
    }
  }
  for (final c in st.cars) {
    for (final p in st.photosOf(c.id)) {
      if (_has(q, [p.caption, p.role, p.system, p.partNo, p.note])) {
        out.add(
          Hit(
            'Photos',
            Icons.photo_outlined,
            p.caption.isEmpty ? p.role : p.caption,
            [c.title, if (p.tarih.isNotEmpty) fmtD(p.tarih)].join(' · '),
            () => PhotoPage(car: c, photo: p),
            c.id,
          ),
        );
      }
    }
  }
  for (final c in st.cars) {
    // Costs and budget: links shown on the result, never as extra results.
    final budgetById = {for (final b in st.budgetOf(c.id)) b.id: b};
    for (final x in st.costsOf(c.id)) {
      if (_has(q, [x.item, x.note, x.project, x.tutarF])) {
        final b = budgetById[x.budget];
        out.add(
          Hit(
            'Costs',
            Icons.receipt_long_outlined,
            x.item,
            [
              c.title,
              if (x.tutar != null) amt(x.tutar, x.pb),
              if (x.tarih.isNotEmpty) fmtD(x.tarih),
              if (b != null) '→ budget: ${b.item}',
            ].join(' · '),
            () => CostEditor(car: c, cost: x),
            c.id,
          ),
        );
      }
    }
    for (final b in st.budgetOf(c.id)) {
      if (_has(q, [b.item, b.note, b.project, b.who])) {
        final n = st.costsOf(c.id).where((x) => x.budget == b.id).length;
        out.add(
          Hit(
            'Budget',
            Icons.savings_outlined,
            b.item,
            [
              c.title,
              if (b.tutar != null) amt(b.tutar, b.pb),
              if (n > 0) '→ $n payment${n == 1 ? '' : 's'}',
            ].join(' · '),
            () => BudgetEditor(car: c, budget: b),
            c.id,
          ),
        );
      }
    }
    for (final m in st.maintOf(c.id)) {
      if (_has(q, [m.item, m.group, m.every, m.note])) {
        out.add(
          Hit(
            'Maintenance plan',
            Icons.build_circle_outlined,
            m.item,
            [
              c.title,
              if (m.every.isNotEmpty) m.every,
              if (doneHistory(m, st.jobsOf(c.id)).lastOrNull case final d?)
                'last ${d.date}',
            ].join(' · '),
            () => MaintEditor(car: c, item: m),
            c.id,
          ),
        );
      }
    }
    // Library documents are found below, once (ADR-9).
    for (final d in st.docsOf(c.id).where((d) => !d.fromLib)) {
      if (_has(q, [d.title, d.kind, d.note])) {
        out.add(
          Hit(
            'Documents',
            Icons.description_outlined,
            d.title.isEmpty ? d.kind : d.title,
            [
              c.title,
              d.kind,
              if (d.tarih.isNotEmpty) fmtD(d.tarih),
            ].join(' · '),
            () => DocEditor(car: c, doc: d),
            c.id,
          ),
        );
      }
    }
    for (final l in c.spec) {
      if (_has(q, [l.key, l.factory, l.now, l.note])) {
        out.add(
          Hit(
            'Factory vs now',
            Icons.compare_arrows,
            l.key,
            [
              c.title,
              l.factory,
              if (l.changed) '→ ${l.now}',
            ].where((x) => x.isNotEmpty).join(' · '),
            () => FactoryVsNowPage(carId: c.id),
            c.id,
          ),
        );
      }
    }
  }
  for (final g in st.gcosts) {
    if (_has(q, [g.item, g.kind, g.note])) {
      out.add(
        Hit(
          'Garage running costs',
          Icons.home_work_outlined,
          g.item,
          [
            g.kind,
            if (g.tutar != null) amt(g.tutar, g.pb),
            if (g.monthly) 'monthly',
            if (g.tarih.isNotEmpty) fmtD(g.tarih),
          ].join(' · '),
          () => GarageCostEditor(cost: g),
        ),
      );
    }
  }
  for (final i in st.items) {
    if (_has(q, [i.name, i.partNo, i.brand, i.note, i.location])) {
      out.add(
        Hit(
          'Spare parts',
          Icons.inventory_2_outlined,
          i.name,
          [
            i.partNo,
            i.state,
            st.car(i.carId)?.title ?? 'Workshop',
            i.location,
          ].where((x) => x.isNotEmpty).join(' · '),
          () => ItemPage(item: i),
          i.carId,
        ),
      );
    }
  }
  final copied = {for (final i in st.items) i.id};
  for (final p in st.parts) {
    if (copied.contains(p.id)) continue; // shown as its inventory copy
    if (_has(q, [p.name, p.partNo, p.note, p.place])) {
      out.add(
        Hit(
          'Spare parts',
          Icons.inventory_2_outlined,
          p.name,
          [p.partNo, p.status, p.place].where((x) => x.isNotEmpty).join(' · '),
          () => PartEditor(part: p),
          p.carId,
        ),
      );
    }
  }
  for (final l in st.library) {
    if (_has(q, [l.title, l.kind, l.note, l.system])) {
      out.add(
        Hit(
          'Library',
          libraryIcon(l),
          l.name,
          librarySub(st, l, withKind: true),
          () => LibraryEditor(item: l),
          l.cars.firstOrNull ?? '',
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
  /// Where the search starts: a car id and a type of [searchKinds] ('' =
  /// all). The chips can widen it.
  final String car;
  final String kind;
  const SearchPage({super.key, this.car = '', this.kind = ''});
  @override
  State<SearchPage> createState() => _SearchPageState();
}

/// A system's name above its parts in the results.
class _SystemHead extends StatelessWidget {
  final String system;
  final int count;
  const _SystemHead(this.system, this.count);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
    child: Row(
      children: [
        Icon(
          systemIcons[system] ?? Icons.category_outlined,
          size: 18,
          color: PL.yellow,
        ),
        const SizedBox(width: 8),
        Text(system, style: const TextStyle(color: PL.yellow, fontSize: 14)),
        const SizedBox(width: 6),
        Text('$count', style: const TextStyle(color: PL.muted, fontSize: 13)),
      ],
    ),
  );
}

class _SearchPageState extends State<SearchPage> {
  final ctl = TextEditingController();
  late String car = widget.car;
  late String kind = widget.kind;

  /// Off again every time the page opens (privacy, board 2026-12-08).
  bool finances = false;

  /// Most results shown of a group until he asks for all of them.
  static const _first = 40;

  /// Groups opened in full, until the search changes.
  final _all = <String>{};

  List<Widget> _hits(BuildContext context, String group, List<Hit> list) => [
    for (final h in _all.contains(group) ? list : list.take(_first))
      _tile(context, h),
    if (list.length > _first && !_all.contains(group))
      Align(
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: TextButton(
            key: ValueKey('search-all-$group'),
            onPressed: () => setState(() => _all.add(group)),
            child: Text('Show all ${list.length}'),
          ),
        ),
      ),
  ];

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final hits = searchGarage(
      st,
      ctl.text,
      car: car,
      kind: kind,
      finances: finances,
    );
    final browsing = ctl.text.trim().length < 2 && car.isEmpty && kind.isEmpty;
    final hidden = finances
        ? 0
        : searchGarage(
                st,
                ctl.text,
                car: car,
                kind: kind,
                finances: true,
              ).length -
              hits.length;
    final groups = <String, List<Hit>>{};
    for (final h in hits) {
      groups.putIfAbsent(h.kind, () => []).add(h);
    }
    return Scaffold(
      appBar: AppBar(
        title: Text('SEARCH', style: PL.display(26)),
        actions: [
          IconButton(
            tooltip: finances
                ? 'Hide private finances'
                : 'Include private finances',
            isSelected: finances,
            icon: const Icon(Icons.lock_outline),
            selectedIcon: const Icon(Icons.lock_open, color: PL.yellow),
            onPressed: () => setState(() => finances = !finances),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              controller: ctl,
              onChanged: (_) => setState(_all.clear),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: 'Part number, part, cost, note, document…',
                suffixIcon: ctl.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear',
                        icon: const Icon(Icons.close),
                        onPressed: () => setState(() {
                          ctl.clear();
                          _all.clear();
                        }),
                      ),
              ),
            ),
          ),
          _chips(
            [('', 'All cars'), for (final c in st.cars) (c.id, c.title)],
            car,
            (v) => setState(() {
              car = v;
              _all.clear();
            }),
          ),
          _chips(
            [('', 'Everything'), for (final k in searchKinds.keys) (k, k)],
            kind,
            (v) => setState(() {
              kind = v;
              _all.clear();
            }),
          ),
          const SizedBox(height: 4),
          if (hidden > 0)
            ListTile(
              dense: true,
              leading: const Icon(Icons.lock_outline, color: PL.muted),
              title: Text(
                '$hidden private finance '
                '${hidden == 1 ? 'result is' : 'results are'} hidden. Tap the '
                'lock to show ${hidden == 1 ? 'it' : 'them'}.',
                style: const TextStyle(color: PL.muted),
              ),
              onTap: () => setState(() => finances = true),
            ),
          Expanded(
            child: browsing
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'Type to search, or pick a car or a type above to '
                        'see everything in it.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: PL.muted),
                      ),
                    ),
                  )
                : hits.isEmpty && hidden > 0
                ? const SizedBox.shrink()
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
                        if (_bySystem.contains(e.key))
                          for (final (sys, list) in _systemsOf(e.value)) ...[
                            _SystemHead(sys, list.length),
                            ..._hits(context, '${e.key}/$sys', list),
                          ]
                        else
                          ..._hits(context, e.key, e.value),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  /// [hits] by system, in the order of [systems].
  List<(String, List<Hit>)> _systemsOf(List<Hit> hits) {
    final g = <String, List<Hit>>{};
    for (final h in hits) {
      g.putIfAbsent(h.system, () => []).add(h);
    }
    return [
      for (final s in [
        ...systems,
        ...g.keys.where((k) => !systems.contains(k)),
      ])
        if (g[s] != null) (s, g[s]!),
    ];
  }

  Widget _tile(BuildContext context, Hit h) => ListTile(
    leading: Icon(h.icon),
    title: Text(h.title, maxLines: 2, overflow: TextOverflow.ellipsis),
    subtitle: h.sub.isEmpty
        ? null
        : Text(h.sub, maxLines: 1, overflow: TextOverflow.ellipsis),
    onTap: () => openPage(context, h.page()),
  );

  Widget _chips(
    List<(String, String)> opts,
    String value,
    ValueChanged<String> pick,
  ) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
    child: Row(
      children: [
        for (final (v, l) in opts)
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: ChoiceChip(
              label: Text(l),
              selected: value == v,
              onSelected: (_) => pick(v),
            ),
          ),
      ],
    ),
  );
}
