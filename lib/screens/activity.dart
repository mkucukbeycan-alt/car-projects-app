// Activity: everything that happened in the garage, newest first. The
// notebooks of all cars together: changes logged by the app, decisions,
// diagnostics, questions and notes.
import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'notebook.dart' show NoteEditor;

const activityFilters = ['All', 'Changes', 'Decisions & notes', 'Open'];

/// The garage's notebook entries for a filter, newest first.
List<(Car, NoteEntry)> activityOf(Store st, String filter) {
  final out = <(Car, NoteEntry)>[
    for (final c in st.cars)
      for (final n in st.notesOf(c.id))
        if (switch (filter) {
          'Changes' => n.kind == 'Change',
          'Decisions & notes' => n.kind != 'Change',
          'Open' => n.open && n.kind != 'Change',
          _ => true,
        })
          (c, n),
  ];
  out.sort((a, b) => b.$2.tarih.compareTo(a.$2.tarih));
  return out;
}

IconData _icon(String kind) => switch (kind) {
  'Change' => Icons.history,
  'Decision' => Icons.gavel_outlined,
  'Diagnostic' => Icons.troubleshoot,
  'Question' => Icons.help_outline,
  _ => Icons.sticky_note_2_outlined,
};

class ActivityPage extends StatefulWidget {
  const ActivityPage({super.key});
  @override
  State<ActivityPage> createState() => _ActivityPageState();
}

class _ActivityPageState extends State<ActivityPage> {
  String filter = 'All';

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final items = activityOf(st, filter);
    return Scaffold(
      appBar: AppBar(title: Text('ACTIVITY', style: PL.display(26))),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                for (final f in activityFilters)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(f),
                      selected: filter == f,
                      onSelected: (_) => setState(() => filter = f),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: items.isEmpty
                ? const Center(
                    child: Text(
                      'Nothing here yet.',
                      style: TextStyle(color: PL.muted),
                    ),
                  )
                : ListView.builder(
                    itemCount: items.length,
                    itemBuilder: (context, i) {
                      final (c, n) = items[i];
                      final more = n.outcome.isNotEmpty ? n.outcome : n.why;
                      return ListTile(
                        leading: Icon(
                          _icon(n.kind),
                          color: n.open && n.kind != 'Change'
                              ? PL.yellow
                              : PL.muted,
                        ),
                        title: Text(
                          n.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          [
                            c.title,
                            n.kind,
                            if (n.tarih.isNotEmpty) fmtD(n.tarih),
                            if (more.isNotEmpty) more,
                          ].join(' · '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onTap: () =>
                            openPage(context, NoteEditor(car: c, note: n)),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
