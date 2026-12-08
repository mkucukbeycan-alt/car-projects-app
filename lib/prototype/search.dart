// Garage-level search: one field over every kind of record, results grouped
// by car with their kind shown. Costs only appear with the private switch on.
import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'frame.dart';
import 'ui.dart';

class SearchPage extends StatelessWidget {
  const SearchPage({super.key});

  @override
  Widget build(BuildContext context) => Frame(
    tab: GlobalTab.search,
    body: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            TextFormField(
              initialValue: 'coolant',
              autofocus: false,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search parts, notes, photos, documents…',
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                FilterChip(
                  label: const Text('All cars'),
                  selected: true,
                  onSelected: (_) {},
                ),
                FilterChip(
                  label: const Text('Include private costs'),
                  avatar: const Icon(Icons.lock_outline, size: 15),
                  selected: false,
                  onSelected: (_) {},
                ),
              ],
            ),
            const GroupTitle('Porsche 997'),
            Line(
              'Cooling system renewal',
              sub: 'Subject · Engine › Cooling',
              lead: const Icon(Icons.hub_outlined, size: 18, color: brass),
              onTap: () =>
                  Navigator.of(context).pushNamed('/subject/porsche-cooling'),
            ),
            const Line(
              'Coolant tank seam stained',
              sub: 'Investigation · Jul 2026',
              lead: Icon(Icons.help_outline, size: 18),
            ),
            const Line(
              'Coolant expansion tank (new)',
              sub: 'Part on the shelf',
              lead: Icon(Icons.inventory_2_outlined, size: 18),
            ),
            const Line(
              'Coolant tank seam, front left',
              sub: 'Photo · Condition · 18 Nov 2026',
              lead: Icon(Icons.photo_outlined, size: 18),
            ),
            const Line(
              'Coolant',
              sub: 'Maintenance plan · with the cooling renewal',
              lead: Icon(Icons.event_repeat_outlined, size: 18),
            ),
            const GroupTitle('Mustang II Ghia'),
            const Line(
              'Cooling: radiator recore?',
              sub: 'Wishlist · Engine › Cooling',
              lead: Icon(Icons.star_border, size: 18),
            ),
            const SizedBox(height: 12),
            const Text(
              'Search covers parts, notes, work, maintenance, photos, documents and the library. '
              'Costs are searched only with the private switch on.',
              style: TextStyle(fontSize: 12, color: PL.muted),
            ),
          ],
        ),
      ),
    ),
  );
}
