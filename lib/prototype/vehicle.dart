// B + C. The vehicle: one header, one section bar, one adaptive dashboard.
//
// Every vehicle has the same nine sections in the same order, so the owner
// always finds Knowledge, Work, Maintenance, Investigations, Parts, Photos,
// Documents and the private Finances in the same place. The dashboard
// (Home) is built from blocks; which blocks appear, and in what order, follows
// from the car's records, its current priorities and what the owner pinned.
import 'package:material_ui/material_ui.dart';

import '../bay_picture.dart';
import '../logos.dart';
import '../systems.dart';
import '../theme.dart';
import 'demo_data.dart';
import 'frame.dart';
import 'quick_add.dart';
import 'ui.dart';

enum Section {
  home,
  work,
  maintenance,
  investigations,
  knowledge,
  parts,
  photos,
  documents,
  finances,
}

Section sectionOf(String s) =>
    Section.values.firstWhere((x) => x.name == s, orElse: () => Section.home);

extension SectionText on Section {
  String get label => switch (this) {
    Section.home => 'Home',
    Section.work => 'Work plan',
    Section.maintenance => 'Maintenance',
    Section.investigations => 'Investigations',
    Section.knowledge => 'Knowledge',
    Section.parts => 'Parts',
    Section.photos => 'Photos',
    Section.documents => 'Documents',
    Section.finances => 'Finances',
  };
  IconData get icon => switch (this) {
    Section.home => Icons.dashboard_outlined,
    Section.work => Icons.assignment_outlined,
    Section.maintenance => Icons.event_repeat_outlined,
    Section.investigations => Icons.manage_search,
    Section.knowledge => Icons.menu_book_outlined,
    Section.parts => Icons.inventory_2_outlined,
    Section.photos => Icons.photo_library_outlined,
    Section.documents => Icons.folder_outlined,
    Section.finances => Icons.lock_outline,
  };
}

class VehiclePage extends StatelessWidget {
  final DVehicle vehicle;
  final Section section;
  const VehiclePage({
    super.key,
    required this.vehicle,
    this.section = Section.home,
  });

  void _open(BuildContext context, Section s) {
    if (s == section) return;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        settings: RouteSettings(name: '/car/${vehicle.id}/${s.name}'),
        pageBuilder: (_, _, _) => VehiclePage(vehicle: vehicle, section: s),
        transitionDuration: Duration.zero,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context);
    final content = switch (section) {
      Section.home => Dashboard(
        vehicle: vehicle,
        open: (s) => _open(context, s),
      ),
      Section.work => WorkSection(vehicle),
      Section.maintenance => MaintSection(vehicle),
      Section.investigations => InvestigationsSection(vehicle),
      Section.knowledge => KnowledgeSection(vehicle),
      Section.parts => PartsSection(vehicle),
      Section.photos => PhotosSection(vehicle),
      Section.documents => DocsSection(vehicle),
      Section.finances => FinancesSection(vehicle),
    };
    return Frame(
      vehicle: vehicle,
      body: Column(
        children: [
          _Header(vehicle: vehicle, compact: section != Section.home),
          if (!wide)
            sectionPicker
                ? _SectionPickerBar(
                    current: section,
                    onTap: (s) => _open(context, s),
                  )
                : _SectionStrip(
                    current: section,
                    onTap: (s) => _open(context, s),
                  ),
          Expanded(
            child: wide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _SectionList(
                        current: section,
                        onTap: (s) => _open(context, s),
                      ),
                      const VerticalDivider(width: 1),
                      Expanded(child: content),
                    ],
                  )
                : content,
          ),
        ],
      ),
    );
  }
}

/// Car header: back to the garage, logo, name, status, search in this car.
class _Header extends StatelessWidget {
  final DVehicle vehicle;
  final bool compact;
  const _Header({required this.vehicle, required this.compact});

  @override
  Widget build(BuildContext context) {
    final car = vehicle.car;
    final brand = Logos.forCar(car.logo, car.make);
    final wide = isWide(context);
    final showArt = !compact;
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF26282C), PL.bg],
        ),
        border: Border(bottom: BorderSide(color: PL.border)),
      ),
      padding: const EdgeInsets.fromLTRB(4, 4, 8, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          IconButton(
            tooltip: 'Garage',
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst),
          ),
          if (showArt)
            SizedBox(
              width: wide ? 260 : 150,
              height: wide ? 96 : 64,
              child: BayPicture(car),
            )
          else if (brand != null)
            LogoBadge(brand, size: 30),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (showArt && brand != null) ...[
                      LogoBadge(brand, size: 20),
                      const SizedBox(width: 6),
                    ],
                    Flexible(
                      child: Text(
                        car.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: PL.heading(wide ? 26 : 19),
                      ),
                    ),
                  ],
                ),
                Text(
                  [vehicle.role, if (vehicle.km != '—') vehicle.km].join(' · '),
                  style: const TextStyle(fontSize: 12.5, color: PL.muted),
                ),
                if (showArt)
                  Text(
                    vehicle.status,
                    style: const TextStyle(fontSize: 12.5, color: brass),
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Search this car',
            icon: const Icon(Icons.search),
            onPressed: () => Navigator.of(context).pushNamed('/search'),
          ),
        ],
      ),
    );
  }
}

