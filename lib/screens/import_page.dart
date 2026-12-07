// Import a cost workbook: pick the file, check what was found against the
// totals Excel saved, choose the car, write.
import 'package:file_picker/file_picker.dart';
import 'package:garage_money/garage_money.dart';
import 'package:material_ui/material_ui.dart';

import '../calc.dart';
import '../format.dart';
import '../importer.dart';
import '../models.dart';
import '../store.dart';
import '../sync.dart';
import '../theme.dart';
import '../widgets.dart';
import 'car_page.dart';
import 'import_review.dart';
import '../reimport.dart';

class ImportPage extends StatefulWidget {
  final String? carId;
  const ImportPage({super.key, this.carId});
  @override
  State<ImportPage> createState() => _ImportPageState();
}

class _ImportPageState extends State<ImportPage> {
  ImportPlan? plan;
  String? err;
  bool busy = false;
  String target = ''; // car id, '' = new car
  final name = TextEditingController();
  String currency = 'USD';
  ReimportChoices choices = ReimportChoices();

  /// The preview as shown. It is kept (not recomputed on every rebuild),
  /// so the import applies exactly what you reviewed; records changed since
  /// are left out at apply time and listed (audit ARC-15).
  ReimportPlan? review;
  List<SettingPlan> settingsReview = const [];

  ReimportPlan _review(Store st, ImportPlan p) {
    if (review == null) {
      review = st.planImport(p, target.isEmpty ? null : target);
      settingsReview = target.isEmpty
          ? const []
          : st.settingsPlanFor(p, st.car(target));
    }
    return review!;
  }

