// Settings › Data checks › Knowledge export: read-only. Reads every record
// of every car from the server and saves one zip (a JSON and a Markdown
// file per car). It never writes to the database.
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../knowledge_export.dart';
import '../store.dart';
import '../theme.dart';
import '../updater.dart' show appVersionText;
import '../widgets.dart';

class KnowledgeExportPage extends StatefulWidget {
  const KnowledgeExportPage({super.key});
  @override
  State<KnowledgeExportPage> createState() => _KnowledgeExportPageState();
}

class _KnowledgeExportPageState extends State<KnowledgeExportPage> {
  bool busy = false;

  /// Private finances in the export: off by default (board, 2026-12-08).
  bool finances = false;
  String step = '';
  List<String> done = const [];

  Future<void> _run(Store st) async {
    setState(() {
      busy = true;
      done = const [];
    });
    try {
      final at = DateTime.now().toUtc().toIso8601String();
      final version = await appVersionText().catchError((_) => '');
      final ids = [for (final c in st.cars) c.id];
      final cars = <(String, Map<String, Object?>)>[];
      for (final c in st.cars) {
        setState(() => step = 'Reading ${c.title}…');
        final recs = exportable(
          await st.readCarKnowledge(c.id),
          finances: finances,
        );
        cars.add((
          c.title,
          carExport(
            carId: c.id,
            records: recs,
            carIds: ids,
            exportedAt: at,
            appVersion: version,
          ),
        ));
      }
      setState(() => step = 'Saving the file…');
      final bytes = exportZip(
        cars,
        exportedAt: at,
        appVersion: version,
        finances: finances,
      );
      final name = 'mks-garage-knowledge-export-${at.substring(0, 10)}.zip';
      await FilePicker.saveFile(
        fileName: name,
        bytes: Uint8List.fromList(bytes),
        mimeType: 'application/zip',
      );
      setState(() {
        done = [
          for (final (t, e) in cars)
            '$t: ${(e['records'] as List).length} records',
        ];
        step = 'Saved $name.';
      });
    } catch (e) {
      setState(() => step = '');
      if (mounted) {
        snack(
          context,
          'Not exported: the records could not be read from the server ($e). '
          'Nothing was changed. Try again when you are online.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Knowledge export')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Saves every record of every car, as stored on the server, in one '
            'zip file: a complete JSON file and a readable Markdown file per '
            'car. It includes ids, types, all fields (classifications, '
            'statuses, confidence, dates, part numbers, sources and the '
            'original imported values) and the links between records.\n\n'
            'Read only: nothing is deleted, merged, reclassified or changed, '
            'and nothing is written to the notebook. Needs a connection.',
            style: TextStyle(color: PL.muted, fontSize: 13, height: 1.4),
          ),
          const SizedBox(height: 16),
          Text('Cars: ${st.cars.map((c) => c.title).join(', ')}'),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Include private finances'),
            subtitle: const Text(
              'Off: no costs, budget lines or amounts. The README says '
              'which it was.',
            ),
            value: finances,
            onChanged: busy ? null : (v) => setState(() => finances = v),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            icon: const Icon(Icons.download),
            label: const Text('Export all cars'),
            onPressed: busy ? null : () => _run(st),
          ),
          if (busy)
            const Padding(
              padding: EdgeInsets.only(top: 16),
              child: LinearProgressIndicator(),
            ),
          if (step.isNotEmpty)
            Padding(padding: const EdgeInsets.only(top: 12), child: Text(step)),
          for (final d in done) Text(d),
        ],
      ),
    );
  }
}