/// Which phone section navigation is shown: the scrolling strip (false) or
/// the compact picker (true, opened with `?nav=picker`). For review only.
bool sectionPicker = false;

/// Phone alternative (board, 2026-12-08): one row with the current section,
/// a Home shortcut and "All sections", which opens a sheet with all nine as
/// a 3 × 3 grid, so Parts, Photos and Documents are never off screen.
class _SectionPickerBar extends StatelessWidget {
  final Section current;
  final ValueChanged<Section> onTap;
  const _SectionPickerBar({required this.current, required this.onTap});

  Future<void> _sheet(BuildContext context) async {
    final s = await showModalBottomSheet<Section>(
      context: context,
      backgroundColor: PL.surface2,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
          child: GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 1.25,
            children: [
              for (final x in Section.values)
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => Navigator.of(c).pop(x),
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: x == current ? PL.red : PL.border,
                        width: x == current ? 2 : 1,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          x.icon,
                          size: 26,
                          color: x == current ? PL.text : PL.muted,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          x.label,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: x == current ? PL.text : PL.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (s != null) onTap(s);
  }

  @override
  Widget build(BuildContext context) => Container(
    height: 48,
    padding: const EdgeInsets.symmetric(horizontal: 8),
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: PL.border)),
    ),
    child: Row(
      children: [
        Expanded(
          child: InkWell(
            onTap: () => _sheet(context),
            child: Row(
              children: [
                Icon(current.icon, size: 20, color: PL.text),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    current.label,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const Icon(Icons.arrow_drop_down, color: PL.muted),
              ],
            ),
          ),
        ),
        if (current != Section.home)
          TextButton.icon(
            onPressed: () => onTap(Section.home),
            icon: const Icon(Icons.dashboard_outlined, size: 18),
            label: const Text('Home'),
          ),
        TextButton.icon(
          onPressed: () => _sheet(context),
          icon: const Icon(Icons.apps, size: 18),
          label: const Text('All sections'),
        ),
      ],
    ),
  );
}

/// Phone: the sections as one scrolling strip under the header.
class _SectionStrip extends StatelessWidget {
  final Section current;
  final ValueChanged<Section> onTap;
  const _SectionStrip({required this.current, required this.onTap});

  @override
  Widget build(BuildContext context) => Container(
    height: 46,
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: PL.border)),
    ),
    child: ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      children: [
        for (final s in Section.values)
          InkWell(
            onTap: () => onTap(s),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: s == current ? PL.red : Colors.transparent,
                    width: 2.5,
                  ),
                ),
              ),
              alignment: Alignment.center,
              child: Row(
                children: [
                  if (s == Section.finances) ...[
                    const Icon(Icons.lock_outline, size: 14, color: PL.muted),
                    const SizedBox(width: 3),
                  ],
                  Text(
                    s.label,
                    style: TextStyle(
                      fontSize: 13.5,
                      color: s == current ? PL.text : PL.muted,
                      fontWeight: s == current
                          ? FontWeight.w600
                          : FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}

/// Desktop: the same sections as a list beside the content.
class _SectionList extends StatelessWidget {
  final Section current;
  final ValueChanged<Section> onTap;
  const _SectionList({required this.current, required this.onTap});

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 210,
    child: ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        for (final s in Section.values) ...[
          if (s == Section.finances)
            const Divider(height: 17, indent: 12, endIndent: 12),
          ListTile(
            dense: true,
            selected: s == current,
            selectedTileColor: PL.surface,
            selectedColor: PL.text,
            leading: Icon(
              s.icon,
              size: 20,
              color: s == current ? PL.red : PL.muted,
            ),
            title: Text(s.label, style: const TextStyle(fontSize: 14)),
            onTap: () => onTap(s),
          ),
        ],
      ],
    ),
  );
}

// ---------------------------------------------------------------------------
// Home: the adaptive dashboard.

