// TCMB monthly deposit rates (owner 2026-12-16: "same as the diecast app,
// TRY, USD and EUR deposit rates from TCMB"). A weekly GitHub job of this
// repository (.github/workflows/deposit-rates.yml) reads them from TCMB
// EVDS with the EVDS_API_KEY secret, so the key never goes into the app,
// and publishes web/deposit_rates.json with the browser version. The app
// reads that file and keeps a copy in users/{uid}/rates/deposit.
import 'dart:convert';

import 'package:garage_money/garage_money.dart';
import 'package:http/http.dart' as http;

/// Where the published file is read from.
final depositUrls = [
  Uri.parse('https://diecast-inventory-72605.web.app/deposit_rates.json'),
  Uri.parse(
    'https://diecast-inventory-72605.firebaseapp.com/deposit_rates.json',
  ),
];

Map<String, double> _months(Object? m, {double scale = 1}) => {
  if (m is Map)
    for (final e in m.entries)
      if (e.value is num && RegExp(r'^\d{4}-\d{2}$').hasMatch('${e.key}'))
        '${e.key}': (e.value as num).toDouble() * scale,
};

/// Reads the published file: {"tl": {"series", "months": {"2026-01":
/// 47.1}}, "usd": {...}, "eur": {...}} with rates in percent. Also takes
/// the diecast file's shape (TL months at the top). Null when it holds no
/// rates.
DepositRates? parseDepositFile(String body) {
  Object? j;
  try {
    j = jsonDecode(body);
  } catch (_) {
    return null;
  }
  if (j is! Map) return null;
  Map sub(String k) => j is Map && j[k] is Map ? j[k] as Map : const {};
  final tl = sub('tl').isNotEmpty ? sub('tl') : j;
  final d = DepositRates(
    tl: _months(tl['months'], scale: .01),
    usd: _months(sub('usd')['months'], scale: .01),
    eur: _months(sub('eur')['months'], scale: .01),
    tlSeries: '${tl['series'] ?? ''}',
    usdSeries: '${sub('usd')['series'] ?? ''}',
    eurSeries: '${sub('eur')['series'] ?? ''}',
  );
  return d.isEmpty ? null : d;
}

/// The stored copy (rates as fractions).
Map<String, dynamic> depositToDoc(DepositRates d, String today) => {
  'tl': d.tl,
  'usd': d.usd,
  'eur': d.eur,
  'tlSeries': d.tlSeries,
  'usdSeries': d.usdSeries,
  'eurSeries': d.eurSeries,
  'loaded': today,
};

DepositRates depositFromDoc(Map<String, dynamic>? m) {
  if (m == null) return DepositRates.none;
  return DepositRates(
    tl: _months(m['tl']),
    usd: _months(m['usd']),
    eur: _months(m['eur']),
    tlSeries: '${m['tlSeries'] ?? ''}',
    usdSeries: '${m['usdSeries'] ?? ''}',
    eurSeries: '${m['eurSeries'] ?? ''}',
  );
}

/// Reads the published file; null with the reason when it can't.
Future<(DepositRates?, String)> fetchDeposit({http.Client? client}) async {
  var why = 'no answer';
  for (final u in depositUrls) {
    try {
      final r = await (client?.get(u) ?? http.get(u)).timeout(
        const Duration(seconds: 20),
      );
      if (r.statusCode != 200) {
        why = 'HTTP ${r.statusCode}';
        continue;
      }
      final d = parseDepositFile(utf8.decode(r.bodyBytes));
      if (d != null) return (d, '');
      why = 'the file holds no rates yet';
    } catch (e) {
      why = '$e'.split('\n').first;
    }
  }
  return (null, why);
}

/// "Nov 2026" for '2026-11'.
String depositMonth(String ym) {
  const n = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final m = int.tryParse(ym.length >= 7 ? ym.substring(5, 7) : '');
  return m == null || m < 1 || m > 12
      ? ym
      : '${n[m - 1]} ${ym.substring(0, 4)}';
}

/// One line for the screens, e.g. "TCMB monthly deposit rates to Nov 2026:
/// TL 42.3%, USD 2.9%, EUR 1.8%", or the fixed rate when none are loaded.
String depositLabel(DepositRates d, double faiz) {
  if (d.tl.isEmpty) {
    return 'TL deposit interest ${(faiz * 100).toStringAsFixed(0)}% a year '
        '(TCMB rates not loaded)';
  }
  String last(String name, Map<String, double> m) {
    if (m.isEmpty) return '';
    final k = (m.keys.toList()..sort()).last;
    return '$name ${(m[k]! * 100).toStringAsFixed(1)}%';
  }

  return 'TCMB monthly deposit rates to ${depositMonth(d.latest)}: '
      '${[last('TL', d.tl), last('USD', d.usd), last('EUR', d.eur)].where((s) => s.isNotEmpty).join(', ')}';
}
