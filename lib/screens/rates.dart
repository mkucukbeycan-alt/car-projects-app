// Exchange rates: add a day by hand, import a TCMB XML or EVDS .xlsx file
// (or a workbook's Kur sheet), fetch from TCMB, delete the last row. The
// garage's own table once switched (2026-12-08); `own: true` fills the own
// table before the switch. Never the diecast app's data after the switch.
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:garage_money/garage_money.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../deposit.dart';
import '../edit.dart';
import '../format.dart';
import '../importer.dart' show parseWorkbook;
import '../own_rates.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';

class RateActions {
  static Future<void> add(BuildContext context, Store st) async {
    var date = todayStr();
    final u = TextEditingController(), e = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, set) => AlertDialog(
          title: const Text('Add a rate'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('TCMB efektif alış for that day.'),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                icon: const Icon(Icons.event),
                label: Text(fmtD(date)),
                onPressed: () async {
                  final p = await showDatePicker(
                    context: d,
                    initialDate: DateTime.tryParse(date) ?? DateTime.now(),
                    firstDate: DateTime(2000),
                    lastDate: DateTime.now(),
                  );
                  if (p != null) set(() => date = todayStr(p));
                },
              ),
              TextField(
                controller: u,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(labelText: 'USD'),
              ),
              TextField(
                controller: e,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(labelText: 'EUR'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(d, true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    final uv = parseNum(u.text), ev = parseNum(e.text);
    disposeAfterDialog([u, e]); // audit AUD-18-05
    if (ok != true) return;
    if (!(uv > 0) || !(ev > 0)) {
      if (context.mounted) _snack(context, 'Enter both rates.');
      return;
    }
    st.saveRates([
      ...st.rates.where((r) => r.date != date),
      Rate(date, uv, ev),
    ]);
    if (context.mounted) _snack(context, 'Rate saved');
  }

  static Future<void> import(
    BuildContext context,
    Store st, {
    bool? own,
  }) async {
    final f = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['xml', 'xlsx'],
    );
    if (f == null) return;
    List<(String, double, double)> got;
    try {
      final bytes = await f.xFile.readAsBytes();
      try {
        got = parseRateFile(f.name, bytes);
      } on FormatException {
        // A cost workbook: its Kur sheet (the garage's own source).
        final w = parseWorkbook(f.name, bytes);
        if (w.rates.isEmpty) rethrow;
        got = [for (final r in w.rates) (r.date, r.usd, r.eur)];
      }
    } catch (e) {
      if (context.mounted) {
        _snack(
          context,
          e is FormatException ? e.message : 'Could not read this file.',
        );
      }
      return;
    }
    got.sort((a, b) => a.$1.compareTo(b.$1));
    final have = {for (final r in st.ratesFor(own: own)) r.date: r};
    var add = 0, chg = 0;
    for (final (d, u, e) in got) {
      final o = have[d];
      if (o == null) {
        add++;
      } else if ((o.usd - u).abs() > 1e-9 || (o.eur - e).abs() > 1e-9) {
        chg++;
      }
    }
    if (!context.mounted) return;
    final range = '${fmtD(got.first.$1)} – ${fmtD(got.last.$1)}';
    if (add == 0 && chg == 0) {
      _snack(
        context,
        '${got.length} days found ($range). All already up to date.',
      );
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('${got.length} days found'),
        content: Text(
          '$range\n$add new, $chg with different values.\n\n'
          'Latest: ${fmtD(got.last.$1)} · USD ${nf(got.last.$2, 4)} · EUR ${nf(got.last.$3, 4)}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Import'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    for (final (d, u, e) in got) {
      have[d] = Rate(d, u, e);
    }
    st.saveRates(have.values.toList(), own: own);
    if (context.mounted) _snack(context, 'Imported: $add new, $chg updated.');
  }

  /// Days read at the same time when fetching from TCMB.
  static const parallel = 4;

  /// Shown when the browser cannot reach TCMB.
  static const webBlockedMessage =
      'The browser version cannot read rates from TCMB directly (the '
      'bank\'s site does not allow it). Use Import rates with a TCMB XML or '
      'EVDS file, or Fetch from TCMB in the phone app.';

  /// TCMB daily file for [day] (YYYY-MM-DD), or today's latest.
  static Uri tcmbUrl(String? day) {
    if (day == null) {
      return Uri.parse('https://www.tcmb.gov.tr/kurlar/today.xml');
    }
    final y = day.substring(0, 4),
        m = day.substring(5, 7),
        d = day.substring(8);
    return Uri.parse('https://www.tcmb.gov.tr/kurlar/$y$m/$d$m$y.xml');
  }

  /// Weekdays after the latest saved rate up to today (at most 60 days).
  static List<String> missingDays(String? last, String today) {
    final end = DateTime.parse(today);
    var d = last == null
        ? end
        : DateTime.parse(last).add(const Duration(days: 1));
    final earliest = end.subtract(const Duration(days: 60));
    if (d.isBefore(earliest)) d = earliest;
    String iso(DateTime x) =>
        '${x.year}-${'${x.month}'.padLeft(2, '0')}-${'${x.day}'.padLeft(2, '0')}';
    return [
      for (; !d.isAfter(end); d = d.add(const Duration(days: 1)))
        if (d.weekday <= 5) iso(d),
    ];
  }

  /// Fetches TCMB efektif alış rates for the days since the latest saved one.
  /// Only adds new days; never changes rates you already have.
  ///
  /// Audit RSK-03: reads up to [parallel] days at once, can be cancelled,
  /// and in the browser checks first whether TCMB can be reached at all
  /// (the bank's site may refuse browser requests), pointing to Import
  /// rates or the phone app instead of trying every day.
  ///
  /// With [from], asks for every weekday from [from] to today that the
  /// table has no rate for (filling the garage's own table, 2026-12-08).
  static Future<void> fetch(
    BuildContext context,
    Store st, {
    bool? own,
    String? from,
  }) async {
    final table = st.ratesFor(own: own);
    final last = table.isEmpty ? null : table.last.date;
    final days = from == null
        ? missingDays(last, todayStr())
        : missingWeekdays(from, todayStr(), {for (final r in table) r.date});
    final progress = ValueNotifier<String>('Contacting TCMB…');
    var cancelled = false;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (d) => AlertDialog(
        content: Row(
          children: [
            const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: ValueListenableBuilder(
                valueListenable: progress,
                builder: (_, v, _) => Text(v),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              cancelled = true;
              progress.value = 'Stopping…';
            },
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
    final got = <String, (double, double)>{};
    var failed = 0;
    var offline = false;
    Future<bool> one(Uri u) async {
      try {
        final r = await http
            .get(u, headers: {'User-Agent': 'Mozilla/5.0 (Linux; Android 14)'})
            .timeout(const Duration(seconds: 20));
        if (r.statusCode == 404) return true; // holiday, or not published yet
        if (r.statusCode != 200) {
          failed++;
          return false;
        }
        for (final (d, us, eu) in parseRateFile('x.xml', r.bodyBytes)) {
          got[d] = (us, eu);
        }
        return true;
      } catch (e) {
        if ('$e'.contains('host lookup') || '$e'.contains('SocketException')) {
          offline = true;
        }
        failed++;
        return false;
      }
    }

    // In the browser, one request tells whether TCMB answers at all.
    var reachable = true;
    if (kIsWeb) reachable = await one(tcmbUrl(null));
    if (reachable) {
      for (
        var i = 0;
        i < days.length && !offline && !cancelled;
        i += parallel
      ) {
        final chunk = days.skip(i).take(parallel).toList();
        progress.value =
            'Reading ${fmtD(chunk.first)}… (${i + chunk.length}/${days.length})';
        await Future.wait([for (final d in chunk) one(tcmbUrl(d))]);
      }
      if (!offline && !cancelled && !kIsWeb) {
        progress.value = 'Reading today\'s rates…';
        await one(tcmbUrl(null));
      }
    }
    if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
    if (!context.mounted) return;
    final have = {for (final r in st.ratesFor(own: own)) r.date: r};
    final fresh = got.entries.where((e) => !have.containsKey(e.key)).toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    if (!reachable) {
      return _snack(context, webBlockedMessage);
    }
    if (offline && got.isEmpty) {
      return _snack(context, 'No internet connection. Try again later.');
    }
    if (fresh.isEmpty) {
      return _snack(
        context,
        failed > 0 && got.isEmpty
            ? 'Could not reach TCMB right now. Try again later, or use Import rates.'
            : 'Already up to date${last == null ? '' : ' (latest ${fmtD(last)})'}.',
      );
    }
    for (final e in fresh) {
      have[e.key] = Rate(e.key, e.value.$1, e.value.$2);
    }
    st.saveRates(have.values.toList(), own: own);
    final l = fresh.last;
    _snack(
      context,
      '${cancelled ? 'Stopped. ' : ''}Added ${fresh.length} day${fresh.length == 1 ? '' : 's'}. Latest ${fmtD(l.key)}: USD ${nf(l.value.$1, 4)}, EUR ${nf(l.value.$2, 4)}.',
    );
  }

  static Future<void> deleteLast(BuildContext context, Store st) async {
    if (st.rates.isEmpty) return;
    final last = st.rates.last;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Delete the latest rate?'),
        content: Text(
          '${fmtD(last.date)} · USD ${nf(last.usd, 4)} · EUR ${nf(last.eur, 4)}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true) st.saveRates(st.rates.sublist(0, st.rates.length - 1));
  }

  static void _snack(BuildContext context, String t) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
}

class RatesPage extends StatelessWidget {
  const RatesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final rows = st.rates.reversed.take(60).toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Exchange rates'),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) => switch (v) {
              'add' => RateActions.add(context, st),
              'import' => RateActions.import(context, st),
              _ => RateActions.deleteLast(context, st),
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'add', child: Text('Add a day by hand')),
              PopupMenuItem(
                value: 'import',
                child: Text('Import TCMB/EVDS file'),
              ),
              PopupMenuItem(value: 'del', child: Text('Delete the latest day')),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => RateActions.fetch(context, st),
        icon: const Icon(Icons.sync),
        label: const Text('Fetch from TCMB'),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 96),
        children: [
          const SectionTitle('Deposit interest'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
            child: Text(
              '${depositLabel(st.deposit, .4)}. Each month earns that '
              'month\'s rate, compounded monthly, after stopaj: TL money in a '
              'TL deposit, and the same money in a USD or EUR deposit. '
              'Refreshed weekly from TCMB EVDS.',
              style: const TextStyle(color: PL.muted),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 16, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const ValueKey('deposit-reload'),
                icon: const Icon(Icons.sync, size: 18),
                label: const Text('Load deposit rates now'),
                onPressed: () async {
                  final msg = await st.refreshDeposit(force: true);
                  if (context.mounted) RateActions._snack(context, msg);
                },
              ),
            ),
          ),
          const SectionTitle('Exchange rates'),
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'TCMB efektif alış. A payment uses the latest rate on or before '
              'its date. The same table is used by the diecast app.',
              style: TextStyle(color: PL.muted),
            ),
          ),
          SectionTitle(
            st.rates.isEmpty
                ? 'No rates yet'
                : '${st.rates.length} days, ${fmtD(st.rates.first.date)} – ${fmtD(st.rates.last.date)}',
          ),
          for (final r in rows)
            ListTile(
              dense: true,
              title: Text(fmtD(r.date)),
              trailing: Text('USD ${nf(r.usd, 4)}   EUR ${nf(r.eur, 4)}'),
            ),
        ],
      ),
    );
  }
}