  Future<void> _pick() async {
    final f = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['xlsx'],
    );
    if (f == null) return;
    try {
      final p = parseWorkbook(f.name, await f.xFile.readAsBytes());
      if (!mounted) return;
      final st = StoreScope.of(context);
      final same = st.cars.where((c) => c.importFile == p.fileName);
      setState(() {
        plan = p;
        choices = ReimportChoices();
        review = null;
        err = null;
        target = widget.carId ?? (same.isEmpty ? '' : same.first.id);
        name.text = p.fileName
            .replaceAll(RegExp(r'\.xlsx$', caseSensitive: false), '')
            .replaceAll('_', ' ');
      });
    } catch (e) {
      setState(() {
        plan = null;
        err = e is FormatException ? e.message : 'Could not read this file: $e';
      });
    }
  }

  Future<void> _import() async {
    final st = StoreScope.of(context);
    final p = plan!;
    if (target.isEmpty && name.text.trim().isEmpty) {
      return snack(context, 'Name the new car.');
    }
    final reviewed = _review(st, p);
    setState(() => busy = true);
    final r = await st.applyImport(
      p,
      reviewed,
      choices,
      carId: target.isEmpty ? null : target,
      newName: name.text.trim(),
      currency: currency,
      settings: settingsReview,
    );
    if (!mounted) return;
    if (r.run == ImportRun.failed && r.written == 0 && r.saved.isEmpty) {
      setState(() => busy = false);
      return snack(
        context,
        r.skipped.isNotEmpty
            ? r.skipped.first
            : 'The import was not saved: ${st.error}',
      );
    }
    // Four distinct outcomes (audit BB-06): no answer is never reported
    // as "nothing imported".
    snack(context, switch (r.run) {
      ImportRun.confirmed =>
        'Imported: ${r.written} records added or updated'
            '${r.removed > 0 ? ', deleted ${r.removed} you ticked' : ''}'
            '${r.rates > 0 ? ', added ${r.rates} rate days' : ''}.',
      ImportRun.partial =>
        'Partly imported: '
            '${[if (r.saved.isNotEmpty) '${r.saved.join(' and ')} saved', '${r.written} records confirmed'].join(', ')}'
            '; the rest is '
            '${r.state == SyncState.failed ? 'listed' : 'not confirmed yet'}.',
      ImportRun.pending =>
        'Not confirmed yet: the server has not answered. The import may '
            'still be saved.',
      ImportRun.failed => 'The import was not saved.',
    });
    if (r.skipped.isNotEmpty) {
      await showDialog<void>(
        context: context,
        builder: (d) => AlertDialog(
          title: Text(
            r.run == ImportRun.confirmed
                ? 'Left out (${r.skipped.length})'
                : 'Not all confirmed',
          ),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  r.run == ImportRun.confirmed
                      ? 'These rows were not written, nor the rows that depend '
                            'on them. Everything else was imported. Import the '
                            'file again to review them.'
                      : r.run == ImportRun.partial &&
                            r.state == SyncState.failed
                      ? 'Partly imported: '
                            '${r.saved.isEmpty ? '' : '${r.saved.join(' and ')} saved; '}'
                            '${r.written} records written; the rest was '
                            'refused or not sent. Run the preview again to '
                            'finish.'
                      : 'Not confirmed yet: the server has not answered, so '
                            'this part may still be saved. Do not import '
                            'again until the app says the server answered; '
                            'then check the car and run the preview again.',
                ),
                const SizedBox(height: 8),
                for (final x in r.skipped) Text('• $x'),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      if (!mounted) return;
    }
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => StoreScope(
          store: st,
          child: CarPage(carId: r.carId),
        ),
      ),
    );
  }

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final p = plan;
    return Scaffold(
      appBar: AppBar(title: const Text('Import Excel')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Reads the Harcamalar (costs), Bütçe (budget) and Kur (rates) '
            'sheets. "Araç" is the purchase, "Bakım" tags are maintenance, '
            'other tags such as V8 become projects, everything else is '
            'restoration & upgrade. Importing the same file again shows what '
            'would change first: changes made in the app are kept, '
            'differences are listed for you to decide, and nothing is '
            'deleted unless you tick it.',
            style: TextStyle(color: PL.muted),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: busy ? null : _pick,
            icon: const Icon(Icons.folder_open),
            label: Text(
              p == null ? 'Choose .xlsx file' : 'Choose another file',
            ),
          ),
          if (err != null)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(err!, style: const TextStyle(color: PL.red)),
            ),
          if (p != null) ..._preview(st, p),
        ],
      ),
    );
  }

  List<Widget> _preview(Store st, ImportPlan p) {
    // Check the sums with the file's own rates plus the ones already saved.
    final rates = {
      for (final r in st.rates) r.date: r,
      for (final r in p.rates) r.date: r,
    }.values.toList()..sort((a, b) => a.date.compareTo(b.date));
    final m = Money(rates);
    final car = Car('', {'faiz': p.faiz, 'stopaj': p.stopaj});
    final costs = [for (final c in p.costs) Cost(c['id'], c)];
    final t = carTotals(car, costs, const [], m);
    final buy = p.purchase;
    Widget check(String label, double app, double? xl) {
      final ok = xl == null || (app - xl).abs() < 0.01;
      return ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        leading: Icon(
          xl == null
              ? Icons.remove
              : ok
              ? Icons.check_circle
              : Icons.error,
          color: xl == null
              ? PL.muted
              : ok
              ? PL.green
              : PL.orange,
        ),
        title: Text(label),
        trailing: Text(
          xl == null ? usd2(app) : '${usd2(app)}  ·  Excel ${usd2(xl)}',
        ),
      );
    }

    return [
      const SectionTitle('What was found'),
      Text(p.fileName, style: PL.heading(18)),
      const SizedBox(height: 8),
      Text(
        '${p.costs.length} costs: ${p.count(CostType.restoration)} restoration & upgrade, '
        '${p.count(CostType.maintenance)} maintenance, ${p.count(CostType.purchase)} purchase\n'
        '${p.budgets.length} budget lines · ${p.rates.length} rate days'
        '${p.faiz == null ? '' : ' · deposit interest ${nf(p.faiz! * 100, 0)}%'}'
        '${p.projects.isEmpty ? '' : '\nProjects: ${p.projects.join(', ')}'}'
        '${buy == null ? '' : '\nPurchase: ${amt(buy['tutar'], buy['pb'])} on ${fmtD(buy['tarih'])}'}',
      ),
      const SectionTitle('Check against Excel'),
      check('Total in USD', t.all.usd, p.xlUsd),
      if (p.xlEur != null)
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          leading: Icon(
            (t.all.eur - p.xlEur!).abs() < 0.01
                ? Icons.check_circle
                : Icons.error,
            color: (t.all.eur - p.xlEur!).abs() < 0.01 ? PL.green : PL.orange,
          ),
          title: const Text('Total in EUR'),
          trailing: Text('${eur(t.all.eur)}  ·  Excel ${eur(p.xlEur)}'),
        ),
      for (final e in p.xlTagUsd.entries)
        check(
          'Tag ${e.key}',
          e.key.toLowerCase() == 'bakım'
              ? t.byType[CostType.maintenance]!.usd
              : t.byProject[e.key]?.usd ?? 0,
          e.value,
        ),
      if (t.undated > 0)
        Text(
          '${t.undated} cost(s) have no rate for their date yet.',
          style: const TextStyle(color: PL.orange),
        ),
      if (t.badDates.isNotEmpty)
        Text(
          '${t.badDates.length} cost(s) have a date that is not a real date '
          '(${t.badDates.take(3).map((c) => c.tarih).join(', ')}); '
          'they are left out of the totals.',
          style: const TextStyle(color: PL.red),
        ),
      for (final n in p.notes)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text('• $n', style: const TextStyle(color: PL.muted)),
        ),
      const SectionTitle('Into which car'),
      DropdownButtonFormField<String>(
        initialValue: target,
        isExpanded: true,
        items: [
          const DropdownMenuItem(value: '', child: Text('A new car')),
          for (final c in st.cars)
            DropdownMenuItem(
              value: c.id,
              child: Text(
                c.importFile.isEmpty
                    ? c.title
                    : '${c.title} (from ${c.importFile})',
              ),
            ),
        ],
        onChanged: (v) => setState(() {
          target = v ?? '';
          choices = ReimportChoices();
          review = null;
        }),
      ),
      if (target.isNotEmpty) ...[
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            icon: const Icon(Icons.refresh, size: 18),
            label: const Text('Run the preview again'),
            onPressed: () => setState(() {
              review = null;
              choices = ReimportChoices();
            }),
          ),
        ),
        ...importReview(
          context,
          _review(st, p),
          choices,
          (k, id) => st.linkedFrom(target, k, id),
          () => setState(() {}),
          settings: settingsReview,
        ),
      ],
      if (target.isEmpty) ...[
        TextField(
          controller: name,
          decoration: const InputDecoration(labelText: 'Name of the new car'),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            const Expanded(child: Text('Show its costs in')),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'USD', label: Text('USD')),
                ButtonSegment(value: 'EUR', label: Text('EUR')),
              ],
              selected: {currency},
              onSelectionChanged: (v) => setState(() => currency = v.first),
            ),
          ],
        ),
      ],
      const SizedBox(height: 20),
      FilledButton.icon(
        onPressed: busy ? null : _import,
        icon: busy
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.download_done),
        label: const Text('Import'),
      ),
    ];
  }
}
