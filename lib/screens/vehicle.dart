// One vehicle page (redesign stage 1, board 2026-12-08). It replaces the
// two car menus (the dossier's tiles and the car page's tabs) with one set
// of nine sections, the same for every car and in the same order:
// Home · Work plan · Maintenance · Investigations · Knowledge · Parts ·
// Photos · Documents · Finances (private).
//
// Phone: one compact row (current section, Home) under the title; the
// 3 × 3 sheet of sections (owner's choice B) opens from "Sections" in the
// bottom bar or by sliding that bar up. Wide screen: the sections as a list
// beside the content. The global bar (Garage · Search · Add · Settings) is
// on this page too; Add preselects this car.
//
// Presentation only: every section shows an existing screen; no record,
// field, calculation or write path changes here.
import 'package:material_ui/material_ui.dart';

import '../logos.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'build_sheet.dart';
import 'car_editor.dart';
import 'car_page.dart' show CarMoney;
import 'dashboard_view.dart';
import 'docs.dart';
import 'dossier.dart' show TimelinePage;
import 'global_nav.dart';
import 'import_page.dart';
import 'inventory.dart' show CarPartsView, ItemPage;
import 'jobs.dart';
import 'knowledge_export.dart';
import 'maint.dart';
import 'notebook.dart';
import 'ask_ai.dart';
import 'photos_tab.dart';
import 'plan_page.dart';
import 'search.dart';
import 'showcase.dart';
import 'project_tree.dart' show WishViews;
import 'spec.dart';
import 'workshop.dart';

enum VSection {
  home('Home', Icons.dashboard_outlined),
  work('Work plan', Icons.assignment_outlined),
  wishlist('Wishlist', Icons.star_outline),
  done('Work done', Icons.handyman_outlined),
  maintenance('Maintenance', Icons.event_repeat_outlined),
  investigations('Investigations', Icons.manage_search),
  knowledge('Knowledge', Icons.menu_book_outlined),
  parts('Parts', Icons.inventory_2_outlined),
  photos('Photos', Icons.photo_library_outlined),
  documents('Documents', Icons.folder_outlined),
  finances('Finances', Icons.lock_outline);

  final String label;
  final IconData icon;
  const VSection(this.label, this.icon);

  /// The name shown: simple mode calls Finances "Costs & budget".
  String labelIn(bool all) => all
      ? label
      : switch (this) {
          VSection.finances => 'Costs & budget',
          VSection.parts => 'Parts & spares',
          _ => label,
        };
}

/// The sections offered. Simple (the agreed skeleton, owner 2026-12-08):
/// Wishlist and Work done get their own sections, the notebook is
/// Knowledge, and Investigations, Factory vs now and the build sheet
/// wait behind Settings > Show everything.
List<VSection> sectionsFor(bool all) => all
    ? const [
        VSection.home,
        VSection.work,
        VSection.maintenance,
        VSection.investigations,
        VSection.knowledge,
        VSection.parts,
        VSection.photos,
        VSection.documents,
        VSection.finances,
      ]
    : const [
        VSection.home,
        VSection.wishlist,
        VSection.done,
        VSection.maintenance,
        VSection.parts,
        VSection.photos,
        VSection.documents,
        VSection.knowledge,
        VSection.finances,
      ];

/// A section asked for (from a dashboard block, an old link) mapped to
/// the one shown in simple mode.
(VSection, int) shownSection(VSection s, int sub, bool all) => all
    ? (s, sub)
    : switch (s) {
        VSection.work => sub == 2 ? (VSection.done, 0) : (VSection.wishlist, 0),
        VSection.investigations => (VSection.knowledge, 0),
        _ => (s, sub),
      };

class VehiclePage extends StatefulWidget {
  final String carId;
  final VSection section;

  /// The sub-view of a section with chips (Work plan: To do, Wishlist,
  /// Work done; Parts: on the car, off the car; Finances: Report, Costs,
  /// Budget).
  final int sub;
  const VehiclePage({
    super.key,
    required this.carId,
    this.section = VSection.home,
    this.sub = 0,
  });
  @override
  State<VehiclePage> createState() => _VehiclePageState();
}

class _VehiclePageState extends State<VehiclePage> {
  late VSection section = widget.section;
  late int sub = widget.sub;

  /// The car shown: a swipe moves to the next or previous car in the
  /// garage and keeps the section (owner UAT V-27).
  late String carId = widget.carId;

