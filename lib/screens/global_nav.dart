// The global navigation (redesign stage 1, board 2026-12-08): one bar on
// every page, Garage · Search · Add · Settings. A bottom bar on a phone, a
// rail on a wide screen. Add opens the quick-add sheet; inside a car that
// car is preselected. Only garage-wide things are destinations; a car's
// own sections live in its vehicle page.
import 'package:garage_money/garage_money.dart' show todayStr;
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../plan.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'build_sheet.dart';
import 'car_editor.dart';
import 'cost_editor.dart';
import 'inventory.dart' show ItemPage;
import 'jobs.dart';
import 'maint.dart';
import 'notebook.dart' show NoteEditor, WishEditor;
import 'photos_tab.dart';
import 'search.dart';
import 'workshop.dart';

/// The home destination shown under the bar: 0 Garage, 1 Search,
/// 2 Settings. Pages above the home set it and return to the home.
final homeTab = ValueNotifier<int>(0);

/// Width from which the rail replaces the bottom bar.
const wideNav = 800.0;

const _items = [
  (Icons.garage_outlined, Icons.garage, 'Garage'),
  (Icons.search, Icons.search, 'Search'),
  (Icons.add_circle_outline, Icons.add_circle, 'Add'),
  (Icons.settings_outlined, Icons.settings, 'Settings'),
];

/// Bar slot of a home destination (Add sits between Search and Settings).
int slotOf(int tab) => tab == 2 ? 3 : tab;

/// What a tap on bar [slot] does. On the home ([onHome]) it switches the
/// destination; on a page above the home, Garage and Settings go back to
/// the home and Search opens on top, so Back returns to the car.
void onNavSlot(
  BuildContext context,
  int slot, {
  Car? car,
  bool onHome = false,
  String searchKind = '',
}) {
  switch (slot) {
    case 2:
      quickAdd(context, car: car);
    case 1 when !onHome:
      // From inside a car, search starts on that car (and on the type of
      // the section, when it has one); the chips widen it (UAT V-27).
      openPage(context, SearchPage(car: car?.id ?? '', kind: searchKind));
    default:
      homeTab.value = slot == 3 ? 2 : slot;
      if (!onHome) Navigator.of(context).popUntil((r) => r.isFirst);
  }
}

/// The bottom bar (phone). [selected] = -1 when no destination is current.
class GlobalBar extends StatelessWidget {
  final int selected;
  final Car? car;
  final bool onHome;
  final String searchKind;

  /// Inside a car: opens the car's sections. Adds "Sections" to the bar
  /// next to Garage, and sliding the bar up opens them too.
  final VoidCallback? onSections;
  const GlobalBar({
    super.key,
    this.selected = -1,
    this.car,
    this.onHome = false,
    this.searchKind = '',
    this.onSections,
  });

  @override
  Widget build(BuildContext context) {
    final sections = onSections;
    final bar = _bar(context, sections);
    if (sections == null) return bar;
    return GestureDetector(
      key: const ValueKey('global-bar-slide'),
      behavior: HitTestBehavior.translucent,
      onVerticalDragEnd: (d) {
        if ((d.primaryVelocity ?? 0) < -200) sections();
      },
      child: bar,
    );
  }

