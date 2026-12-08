// Picks a part's location from the fixed list (lib/location.dart): system,
// then subcomponent, then side, all optional taps. Nothing is typed.
import 'package:material_ui/material_ui.dart';

import '../location.dart';
import '../systems.dart';

/// The chosen location, `{}` for "no location", or null when cancelled.
/// Starts from [initial], else from a guess on [name].
Future<Map<String, String>?> pickLocation(
  BuildContext context, {
  Map<String, String> initial = const {},
  String name = '',
}) {
  var l = Map<String, String>.of(initial.isEmpty ? guessLoc(name) : initial);
  return showModalBottomSheet<Map<String, String>>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (s) => StatefulBuilder(
      builder: (s, set) {
        Widget chips(List<String> all, String? on, void Function(String?) f) =>
            Wrap(
              spacing: 6,
              runSpacing: 0,
              children: [
                for (final x in all)
                  ChoiceChip(
                    label: Text(x),
                    // Compact: the whole sheet fits a phone screen.
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    showCheckmark: false,
                    selected: on == x,
                    onSelected: (v) => set(() => f(v ? x : null)),
                  ),
              ],
            );
        final sys = l['sys'];
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  name.isEmpty ? 'Where on the car?' : 'Where is $name?',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const Text(
                  'Optional. Helps you find it later.',
                  style: TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 6),
                chips(
                  [
                    for (final x in systems)
                      if (x != 'General') x,
                  ],
                  sys,
                  (v) => l = {'sys': ?v},
                ),
                if (sys != null) ...[
                  const SizedBox(height: 6),
                  chips(
                    subcomponents[sys] ?? const [],
                    l['sub'],
                    (v) => v == null ? l.remove('sub') : l['sub'] = v,
                  ),
                  const SizedBox(height: 6),
                  chips(
                    sides,
                    l['side'],
                    (v) => v == null ? l.remove('side') : l['side'] = v,
                  ),
                ],
                const SizedBox(height: 12),
                Text(
                  l.isEmpty ? 'No location chosen' : locText(l),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(s, <String, String>{}),
                      child: const Text('No location'),
                    ),
                    const Spacer(),
                    FilledButton(
                      onPressed: () => Navigator.pop(s, l),
                      child: Text(l.isEmpty ? 'Skip' : 'Use this'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