  /// The search type that matches the section ('' = everything).
  String get searchKind => switch (section) {
    VSection.work => const ['', 'Wishlist', 'Work done'][sub.clamp(0, 2)],
    VSection.wishlist => 'Wishlist',
    VSection.done => 'Work done',
    VSection.maintenance => 'Maintenance',
    VSection.investigations => 'Notes',
    VSection.parts => 'Parts',
    VSection.photos => 'Photos',
    VSection.documents => 'Documents',
    VSection.finances => 'Costs',
    VSection.home || VSection.knowledge => '',
  };

  void _swipe(Store st, Car car, DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    if (v.abs() < 400) return;
    final sold = car.status == CarStatus.sold;
    final row = [
      for (final c in st.cars)
        if ((c.status == CarStatus.sold) == sold) c,
    ];
    final i = row.indexWhere((c) => c.id == car.id);
    if (row.length < 2 || i < 0) return;
    final next = row[(i + (v < 0 ? 1 : -1) + row.length) % row.length];
    setState(() => carId = next.id);
  }

  void open(VSection s, [int to = 0]) => setState(() {
    section = s;
    sub = to;
  });

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final car = st.car(carId);
    if (car == null) return const DeletedCarPage();
    final all = st.showAll;
    final (sec, sb) = shownSection(section, sub, all);
    if (sec != section || sb != sub) {
      section = sec;
      sub = sb;
    }
    final wide = MediaQuery.sizeOf(context).width >= wideNav;
    final content = GestureDetector(
      // Sideways swipe: next or previous car. Lists that scroll sideways
      // (chips, photo strips) keep their own swipes.
      onHorizontalDragEnd: (d) => _swipe(st, car, d),
      child: KeyedSubtree(
        key: ValueKey('$carId/${section.name}/$sub'),
        child: _body(context, st, car),
      ),
    );
    final brand = Logos.forCar(
      car.logo,
      car.make.isEmpty ? car.name : car.make,
    );
    // Back inside a section returns to the car's Home; Back on Home
    // leaves the car (owner UAT V-27).
    return PopScope(
      canPop: section == VSection.home,
      onPopInvokedWithResult: (did, _) {
        if (!did) open(VSection.home);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Row(
            children: [
              if (brand != null) ...[
                LogoBadge(brand, size: 28),
                const SizedBox(width: 10),
              ],
              Expanded(child: Text(car.title, overflow: TextOverflow.ellipsis)),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'Ask an AI',
              icon: const Icon(Icons.auto_awesome),
              onPressed: () => openPage(context, AskAiPage(car: car)),
            ),
            IconButton(
              tooltip: 'Search',
              icon: const Icon(Icons.search),
              onPressed: () =>
                  openPage(context, SearchPage(car: car.id, kind: searchKind)),
            ),
            PopupMenuButton<String>(
              tooltip: 'More',
              onSelected: (v) => switch (v) {
                'present' => startPresentation(context, st, car),
                'import' => openPage(context, ImportPage(carId: car.id)),
                'spec' => openPage(context, SpecEditor(car: car)),
                _ => openPage(context, CarEditor(car: car)),
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'present',
                  child: Text('Present (no costs, no notes)'),
                ),
                PopupMenuItem(
                  value: 'edit',
                  child: Text('Edit car (name, year, colour, plate)'),
                ),
                PopupMenuItem(
                  value: 'spec',
                  child: Text('Edit engine, gearbox, body, drive'),
                ),
                PopupMenuItem(
                  value: 'import',
                  child: Text('Import Excel into this car'),
                ),
              ],
            ),
          ],
          bottom: wide
              ? null
              : PreferredSize(
                  preferredSize: const Size.fromHeight(48),
                  child: SectionPicker(
                    current: section,
                    onPick: open,
                    all: all,
                  ),
                ),
        ),
        floatingActionButton: _fab(context, car),
        bottomNavigationBar: wide
            ? null
            : GlobalBar(
                car: car,
                searchKind: searchKind,
                onSections: () => showSections(
                  context,
                  current: section,
                  onPick: open,
                  all: all,
                ),
              ),
        body: wide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GlobalRail(car: car, searchKind: searchKind),
                  const VerticalDivider(width: 1),
                  SectionList(current: section, onPick: open, all: all),
                  const VerticalDivider(width: 1),
                  Expanded(child: content),
                ],
              )
            : content,
      ),
    );
  }

  Widget _body(BuildContext context, Store st, Car car) => switch (section) {
    VSection.home => DashboardView(car: car, onOpen: open),
    VSection.work => _Chips(
      labels: [
        'To do',
        'Wishlist (${st.wishOf(car.id).where((w) => w.active).length})',
        'Work done (${st.jobsOf(car.id).length})',
      ],
      selected: sub,
      onSelect: (i) => setState(() => sub = i),
      child: switch (sub) {
        1 => WishViews(car: car),
        2 => JobsTab(car: car),
        _ => PlanTab(car: car),
      },
    ),
    VSection.wishlist => WishViews(car: car),
    VSection.done => JobsTab(car: car),
    VSection.maintenance => MaintTab(car: car),
    VSection.investigations => NotebookTab(car: car, initialView: 'inv'),
    VSection.knowledge =>
      st.showAll
          ? KnowledgeView(car: car)
          : NotebookTab(car: car, initialView: ''),
    VSection.parts when !st.showAll => CarPartsView(car: car),
    VSection.parts => _Chips(
      labels: const ['Build sheet', 'Off the car & spare'],
      selected: sub,
      onSelect: (i) => setState(() => sub = i),
      trailing: IconButton(
        tooltip: 'Workshop parts shelf',
        icon: const Icon(Icons.warehouse_outlined),
        onPressed: () => openPage(context, const WorkshopPage(initialTab: 1)),
      ),
      child: BuildTab(car: car, offOnly: sub == 1),
    ),
    VSection.photos => PhotosTab(car: car),
    VSection.documents => DocsPage(carId: car.id, embedded: true),
    VSection.finances => CarMoney(car: car, initial: sub),
  };

  /// The add button of the section (Documents and Finances have their own).
  Widget? _fab(BuildContext context, Car car) {
    final (String, IconData, VoidCallback)? f = switch (section) {
      // Home has Photo among its quick actions: no second photo button
      // over the blocks (board, stage 1).
      VSection.photos => (
        'Take photo',
        Icons.photo_camera,
        () => quickPhoto(context, car),
      ),
      VSection.work =>
        sub == 2
            ? (
                'Add work done',
                Icons.add,
                () => openPage(context, JobEditor(car: car)),
              )
            : (
                'Add wish',
                Icons.add,
                () => openPage(context, WishEditor(car: car)),
              ),
      VSection.wishlist => (
        'Add wish',
        Icons.add,
        () => openPage(context, WishEditor(car: car)),
      ),
      VSection.done => (
        'Add work done',
        Icons.add,
        () => openPage(context, JobEditor(car: car)),
      ),
      VSection.knowledge when !StoreScope.of(context).showAll => (
        'Add note',
        Icons.add,
        () => openPage(context, NoteEditor(car: car)),
      ),
      VSection.parts when !StoreScope.of(context).showAll => (
        'Add part or spare',
        Icons.add,
        () => openPage(context, ItemPage(carId: car.id)),
      ),
      VSection.maintenance => (
        'Add maintenance item',
        Icons.add,
        () => openPage(context, MaintEditor(car: car)),
      ),
      VSection.investigations => (
        'Add question',
        Icons.add,
        () => openPage(context, NoteEditor(car: car, kind: 'Question')),
      ),
      VSection.parts => (
        'Add part',
        Icons.add,
        () => openPage(context, BuildItemPage(car: car)),
      ),
      VSection.home ||
      VSection.knowledge ||
      VSection.documents ||
      VSection.finances => null,
    };
    if (f == null) return null;
    final (label, icon, go) = f;
    return FloatingActionButton.extended(
      heroTag: 'vehicle-fab',
      icon: Icon(icon),
      label: Text(label),
      onPressed: go,
    );
  }
}