  Widget _bar(BuildContext context, VoidCallback? sections) =>
      NavigationBarTheme(
        data: NavigationBarThemeData(
          backgroundColor: const Color(0xFF121315),
          indicatorColor: Colors.transparent,
          labelTextStyle: WidgetStateProperty.resolveWith(
            (s) => TextStyle(
              fontSize: 12,
              color: s.contains(WidgetState.selected) && selected >= 0
                  ? PL.red
                  : PL.muted,
              fontWeight: s.contains(WidgetState.selected) && selected >= 0
                  ? FontWeight.w600
                  : FontWeight.w400,
            ),
          ),
        ),
        child: NavigationBar(
          // A page above the home has no current destination: nothing is red.
          selectedIndex: selected < 0 ? 0 : selected,
          onDestinationSelected: (i) {
            if (sections != null && i == 1) return sections();
            onNavSlot(
              context,
              sections != null && i > 1 ? i - 1 : i,
              car: car,
              onHome: onHome,
              searchKind: searchKind,
            );
          },
          destinations: [
            for (final (i, (a, b, l)) in _items.indexed) ...[
              NavigationDestination(
                icon: Icon(a, color: PL.muted),
                selectedIcon: Icon(
                  selected < 0 && i == 0 ? a : b,
                  color: selected < 0 ? PL.muted : PL.red,
                ),
                label: l,
              ),
              if (i == 0 && sections != null)
                const NavigationDestination(
                  key: ValueKey('nav-sections'),
                  icon: Icon(Icons.apps, color: PL.text),
                  label: 'Sections',
                ),
            ],
          ],
        ),
      );
}

/// The rail (wide screens).
class GlobalRail extends StatelessWidget {
  final int selected;
  final Car? car;
  final bool onHome;
  final String searchKind;
  const GlobalRail({
    super.key,
    this.selected = -1,
    this.car,
    this.onHome = false,
    this.searchKind = '',
  });

  @override
  Widget build(BuildContext context) => NavigationRail(
    selectedIndex: selected < 0 ? null : selected,
    onDestinationSelected: (i) =>
        onNavSlot(context, i, car: car, onHome: onHome, searchKind: searchKind),
    labelType: NavigationRailLabelType.all,
    backgroundColor: const Color(0xFF121315),
    indicatorColor: Colors.transparent,
    destinations: [
      for (final (a, b, l) in _items)
        NavigationRailDestination(
          icon: Icon(a),
          selectedIcon: Icon(b, color: PL.red),
          label: Text(l),
        ),
    ],
  );
}

/// The Add menu: the things logged most often, from anywhere. Inside a
/// car, [car] is preselected and car entries need no extra tap.
Future<void> quickAdd(BuildContext context, {Car? car}) async {
  final st = StoreScope.of(context);
  final here = car;
  final pick = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (s) => SafeArea(
      // Scrolls on a short phone instead of overflowing.
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (here != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                child: Text(
                  'Adding to ${here.title}',
                  style: const TextStyle(color: PL.muted, fontSize: 13),
                ),
              ),
            for (final (k, icon, label)
                in st.showAll
                    ? const [
                        ('cost', Icons.receipt_long, 'Cost or purchase'),
                        ('photo', Icons.add_a_photo_outlined, 'Photos'),
                        ('build', Icons.fact_check_outlined, 'Part on a car'),
                        ('note', Icons.edit_note, 'Note, decision or question'),
                        ('job', Icons.handyman_outlined, 'Work done'),
                        (
                          'maint',
                          Icons.check_circle_outline,
                          'Maintenance done',
                        ),
                        ('wish', Icons.star_outline, 'Wishlist item'),
                        ('budget', Icons.savings_outlined, 'Budget line'),
                        (
                          'shelf',
                          Icons.inventory_2_outlined,
                          'Item on the shelf',
                        ),
                        ('part', Icons.settings_outlined, 'Part or spare'),
                        ('car', Icons.directions_car_outlined, 'Car'),
                      ]
                    // The agreed skeleton (owner 2026-12-08).
                    : const [
                        ('cost', Icons.receipt_long, 'Cost or purchase'),
                        ('photo', Icons.add_a_photo_outlined, 'Photos'),
                        ('part', Icons.settings_outlined, 'Part or spare'),
                        (
                          'shelf',
                          Icons.inventory_2_outlined,
                          'Shelf item (wax, paint, fluid, tool…)',
                        ),
                        ('job', Icons.handyman_outlined, 'Work done'),
                        ('wish', Icons.star_outline, 'Wishlist item'),
                        ('budget', Icons.savings_outlined, 'Budget line'),
                        ('note', Icons.edit_note, 'Note or conclusion'),
                        ('car', Icons.directions_car_outlined, 'Car'),
                      ])
              ListTile(
                leading: Icon(icon),
                title: Text(label),
                onTap: () => Navigator.pop(s, k),
              ),
          ],
        ),
      ),
    ),
  );
  if (pick == null || !context.mounted) return;
  switch (pick) {
    case 'cost':
      // One entry for every cost (owner 2026-12-08): where it belongs is
      // asked next, a car or the garage.
      final to = await _costWhere(context, st, here);
      if (to == null || !context.mounted) return;
      openPage(
        context,
        to.isEmpty ? const GarageCostEditor() : CostEditor(car: st.car(to)!),
      );
    case 'shelf':
      openPage(context, const ShelfEditor());
    case 'part':
      openPage(context, ItemPage(carId: here?.id ?? ''));
    case 'car':
      openPage(context, const CarEditor());
    default:
      final car = here ?? await pickCar(context, st);
      if (car == null || !context.mounted) {
        if (context.mounted && car == null && st.cars.isEmpty) {
          snack(context, 'Add a car first.');
        }
        return;
      }
      switch (pick) {
        case 'job':
          openPage(context, JobEditor(car: car));
        case 'photo':
          await quickPhoto(context, car);
        case 'note':
          openPage(context, NoteEditor(car: car));
        case 'wish':
          openPage(context, WishEditor(car: car));
        case 'budget':
          openPage(context, BudgetEditor(car: car));
        case 'build':
          openPage(context, BuildItemPage(car: car));
        case 'maint':
          await _pickMaint(context, st, car);
      }
  }
}