/// A dashboard block and how relevant it is for this car now.
class _Block {
  final String key;
  final int score;
  final Widget Function(bool pinned) build;
  _Block(this.key, this.score, this.build);
}

class Dashboard extends StatelessWidget {
  final DVehicle vehicle;
  final ValueChanged<Section> open;
  const Dashboard({super.key, required this.vehicle, required this.open});

  /// Every block the architecture offers, each with a relevance computed
  /// from the records. A block with nothing to say is left out. The same
  /// code serves every car; the cars differ only in their records and pins.
  List<_Block> _blocks(BuildContext context) {
    final v = vehicle;
    final out = <_Block>[];
    final must = v.work.where((w) => w.need == Need.must).toList();
    final dueMaint = v.maint.where((m) => m.state == DueState.due).toList();
    final soonDocs = v.docs.where((d) => d.soon).toList();
    final visitWork = v.work
        .where((w) => w.when.contains('visit') && w.parts.isNotEmpty)
        .toList();
    final toSource = [
      for (final w in v.work)
        if (!visitWork.contains(w))
          for (final p in w.parts)
            if (!p.have &&
                p.source != Source.opportunistic &&
                p.source != Source.ordered)
              (w, p),
    ];
    final watch = [
      for (final w in v.work)
        for (final p in w.parts)
          if (p.source == Source.opportunistic) (w, p),
    ];

    if (soonDocs.isNotEmpty || dueMaint.isNotEmpty) {
      out.add(
        _Block(
          'attention',
          100,
          (pin) => Panel(
            title: 'Needs attention',
            icon: Icons.notifications_active_outlined,
            accent: PL.red,
            pinned: pin,
            child: Column(
              children: [
                for (final d in soonDocs)
                  Line(
                    d.title,
                    sub: d.due,
                    lead: const Icon(
                      Icons.event_outlined,
                      size: 18,
                      color: PL.red,
                    ),
                    onTap: () => open(Section.documents),
                  ),
                for (final m in dueMaint)
                  Line(
                    m.item,
                    sub: m.due,
                    lead: const Icon(
                      Icons.build_outlined,
                      size: 18,
                      color: PL.red,
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    }
    if (v.stages.isNotEmpty) {
      out.add(
        _Block(
          'sequence',
          70,
          (pin) => _SequencePanel(v, pinned: pin, open: open),
        ),
      );
    }
    if (visitWork.isNotEmpty) {
      out.add(
        _Block(
          'visit',
          60 + visitWork.length,
          (pin) => _VisitPanel(v, visitWork, pinned: pin),
        ),
      );
    }
    if (v.investigations.isNotEmpty) {
      out.add(
        _Block(
          'investigations',
          40 + 8 * v.investigations.length,
          (pin) => Panel(
            title: 'Under investigation',
            icon: Icons.manage_search,
            pinned: pin,
            action: 'All',
            onAction: () => open(Section.investigations),
            child: Column(
              children: [
                for (final i in v.investigations)
                  Line(
                    i.title,
                    sub: 'Latest: ${i.latest}',
                    lead: const Icon(
                      Icons.help_outline,
                      size: 18,
                      color: PL.metal,
                    ),
                    trail: i.subject.isEmpty
                        ? null
                        : const Icon(
                            Icons.chevron_right,
                            size: 18,
                            color: PL.muted,
                          ),
                    onTap: i.subject.isEmpty
                        ? null
                        : () =>
                              Navigator.of(context)
                                  .pushNamed('/subject/${i.subject}'),
                  ),
              ],
            ),
          ),
        ),
      );
    }
    if (must.isNotEmpty && visitWork.isEmpty && v.stages.isEmpty) {
      out.add(
        _Block(
          'must',
          65,
          (pin) => Panel(
            title: 'Must do',
            icon: Icons.priority_high,
            accent: PL.red,
            pinned: pin,
            action: 'Work plan',
            onAction: () => open(Section.work),
            child: Column(
              children: [
                for (final w in must)
                  Line(
                    w.title,
                    sub: [
                      w.when,
                      if (w.parts.isNotEmpty)
                        'parts ${w.partsHave} of ${w.parts.length} in hand',
                    ].where((x) => x.isNotEmpty).join(' · '),
                    lead: w.parts.isEmpty
                        ? const Icon(
                            Icons.circle_outlined,
                            size: 16,
                            color: PL.red,
                          )
                        : Pips(w.partsHave, w.parts.length),
                    onTap: w.subject.isEmpty
                        ? null
                        : () =>
                              Navigator.of(context)
                                  .pushNamed('/subject/${w.subject}'),
                  ),
              ],
            ),
          ),
        ),
      );
    }
    if (toSource.isNotEmpty) {
      out.add(
        _Block(
          'sourcing',
          45 + toSource.length,
          (pin) => Panel(
            title: 'To obtain',
            icon: Icons.shopping_cart_outlined,
            pinned: pin,
            action: 'Parts',
            onAction: () => open(Section.parts),
            child: Column(
              children: [
                for (final (w, p) in toSource)
                  Line(
                    p.name,
                    sub: 'For: ${w.title}',
                    trail: SourceTag(p.source),
                  ),
              ],
            ),
          ),
        ),
      );
    }
    if (v.maint.isNotEmpty) {
      out.add(
        _Block(
          'maintenance',
          v.carReportsService ? 50 : 35,
          (pin) => Panel(
            title: 'Maintenance',
            icon: Icons.event_repeat_outlined,
            pinned: pin,
            action: v.carReportsService ? null : 'Plan',
            onAction: () => open(Section.maintenance),
            child: Column(
              children: [
                if (v.carReportsService)
                  const Line(
                    'The car tells you when a service is due.',
                    sub: 'Log it here when it is done; no plan to keep.',
                    lead: Icon(Icons.info_outline, size: 18, color: PL.muted),
                  ),
                for (final m
                    in v.maint
                        .where(
                          (m) => m.state != DueState.ok || v.carReportsService,
                        )
                        .take(3))
                  Line(
                    m.item,
                    sub: [
                      m.due,
                      if (m.last.isNotEmpty) 'last: ${m.last}',
                    ].join(' · '),
                    lead: Icon(
                      Icons.circle,
                      size: 10,
                      color: m.state == DueState.ok
                          ? PL.green
                          : m.state == DueState.soon
                          ? brass
                          : PL.red,
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    }
    if (v.docs.any((d) => d.due.isNotEmpty) && soonDocs.isEmpty) {
      out.add(
        _Block(
          'papers',
          15,
          (pin) => Panel(
            title: 'Papers',
            icon: Icons.folder_outlined,
            pinned: pin,
            onAction: () => open(Section.documents),
            child: Column(
              children: [
                for (final d in v.docs.where((d) => d.due.isNotEmpty))
                  Line(d.title, sub: d.due),
              ],
            ),
          ),
        ),
      );
    }
    if (v.subjects.isNotEmpty) {
      out.add(
        _Block(
          'subjects',
          30,
          (pin) => Panel(
            title: 'Technical subjects',
            icon: Icons.hub_outlined,
            pinned: pin,
            action: 'Knowledge',
            onAction: () => open(Section.knowledge),
            child: Column(
              children: [
                for (final id in v.subjects)
                  if (subjectById(id) case final s?)
                    Line(
                      s.title,
                      sub: '${s.path} · ${s.status}',
                      lead: Icon(
                        systemIcons[s.path.split(' › ').first] ??
                            Icons.hub_outlined,
                        size: 18,
                        color: brass,
                      ),
                      trail: const Icon(
                        Icons.chevron_right,
                        size: 18,
                        color: PL.muted,
                      ),
                      onTap: () =>
                          Navigator.of(context).pushNamed('/subject/${s.id}'),
                    ),
              ],
            ),
          ),
        ),
      );
    }
    final ideas = v.work
        .where((w) => w.need == Need.better || w.need == Need.wish)
        .toList();
    if (ideas.isNotEmpty) {
      out.add(
        _Block(
          'ideas',
          20,
          (pin) => Panel(
            title: 'Better to do · wishlist',
            icon: Icons.lightbulb_outline,
            pinned: pin,
            action: 'Work plan',
            onAction: () => open(Section.work),
            child: Column(
              children: [
                for (final w
                    in ideas.where((w) => !visitWork.contains(w)).take(3))
                  Line(w.title, trail: NeedTag(w.need)),
                if (watch.isNotEmpty)
                  Line(
                    'Keep an eye out: ${watch.map((e) => e.$2.name).join(', ')}',
                    lead: const Icon(
                      Icons.visibility_outlined,
                      size: 18,
                      color: PL.muted,
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    }
    out.add(
      _Block(
        'recent',
        5,
        (pin) => Panel(
          title: 'Recent',
          icon: Icons.history,
          pinned: pin,
          child: Column(
            children: [
              for (final e in v.recent)
                Line(
                  e.text,
                  sub: e.date,
                  lead: Icon(eventIcon(e.kind), size: 18, color: PL.muted),
                ),
            ],
          ),
        ),
      ),
    );
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final blocks = _blocks(context);
    final pins = vehicle.pinned;
    blocks.sort((a, b) {
      final pa = pins.indexOf(a.key), pb = pins.indexOf(b.key);
      if (pa >= 0 || pb >= 0) {
        if (pa < 0) return 1;
        if (pb < 0) return -1;
        return pa.compareTo(pb);
      }
      return b.score.compareTo(a.score);
    });
    final built = [for (final b in blocks) b.build(pins.contains(b.key))];
    final wide = MediaQuery.sizeOf(context).width >= 1100;
    final actions = _QuickActions(vehicle);
    if (!wide) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
        children: [actions, const SizedBox(height: 12), ...built],
      );
    }
    // Two columns on a wide screen, most relevant blocks first in each.
    // Left: what to do. Right: context to consult.
    const context_ = {'investigations', 'subjects', 'papers', 'recent'};
    final left = <Widget>[], right = <Widget>[];
    for (final (i, b) in blocks.indexed) {
      (context_.contains(b.key) ? right : left).add(built[i]);
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: pageMax),
        child: Column(
          children: [
            actions,
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: Column(children: left)),
                const SizedBox(width: 12),
                Expanded(child: Column(children: right)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The four entries used most at the car, one tap each.
class _QuickActions extends StatelessWidget {
  final DVehicle v;
  const _QuickActions(this.v);
  @override
  Widget build(BuildContext context) {
    final items = v.stages.isNotEmpty
        ? [
            AddKind.photo,
            AddKind.finding,
            AddKind.measurement,
            AddKind.question,
          ]
        : v.carReportsService
        ? [AddKind.photo, AddKind.workDone, AddKind.finding, AddKind.document]
        : [AddKind.photo, AddKind.finding, AddKind.purchase, AddKind.workDone];
    return Row(
      children: [
        for (final k in items)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  side: const BorderSide(color: PL.border),
                  foregroundColor: PL.text,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                onPressed: () =>
                    Navigator.of(context).pushNamed('/add/${v.id}/${k.name}'),
                child: Column(
                  children: [
                    Icon(k.icon, size: 22, color: brass),
                    const SizedBox(height: 4),
                    Text(k.short, style: const TextStyle(fontSize: 12)),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _VisitPanel extends StatelessWidget {
  final DVehicle v;
  final List<DWork> work;
  final bool pinned;
  const _VisitPanel(this.v, this.work, {required this.pinned});

  @override
  Widget build(BuildContext context) {
    final parts = [for (final w in work) ...w.parts];
    final have = parts.where((p) => p.have).length;
    final abroad = parts.where((p) => p.source == Source.overseas).toList();
    final local = parts.where((p) => p.source == Source.local).toList();
    final visit = parts.where((p) => p.source == Source.atVisit).toList();
    return Panel(
      title: 'Next workshop visit',
      icon: Icons.garage_outlined,
      pinned: pinned,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(work.first.when, style: PL.heading(20)),
          const SizedBox(height: 6),
          for (final w in work)
            Line(
              w.title,
              lead: Pips(w.partsHave, w.parts.length),
              trail: NeedTag(w.need),
              onTap: w.subject.isEmpty
                  ? null
                  : () =>
                        Navigator.of(context)
                            .pushNamed('/subject/${w.subject}'),
            ),
          const Divider(height: 18),
          _Readiness(
            Icons.check_circle,
            PL.green,
            'In hand',
            '$have of ${parts.length}',
          ),
          if (abroad.isNotEmpty)
            _Readiness(
              Icons.flight_land_outlined,
              brass,
              'Order from abroad by February',
              abroad.map((p) => p.name).join(', '),
            ),
          if (local.isNotEmpty)
            _Readiness(
              Icons.storefront_outlined,
              PL.muted,
              'Buy locally, any time before',
              local.map((p) => p.name).join(', '),
            ),
          if (visit.isNotEmpty)
            _Readiness(
              Icons.garage_outlined,
              PL.muted,
              'Workshop supplies at the visit',
              visit.map((p) => p.name).join(', '),
            ),
        ],
      ),
    );
  }
}

class _Readiness extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String text;
  const _Readiness(this.icon, this.color, this.title, this.text);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 17, color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '$title  ',
                  style: TextStyle(
                    color: color,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                TextSpan(
                  text: text,
                  style: const TextStyle(fontSize: 13, color: PL.text),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

class _SequencePanel extends StatelessWidget {
  final DVehicle v;
  final bool pinned;
  final ValueChanged<Section> open;
  const _SequencePanel(this.v, {required this.pinned, required this.open});

  @override
  Widget build(BuildContext context) {
    final current =
        v.stages
            .where((s) => s.state == 'now')
            .map((s) => s.name)
            .firstOrNull ??
        '';
    final now = v.work
        .where((w) => w.need == Need.must && w.stage == current)
        .toList();
    return Panel(
      title: 'Restoration sequence',
      icon: Icons.linear_scale,
      pinned: pinned,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, s) in v.stages.indexed)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: 22,
                    child: Column(
                      children: [
                        Icon(
                          s.state == 'done'
                              ? Icons.check_circle
                              : s.state == 'now'
                              ? Icons.radio_button_checked
                              : Icons.radio_button_unchecked,
                          size: 18,
                          color: s.state == 'done'
                              ? PL.green
                              : s.state == 'now'
                              ? PL.red
                              : PL.border,
                        ),
                        if (i < v.stages.length - 1)
                          Expanded(
                            child: Container(width: 2, color: PL.border),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.name,
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: s.state == 'now'
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                              color: s.state == 'later' ? PL.muted : PL.text,
                            ),
                          ),
                          if (s.note.isNotEmpty)
                            Text(
                              s.note,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: PL.muted,
                              ),
                            ),
                          if (s.state == 'now')
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Column(
                                children: [
                                  for (final w in now)
                                    Line(
                                      w.title,
                                      sub: [
                                        w.when,
                                        if (w.parts.isNotEmpty)
                                          'parts ${w.partsHave} of ${w.parts.length} in hand',
                                      ].where((x) => x.isNotEmpty).join(' · '),
                                      lead: w.parts.isEmpty
                                          ? const Icon(
                                              Icons.priority_high,
                                              size: 16,
                                              color: PL.red,
                                            )
                                          : Pips(w.partsHave, w.parts.length),
                                      onTap: w.subject.isEmpty
                                          ? null
                                          : () => Navigator.of(context)
                                                .pushNamed(
                                                  '/subject/${w.subject}',
                                                ),
                                    ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// The other sections. Each is a plain, readable list; most reuse the
// existing screens (see the reuse assessment).

Widget _page(List<Widget> children) => Align(
  alignment: Alignment.topLeft,
  child: ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 820),
    child: ListView(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 24),
      children: children,
    ),
  ),
);

class WorkSection extends StatelessWidget {
  final DVehicle v;
  const WorkSection(this.v, {super.key});
  @override
  Widget build(BuildContext context) => _page([
    const Padding(
      padding: EdgeInsets.only(top: 8),
      child: Text(
        'Only "Must do" is an obligation. Everything else may wait, be postponed or be rejected; '
        'a question never becomes work by itself.',
        style: TextStyle(fontSize: 12.5, color: PL.muted),
      ),
    ),
    for (final n in [Need.must, Need.better, Need.wish]) ...[
      GroupTitle(n.label, hint: n.hint, color: needColor(n)),
      if (v.work.where((w) => w.need == n).isEmpty)
        const Line(
          'Nothing here',
          lead: Icon(Icons.remove, size: 16, color: PL.muted),
        ),
      for (final w in v.work.where((w) => w.need == n))
        Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
            child: Line(
              w.title,
              sub: [
                w.system,
                w.when,
                w.note,
                if (w.parts.isNotEmpty)
                  'parts ${w.partsHave} of ${w.parts.length} in hand or ordered',
              ].where((x) => x.isNotEmpty).join(' · '),
              lead: w.parts.isEmpty ? null : Pips(w.partsHave, w.parts.length),
              trail: PopupMenuButton<String>(
                tooltip: 'Decide',
                icon: const Icon(Icons.more_vert, size: 18, color: PL.muted),
                itemBuilder: (_) => [
                  for (final o in [
                    'Do it',
                    'Postpone',
                    'Move to wishlist',
                    'Reject (kept in history)',
                  ])
                    PopupMenuItem(value: o, child: Text(o)),
                ],
                onSelected: (o) => demoSnack(
                  context,
                  'Demo: "$o" would be recorded with today\'s date.',
                ),
              ),
              onTap: w.subject.isEmpty
                  ? null
                  : () =>
                        Navigator.of(context)
                            .pushNamed('/subject/${w.subject}'),
            ),
          ),
        ),
    ],
    GroupTitle(Need.investigating.label, hint: Need.investigating.hint),
    if (v.investigations.isEmpty)
      const Line(
        'Nothing open',
        lead: Icon(Icons.remove, size: 16, color: PL.muted),
      ),
    for (final i in v.investigations)
      Line(
        i.title,
        sub: 'Since ${i.since} · ${i.latest}',
        lead: const Icon(Icons.help_outline, size: 18),
      ),
  ]);
}

class MaintSection extends StatelessWidget {
  final DVehicle v;
  const MaintSection(this.v, {super.key});
  @override
  Widget build(BuildContext context) => _page([
    if (v.carReportsService)
      const Panel(
        title: 'How this car is maintained',
        icon: Icons.info_outline,
        child: Text(
          'The car reports its own service. Record a service when it is done; nothing else is needed.',
          style: TextStyle(fontSize: 13.5),
        ),
      ),
    const GroupTitle('Plan'),
    for (final m in v.maint)
      Line(
        m.item,
        sub: [
          m.due,
          if (m.last.isNotEmpty) 'last: ${m.last}',
          if (m.basis.isNotEmpty) '${m.basis} interval',
        ].join(' · '),
        lead: Icon(
          Icons.circle,
          size: 10,
          color: m.state == DueState.ok
              ? PL.green
              : m.state == DueState.soon
              ? brass
              : PL.red,
        ),
        trail: TextButton(
          onPressed: () =>
              demoSnack(context, 'Demo: opens "Done" for this item.'),
          child: const Text('Done'),
        ),
      ),
    const GroupTitle('History'),
    for (final e in v.recent.where((e) => e.kind == 'work'))
      Line(
        e.text,
        sub: e.date,
        lead: const Icon(Icons.build_outlined, size: 18, color: PL.muted),
      ),
    const SizedBox(height: 8),
    const Text(
      'Existing maintenance plan, due logic and service history are reused as they are.',
      style: TextStyle(fontSize: 12, color: PL.muted),
    ),
  ]);
}

class InvestigationsSection extends StatelessWidget {
  final DVehicle v;
  const InvestigationsSection(this.v, {super.key});
  @override
  Widget build(BuildContext context) => _page([
    const GroupTitle(
      'Open',
      hint: 'Questions and faults. Investigating commits to no work.',
    ),
    if (v.investigations.isEmpty)
      const Line(
        'Nothing open. Use Add › Technical question when something comes up.',
        lead: Icon(Icons.check, size: 18, color: PL.green),
      ),
    for (final i in v.investigations)
      Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
          child: Line(
            i.title,
            sub: '${i.system} · since ${i.since}\nLatest: ${i.latest}',
            lead: const Icon(Icons.help_outline, size: 18, color: PL.metal),
            trail: const Icon(Icons.chevron_right, color: PL.muted),
            onTap: i.subject.isEmpty
                ? null
                : () =>
                      Navigator.of(context).pushNamed('/subject/${i.subject}'),
          ),
        ),
      ),
    const GroupTitle(
      'Settled',
      hint: 'Kept with their outcome: retain, repair, replace, postpone or reject.',
    ),
    const Line(
      'Earlier questions stay here with their answers.',
      lead: Icon(Icons.history, size: 18, color: PL.muted),
    ),
  ]);
}

class KnowledgeSection extends StatelessWidget {
  final DVehicle v;
  const KnowledgeSection(this.v, {super.key});
  @override
  Widget build(BuildContext context) => _page([
    const GroupTitle(
      'Subjects',
      hint: 'Everything known about one system or problem, in one place.',
    ),
    for (final id in v.subjects)
      if (subjectById(id) case final s?)
        Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
            child: Line(
              s.title,
              sub: '${s.path} · ${s.kind}',
              lead: const Icon(Icons.hub_outlined, size: 18, color: brass),
              trail: const Icon(Icons.chevron_right, color: PL.muted),
              onTap: () => Navigator.of(context).pushNamed('/subject/${s.id}'),
            ),
          ),
        ),
    if (v.subjects.isEmpty)
      const Line(
        'No subjects yet. Any system below opens as a subject when you need it.',
        lead: Icon(Icons.info_outline, size: 18, color: PL.muted),
      ),
    const GroupTitle('By system'),
    Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final s in systems)
          ActionChip(
            avatar: Icon(systemIcons[s], size: 16, color: brass),
            label: Text(s),
            onPressed: () =>
                demoSnack(context, 'Demo: opens $s as a subject view.'),
          ),
      ],
    ),
    const GroupTitle('Reference'),
    const Line(
      'Factory vs now',
      sub: 'Factory specification and what has changed',
      lead: Icon(Icons.compare_arrows, size: 18, color: PL.muted),
    ),
    const Line(
      'Build sheet',
      sub: 'Optional; fill in only what is useful',
      lead: Icon(Icons.fact_check_outlined, size: 18, color: PL.muted),
    ),
    const Line(
      'Timeline',
      sub: 'Everything dated, without costs',
      lead: Icon(Icons.timeline, size: 18, color: PL.muted),
    ),
    const Line(
      'Knowledge export',
      sub: 'Technical records only, never finances',
      lead: Icon(Icons.ios_share, size: 18, color: PL.muted),
    ),
  ]);
}

class PartsSection extends StatelessWidget {
  final DVehicle v;
  const PartsSection(this.v, {super.key});
  @override
  Widget build(BuildContext context) {
    final needs = [
      for (final w in v.work)
        for (final p in w.parts) (w, p),
    ];
    Widget group(String title, String hint, bool Function(DNeed) f) {
      final list = needs.where((e) => f(e.$2)).toList();
      if (list.isEmpty) return const SizedBox.shrink();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GroupTitle(title, hint: hint),
          for (final (w, p) in list)
            Line(
              p.name,
              sub: [
                'For: ${w.title}',
                if (p.quote.isNotEmpty) p.quote,
                if (p.note.isNotEmpty) p.note,
              ].join(' · '),
              trail: SourceTag(p.source),
            ),
        ],
      );
    }

    return _page([
      if (needs.isEmpty)
        const Padding(
          padding: EdgeInsets.only(top: 12),
          child: Line(
            'Nothing to obtain. Spares and parts on the car stay in the existing inventory.',
            lead: Icon(Icons.check, size: 18, color: PL.green),
          ),
        ),
      group(
        'Order from abroad',
        'Plan ahead: delivery takes weeks',
        (p) => p.source == Source.overseas,
      ),
      group(
        'Buy locally',
        'Can wait until shortly before the work',
        (p) => p.source == Source.local,
      ),
      group(
        'Workshop supplies at the visit',
        'Nothing to buy yourself',
        (p) => p.source == Source.atVisit,
      ),
      group(
        'In hand or ordered',
        'Ready for the work',
        (p) => p.have || p.source == Source.ordered,
      ),
      group(
        'Keep an eye out',
        'Opportunistic: buy if a good one turns up. Never overdue.',
        (p) => p.source == Source.opportunistic,
      ),
      const GroupTitle('Inventory'),
      const Line(
        'On the car, spares, removed parts: the existing inventory (one record per physical part).',
        lead: Icon(Icons.inventory_2_outlined, size: 18, color: PL.muted),
      ),
    ]);
  }
}

class PhotosSection extends StatelessWidget {
  final DVehicle v;
  const PhotosSection(this.v, {super.key});
  @override
  Widget build(BuildContext context) => _page([
    const SizedBox(height: 10),
    Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [for (final p in v.photos) PhotoStub(p, size: 150)],
    ),
    const SizedBox(height: 12),
    const Text(
      'Existing gallery, purposes, before/after showcase and presentation mode are reused.',
      style: TextStyle(fontSize: 12, color: PL.muted),
    ),
  ]);
}

class DocsSection extends StatelessWidget {
  final DVehicle v;
  const DocsSection(this.v, {super.key});
  @override
  Widget build(BuildContext context) => _page([
    const SizedBox(height: 6),
    for (final d in v.docs)
      Line(
        d.title,
        sub: [d.kind, d.due].where((x) => x.isNotEmpty).join(' · '),
        lead: Icon(
          Icons.description_outlined,
          size: 18,
          color: d.soon ? PL.red : PL.muted,
        ),
      ),
  ]);
}

class FinancesSection extends StatelessWidget {
  final DVehicle v;
  const FinancesSection(this.v, {super.key});
  @override
  Widget build(BuildContext context) => _page([
    const SizedBox(height: 10),
    const Panel(
      title: 'Private',
      icon: Icons.lock_outline,
      child: Text(
        'Costs, budget, agreed-price jobs and valuations are kept here only. '
        'They never appear on the dashboard, in subjects, in presentation mode '
        'or in the technical knowledge export, and they are not part of any AI context.',
        style: TextStyle(fontSize: 13.5, height: 1.35),
      ),
    ),
    FilledButton.tonalIcon(
      onPressed: () => demoSnack(
        context,
        'Demo: opens the existing Costs and Budget screens, unchanged.',
      ),
      icon: const Icon(Icons.lock_open),
      label: const Text('Show finances'),
    ),
    const GroupTitle('Unchanged from the current app'),
    for (final t in const [
      'Costs (Maintenance / Restoration & Upgrade / Purchase)',
      'Budget and projected total',
      'Agreed-price jobs and milestone payments',
      'TCMB rates, USD/EUR values, deposit interest',
      'Excel import and reconciliation',
    ])
      Line(t, lead: const Icon(Icons.check, size: 16, color: PL.green)),
  ]);
}
