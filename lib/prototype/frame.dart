// The one global navigation of the prototype: Garage · Search · Add ·
// Settings. A bottom bar on a phone, a rail on a desktop. It is the same on
// every page, inside a vehicle too, so there is never a second menu to learn.
import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'demo_data.dart';
import 'quick_add.dart';
import 'ui.dart';

enum GlobalTab { garage, search, settings }

class Frame extends StatelessWidget {
  final Widget body;
  final GlobalTab tab;

  /// The vehicle in view: Add then adds to it without asking.
  final DVehicle? vehicle;
  final String? subject;
  const Frame({
    super.key,
    required this.body,
    this.tab = GlobalTab.garage,
    this.vehicle,
    this.subject,
  });

  int get _slot => switch (tab) {
    GlobalTab.garage => 0,
    GlobalTab.search => 1,
    GlobalTab.settings => 3,
  };

  void _select(BuildContext context, int i) {
    switch (i) {
      case 0:
        Navigator.of(context).popUntil((r) => r.isFirst);
      case 1:
        Navigator.of(context).pushNamed('/search');
      case 2:
        showQuickAdd(context, vehicle, subject: subject);
      case 3:
        demoSnack(context, 'Settings: unchanged from the current app.');
    }
  }

  static const _items = [
    (Icons.garage_outlined, Icons.garage, 'Garage'),
    (Icons.search, Icons.search, 'Search'),
    (Icons.add_circle_outline, Icons.add_circle, 'Add'),
    (Icons.settings_outlined, Icons.settings, 'Settings'),
  ];

  @override
  Widget build(BuildContext context) {
    final page = Column(
      children: [
        const DemoBanner(),
        Expanded(child: body),
      ],
    );
    if (isWide(context)) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: _slot,
              onDestinationSelected: (i) => _select(context, i),
              labelType: NavigationRailLabelType.all,
              backgroundColor: const Color(0xFF121315),
              indicatorColor: Colors.transparent,
              destinations: [
                for (final (i, (a, b, l)) in _items.indexed)
                  NavigationRailDestination(
                    icon: Icon(
                      a,
                      color: i == 2 ? PL.red : null,
                      size: i == 2 ? 30 : 24,
                    ),
                    selectedIcon: Icon(b, color: PL.red),
                    label: Text(l),
                  ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: page),
          ],
        ),
      );
    }
    return Scaffold(
      body: SafeArea(bottom: false, child: page),
      bottomNavigationBar: NavigationBarTheme(
        data: NavigationBarThemeData(
          backgroundColor: const Color(0xFF121315),
          indicatorColor: Colors.transparent,
          height: 64,
          labelTextStyle: WidgetStateProperty.resolveWith(
            (s) => TextStyle(
              fontSize: 12,
              color: s.contains(WidgetState.selected) ? PL.red : PL.muted,
            ),
          ),
        ),
        child: NavigationBar(
          selectedIndex: _slot,
          onDestinationSelected: (i) => _select(context, i),
          destinations: [
            for (final (i, (a, b, l)) in _items.indexed)
              NavigationDestination(
                icon: Icon(
                  a,
                  color: i == 2 ? PL.red : PL.muted,
                  size: i == 2 ? 30 : 24,
                ),
                selectedIcon: Icon(b, color: PL.red),
                label: l,
              ),
          ],
        ),
      ),
    );
  }
}