/// Where a new cost belongs: a car id, '' for the garage (no car), or
/// null when cancelled. Inside a car, that car comes first.
Future<String?> _costWhere(BuildContext context, Store st, Car? here) =>
    showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (s) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, 6),
                child: Text(
                  'Where does it belong?',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              for (final c in [
                ?here,
                for (final c in st.cars)
                  if (c.id != here?.id) c,
              ])
                ListTile(
                  leading: const Icon(Icons.directions_car_outlined),
                  title: Text(c.title),
                  subtitle: const Text('Bought for this car'),
                  onTap: () => Navigator.pop(s, c.id),
                ),
              ListTile(
                leading: const Icon(Icons.warehouse_outlined),
                title: const Text('The garage (no car)'),
                subtitle: const Text(
                  'Parts for any car, shelf items, tools, rent…',
                ),
                onTap: () => Navigator.pop(s, ''),
              ),
            ],
          ),
        ),
      ),
    );

/// Which maintenance item was done: the most urgent first.
Future<void> _pickMaint(BuildContext context, Store st, Car car) async {
  final today = todayStr();
  final dues = [
    for (final m in st.maintOf(car.id))
      dueOf(m, today, carKm: car.km, jobs: st.jobsOf(car.id)),
  ]..sort((a, b) => a.state.index.compareTo(b.state.index));
  if (dues.isEmpty) {
    openPage(context, MaintEditor(car: car));
    return;
  }
  final m = await showModalBottomSheet<Object>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (s) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      builder: (s, ctl) => ListView(
        controller: ctl,
        children: [
          ListTile(
            leading: const Icon(Icons.add),
            title: const Text('Something not on the plan'),
            onTap: () => Navigator.pop(s, 'new'),
          ),
          for (final d in dues)
            ListTile(
              leading: Container(
                width: 4,
                height: 32,
                color: dueColor(d.state),
              ),
              minLeadingWidth: 4,
              title: Text(d.item.item),
              subtitle: Text(dueText(d), style: const TextStyle(fontSize: 12)),
              onTap: () => Navigator.pop(s, d.item),
            ),
        ],
      ),
    ),
  );
  if (!context.mounted) return;
  if (m == 'new') {
    openPage(context, MaintEditor(car: car));
  } else if (m is MaintItem) {
    await logDone(context, st, car, m);
  }
}