/// Phone: the 3 × 3 sheet of all sections. It opens from "Sections" in
/// the bottom bar, or by sliding the bottom bar up (owner 2026-12-17: the
/// button was out of thumb reach at the top left).
Future<void> showSections(
  BuildContext context, {
  required VSection current,
  required void Function(VSection, [int]) onPick,
  bool all = true,
}) async {
  final s = await showModalBottomSheet<VSection>(
    context: context,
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
            for (final x in sectionsFor(all))
              InkWell(
                key: ValueKey('section-${x.name}'),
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
                        x.labelIn(all),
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
  if (s != null) onPick(s);
}

/// Phone: where you are (the current section, a label) and a Home
/// shortcut. All sections lives in the bottom bar.
class SectionPicker extends StatelessWidget {
  final VSection current;
  final void Function(VSection, [int]) onPick;
  final bool all;
  const SectionPicker({
    super.key,
    required this.current,
    required this.onPick,
    this.all = true,
  });

  @override
  Widget build(BuildContext context) => Container(
    height: 48,
    padding: const EdgeInsets.symmetric(horizontal: 8),
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: PL.border)),
    ),
    child: Row(
      children: [
        Expanded(
          child: Row(
            children: [
              Icon(current.icon, size: 20, color: PL.text),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  current.labelIn(all),
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (current != VSection.home)
          TextButton.icon(
            onPressed: () => onPick(VSection.home),
            icon: const Icon(Icons.dashboard_outlined, size: 18),
            label: const Text('Home'),
          ),
      ],
    ),
  );
}

/// Wide screen: the sections as a list beside the content.
class SectionList extends StatelessWidget {
  final VSection current;
  final void Function(VSection, [int]) onPick;
  final bool all;
  const SectionList({
    super.key,
    required this.current,
    required this.onPick,
    this.all = true,
  });

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 210,
    child: ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        for (final s in sectionsFor(all))
          ListTile(
            dense: true,
            selected: s == current,
            selectedColor: PL.text,
            selectedTileColor: PL.surface,
            leading: Icon(
              s.icon,
              size: 20,
              color: s == current ? PL.red : PL.muted,
            ),
            title: Text(s.labelIn(all)),
            onTap: () => onPick(s),
          ),
      ],
    ),
  );
}

