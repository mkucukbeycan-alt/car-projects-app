// The navigation architecture as a page, so reviewers can see it and tap
// through to each place.
import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'frame.dart';
import 'ui.dart';

class NavMapPage extends StatelessWidget {
  const NavMapPage({super.key});

  @override
  Widget build(BuildContext context) {
    Widget node(
      String title,
      String sub, {
      String? path,
      int depth = 0,
      IconData icon = Icons.circle_outlined,
    }) => Padding(
      padding: EdgeInsets.only(left: 22.0 * depth),
      child: Line(
        title,
        sub: sub,
        lead: Icon(
          icon,
          size: 18,
          color: depth == 0
              ? PL.red
              : depth == 1
              ? brass
              : PL.muted,
        ),
        trail: path == null
            ? null
            : const Icon(Icons.chevron_right, size: 18, color: PL.muted),
        onTap: path == null
            ? null
            : () => Navigator.of(context).pushNamed(path),
      ),
    );
    return Frame(
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text('Navigation', style: PL.heading(26)),
              const Text(
                'One global bar. One section bar per vehicle. Add from anywhere.',
                style: TextStyle(color: PL.muted),
              ),
              const GroupTitle('Global bar (every page)'),
              node(
                'Garage',
                'Workshop entrance: cars in their bays, search, Add, shelf, tools, library',
                path: '/',
                icon: Icons.garage,
              ),
              node(
                'Vehicle',
                'Tap a bay',
                depth: 1,
                icon: Icons.directions_car_outlined,
              ),
              for (final (t, s, p) in const [
                ('Home', 'Adaptive dashboard', 'home'),
                (
                  'Work plan',
                  'Must do · Better to do · Wishlist · Under investigation',
                  'work',
                ),
                ('Maintenance', 'Plan, due, history', 'maintenance'),
                (
                  'Investigations',
                  'Open questions and faults, settled answers',
                  'investigations',
                ),
                (
                  'Knowledge',
                  'Subjects, systems, factory vs now, build sheet, timeline',
                  'knowledge',
                ),
                ('Parts', 'To obtain, keep an eye out, inventory', 'parts'),
                ('Photos', 'Gallery, before & after, presentation', 'photos'),
                ('Documents', 'Papers, invoices, manuals', 'documents'),
                (
                  'Finances (private)',
                  'Costs, budget, deals, rates',
                  'finances',
                ),
              ])
                node(
                  t,
                  s,
                  depth: 2,
                  path: '/car/porsche/$p',
                  icon: Icons.subdirectory_arrow_right,
                ),
              node(
                'Subject',
                'Opened from a dashboard, work item, investigation or search',
                depth: 2,
                path: '/subject/porsche-cooling',
                icon: Icons.hub_outlined,
              ),
              node(
                'Search',
                'Everything, every car; private costs only on request',
                path: '/search',
                icon: Icons.search,
              ),
              node(
                'Add',
                'Eight quick entries; the car in view is preselected',
                path: '/add/porsche',
                icon: Icons.add_circle,
              ),
              node(
                'Settings',
                'Data checks, imports, exports, rates: unchanged',
                icon: Icons.settings,
              ),
              const GroupTitle('Dashboards'),
              node(
                'Porsche 997',
                'Enthusiast car',
                path: '/car/porsche',
                icon: Icons.dashboard_outlined,
              ),
              node(
                'Mustang II',
                'Restoration project',
                path: '/car/mustang',
                icon: Icons.dashboard_outlined,
              ),
              node(
                'Mercedes E 200 d',
                'Daily driver',
                path: '/car/mercedes',
                icon: Icons.dashboard_outlined,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
