// Settings › Data checks › The garage's own exchange rates (owner,
// 2026-12-08): MK's Garage and the diecast app are independent. Fill the
// garage's own table from its own sources, compare every car's totals on
// both tables, then switch. Nothing is copied from the diecast app.
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:garage_money/garage_money.dart';
import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../own_rates.dart';
import '../store.dart';
import '../sync.dart';
import '../theme.dart';
import '../widgets.dart';
import 'rates.dart';

class OwnRatesPage extends StatefulWidget {
  const OwnRatesPage({super.key});
  @override
  State<OwnRatesPage> createState() => _OwnRatesPageState();
}

class _OwnRatesPageState extends State<OwnRatesPage> {
  List<RateCompareRow>? rows;
  bool busy = false;

  String _earliest(Store st) => earliestCostDay([
    for (final c in st.cars) ...st.costsOf(c.id).map((x) => x.tarih),
    ...st.gcosts.map((g) => g.tarih),
  ]);

  void _compare(Store st) => setState(
    () => rows = compareRates(
      cars: st.cars,
      costsOf: st.costsOf,
      budgetsOf: st.budgetOf,
      old: st.sharedRates,
      own: st.ownRates,
    ),
  );

  String _money(double v, String cur) =>
      '${cur == 'EUR' ? '€' : '\$'}${nf(v, 2)}';

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final own = st.ownRates;
    final from = _earliest(st);
    final missing = from.isEmpty
        ? const <String>[]
        : missingWeekdays(from, todayStr(), {for (final r in own) r.date});
    String range(List<Rate> l) => l.isEmpty
        ? 'empty'
        : '${l.length} days, ${fmtD(l.first.date)} – ${fmtD(l.last.date)}';
    return Scaffold(
      appBar: AppBar(title: const Text('Own exchange rates')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'MK\'s Garage keeps its own exchange rates, separate from the '
            'diecast app. They are filled only from the garage\'s own '
            'sources: your workbooks\' Kur sheets, TCMB files and TCMB. '
            'Nothing is copied from the diecast app.',
            style: TextStyle(color: PL.muted, height: 1.4),
          ),
          const SizedBox(height: 12),
          if (st.ownRatesOn) ...[
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.check_circle, color: PL.green),
              title: const Text('The sums use the garage\'s own rates'),
              subtitle: Text(
                'Own table: ${range(own)}. Switched '
                '${fmtD('${st.garageSettings['switchedAt'] ?? ''}'.split('T').first)}. '
                'The app no longer reads the diecast app\'s data.',
              ),
            ),
            OutlinedButton(
              onPressed: busy
                  ? null
                  : () async {
                      if (!await confirm(
                        context,
                        'Switch back to the old shared table?',
                        'The sums would use the table in the diecast app\'s '
                            'folder again. The garage\'s own table is kept.',
                        ok: 'Switch back',
                      )) {
                        return;
                      }
                      setState(() => busy = true);
                      final s = await st.undoOwnRates();
                      if (!context.mounted) return;
                      setState(() => busy = false);
                      snack(
                        context,
                        s == SyncState.failed
                            ? 'Not switched back.'
                            : 'Switched back to the old shared table.',
                      );
                    },
              child: const Text('Switch back'),
            ),
          ] else ...[
            Text('Garage\'s own table: ${range(own)}'),
            Text('Old shared table (in use now): ${range(st.sharedRates)}'),
            const SizedBox(height: 8),
            Text(
              from.isEmpty
                  ? 'No dated costs yet.'
                  : '${missing.length} weekday(s) since your first cost '
                        '(${fmtD(from)}) have no own rate yet.',
            ),
            const SectionTitle('1. Fill the garage\'s own table'),
            OutlinedButton.icon(
              icon: const Icon(Icons.upload_file),
              label: const Text('Import a workbook (Kur sheet) or TCMB file'),
              onPressed: () => RateActions.import(context, st, own: true),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.cloud_download),
              label: Text('Add missing days from TCMB (${missing.length})'),
              onPressed: from.isEmpty || missing.isEmpty
                  ? null
                  : () => RateActions.fetch(context, st, own: true, from: from),
            ),
            if (kIsWeb)
              const Text(
                'TCMB does not answer the browser: use the phone app for this '
                'button, or import TCMB files here.',
                style: TextStyle(color: PL.muted, fontSize: 12),
              ),
            const SectionTitle('2. Compare every car\'s totals'),
            OutlinedButton.icon(
              icon: const Icon(Icons.compare_arrows),
              label: const Text('Compare old and own rates'),
              onPressed: () => _compare(st),
            ),
            for (final r in rows ?? const <RateCompareRow>[])
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  r.same ? Icons.check_circle : Icons.info_outline,
                  color: r.same ? PL.green : PL.orange,
                ),
                title: Text(r.car.title),
                subtitle: Text(
                  [
                    'Spent: ${_money(r.spentOld, r.car.currency)} → '
                        '${_money(r.spentOwn, r.car.currency)}'
                        '${r.spentDiff.abs() < .005 ? ' (same)' : ' (${r.spentDiff > 0 ? '+' : ''}${nf(r.spentDiff, 2)})'}',
                    'With open budget: ${_money(r.projectedOld, r.car.currency)} → '
                        '${_money(r.projectedOwn, r.car.currency)}',
                    if (r.undatedOld != r.undatedOwn)
                      'Costs without a rate: ${r.undatedOld} → ${r.undatedOwn}',
                    if (r.missingOwn.isNotEmpty)
                      '${r.missingOwn.length} cost day(s) missing in the own '
                          'table: ${r.missingOwn.take(8).map(fmtD).join(', ')}'
                          '${r.missingOwn.length > 8 ? '…' : ''}',
                    if (r.differs.isNotEmpty)
                      '${r.differs.length} cost day(s) with a different rate: '
                          '${r.differs.take(8).map(fmtD).join(', ')}'
                          '${r.differs.length > 8 ? '…' : ''}',
                  ].join('\n'),
                ),
              ),
            const SectionTitle('3. Switch'),
            FilledButton(
              onPressed: busy || rows == null || own.isEmpty
                  ? null
                  : () async {
                      final diff = rows!.where((r) => !r.same).length;
                      if (!await confirm(
                        context,
                        'Use the garage\'s own rates?',
                        '${diff == 0 ? 'Every car\'s totals are the same.' : '$diff car(s) change, as shown.'} '
                            'From now on the app reads and writes only its own '
                            'rates and settings, never the diecast app\'s. '
                            'The old table is not changed. Logged; you can '
                            'switch back.',
                        ok: 'Switch',
                      )) {
                        return;
                      }
                      setState(() => busy = true);
                      final s = await st.switchToOwnRates(days: own.length);
                      if (!context.mounted) return;
                      setState(() => busy = false);
                      snack(context, switch (s) {
                        SyncState.failed => 'Not switched. Try again online.',
                        SyncState.pending =>
                          'Switched on this device; syncs when online.',
                        SyncState.confirmed => 'Switched to the own rates.',
                      });
                    },
              child: const Text('Switch to the garage\'s own rates'),
            ),
            const Text(
              'Compare first; the button stays off until you have.',
              style: TextStyle(color: PL.muted, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }
}