/// A row of choice chips over one of several views.
class _Chips extends StatelessWidget {
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelect;
  final Widget child;
  final Widget? trailing;
  const _Chips({
    required this.labels,
    required this.selected,
    required this.onSelect,
    required this.child,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 2),
              child: Row(
                children: [
                  for (var i = 0; i < labels.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(labels[i]),
                        selected: selected == i,
                        onSelected: (_) => onSelect(i),
                      ),
                    ),
                ],
              ),
            ),
          ),
          ?trailing,
        ],
      ),
      Expanded(child: child),
    ],
  );
}

/// Knowledge: what is known about the car, as links to the existing pages,
/// with the Factory vs now card.
class KnowledgeView extends StatelessWidget {
  final Car car;
  const KnowledgeView({super.key, required this.car});

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final notes = st.notesOf(car.id);
    final changed = car.spec
        .where((l) => l.changed && l.factory.isNotEmpty)
        .length;
    Widget tile(IconData i, String t, String s, Widget Function() page) => Card(
      child: ListTile(
        leading: Icon(i),
        title: Text(t),
        subtitle: s.isEmpty ? null : Text(s),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => openPage(context, page()),
      ),
    );
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 96),
      children: [
        tile(
          Icons.alt_route,
          'Factory vs now',
          changed == 0 ? 'No changes recorded' : '$changed modified',
          () => FactoryVsNowPage(carId: car.id),
        ),
        tile(
          Icons.edit_note,
          'Notebook',
          '${notes.where((n) => n.kind == 'Decision' && !n.rejected).length} decisions · '
              '${notes.length} entries',
          () => _NotebookPage(carId: car.id),
        ),
        tile(
          Icons.history,
          'Timeline',
          'Everything dated on this car',
          () => TimelinePage(carId: car.id),
        ),
        tile(
          Icons.compare,
          'Before & after',
          'Pairs of photos of the same part',
          () => ShowcasePage(carId: car.id),
        ),
        tile(
          Icons.ios_share,
          'Knowledge export (read-only)',
          'All cars, for a review outside the app',
          () => const KnowledgeExportPage(),
        ),
        SpecCard(car: car),
      ],
    );
  }
}

/// The whole notebook of a car, all kinds.
class _NotebookPage extends StatelessWidget {
  final String carId;
  const _NotebookPage({required this.carId});

  @override
  Widget build(BuildContext context) {
    final car = StoreScope.of(context).car(carId);
    if (car == null) return const DeletedCarPage();
    return Scaffold(
      appBar: AppBar(title: Text('Notebook · ${car.title}')),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: const Text('Add note'),
        onPressed: () => openPage(context, NoteEditor(car: car)),
      ),
      body: NotebookTab(car: car, initialView: ''),
    );
  }
}
