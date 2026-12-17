// Read-only knowledge export (owner request 21:29Z, chosen 21:31Z): every
// record of each car as stored, with its permanent id, type, all its fields
// (classifications, statuses, confidence, dates, part numbers, source keys
// and the original imported values where kept) and its relationships, for
// the board's knowledge quality audit. Nothing here writes anything: the
// records are read from the server and turned into files.
import 'dart:convert';

import 'package:archive/archive.dart';

import 'protect.dart' show incomingAll, outgoingLinks, LinkFrom;
import 'privacy.dart';

/// One record as read: where it lives, its id and its stored fields.
class ExportRecord {
  /// Collection name: build, notes, wish, maint, jobs, costs, budget,
  /// photos, docs, xlkeys, inventory, shelf, parts, library, car.
  final String col;
  final String id;
  final Map<String, dynamic> data;
  const ExportRecord(this.col, this.id, this.data);
}

/// The records an export may contain: without [finances], private
/// collections are left out and money fields are removed (lib/privacy.dart;
/// board decision 2026-12-08: finances excluded by default).
List<ExportRecord> exportable(
  List<ExportRecord> records, {
  required bool finances,
}) => finances
    ? records
    : [
        for (final r in records)
          if (!isPrivateCollection(r.col))
            ExportRecord(r.col, r.id, withoutPrivate(r.col, r.data)),
      ];

/// What each collection holds, in plain words (the record type).
const exportTypes = <String, String>{
  'car': 'Car',
  'build': 'Build sheet entry',
  'notes': 'Notebook entry',
  'wish': 'Planned work / wishlist item',
  'maint': 'Maintenance plan item',
  'jobs': 'Work done record',
  'costs': 'Purchase / cost',
  'budget': 'Budget line',
  'photos': 'Photo',
  'docs': 'Car document (older per-car store)',
  'library': 'Library document',
  'inventory': 'Physical part (inventory)',
  'shelf': 'Shelf item (consumable / tool)',
  'parts': 'Spare part (older store)',
  'xlkeys': 'Excel source-key claim',
};

/// Said on every library record of kind "Reference" (owner 2026-12-17):
/// a render, internet picture or web page kept to look things up.
const referenceCaution =
    'Reference, not a fact about this car: a picture or web page kept to '
    'look things up (e.g. a colour render or a part-identification site). '
    'Do not read it as how the car is.';

/// Whether [r] is reference material rather than a record of the car.
bool isReferenceRecord(ExportRecord r) =>
    r.col == 'library' && r.data['kind'] == 'Reference';

/// The order of the sections.
const exportOrder = [
  'car',
  'build',
  'inventory',
  'parts',
  'photos',
  'docs',
  'library',
  'notes',
  'wish',
  'maint',
  'jobs',
  'costs',
  'budget',
  'shelf',
  'xlkeys',
];

/// Kind names [outgoingLinks] uses, by collection.
const _linkKind = {
  'costs': 'cost',
  'wish': 'wish',
  'jobs': 'job',
  'maint': 'maint',
  'inventory': 'item',
  'shelf': 'shelf',
  'library': 'library',
  'car': 'car',
};

/// Firestore values as plain JSON: timestamps as ISO text, references as
/// their path; everything else as it is.
Object? plain(Object? v) {
  if (v == null || v is String || v is num || v is bool) return v;
  if (v is Map) return {for (final e in v.entries) '${e.key}': plain(e.value)};
  if (v is Iterable) return [for (final x in v) plain(x)];
  // Timestamp, DocumentReference, GeoPoint… without importing Firestore.
  try {
    final d = (v as dynamic).toDate();
    if (d is DateTime) return d.toUtc().toIso8601String();
  } catch (_) {}
  try {
    final p = (v as dynamic).path;
    if (p is String) return {'ref': p};
  } catch (_) {}
  return '$v';
}

/// A short name for a record: its own title field.
String titleOf(Map<String, dynamic> d) {
  for (final k in [
    'name',
    'title',
    'item',
    'part',
    'key',
    'text',
    'caption',
    'what',
  ]) {
    final s = '${d[k] ?? ''}'.trim();
    if (s.isNotEmpty) return s.length > 120 ? '${s.substring(0, 117)}…' : s;
  }
  return '(no title)';
}

/// Every id a record mentions (any string in any field equal to the id of
/// another exported record). Ids shorter than 12 characters are left out,
/// so short codes and numbers are not taken for ids.
Map<String, List<String>> _mentions(
  ExportRecord r,
  Map<String, List<ExportRecord>> byId,
) {
  final out = <String, List<String>>{};
  void walk(Object? v, String path) {
    if (v is String) {
      final hits = byId[v] ?? byId[v.split('→').last] ?? const [];
      for (final h in hits) {
        if (h.col == r.col && h.id == r.id) continue;
        out.putIfAbsent('${h.col}/${h.id}', () => []).add(path);
      }
      // Typed references, e.g. 'lib:<id>', 'photo:<id>', 'doc:<id>'.
      final i = v.indexOf(':');
      if (i > 0 && i < v.length - 1) {
        for (final h in byId[v.substring(i + 1)] ?? const <ExportRecord>[]) {
          out.putIfAbsent('${h.col}/${h.id}', () => []).add(path);
        }
      }
    } else if (v is Map) {
      for (final e in v.entries) {
        walk(e.value, path.isEmpty ? '${e.key}' : '$path.${e.key}');
      }
    } else if (v is List) {
      for (final (i, x) in v.indexed) {
        walk(x, '$path[$i]');
      }
    }
  }

  walk(r.data, '');
  return out;
}

/// The export of one car: all its records, each with its fields and its
/// links both ways. [records] holds the car's own records and the
/// garage-wide records that belong to it (parts, shelf items, library
/// documents, spare parts). [carIds] are all cars, for library documents
/// linked to the whole garage.
Map<String, Object?> carExport({
  required String carId,
  required List<ExportRecord> records,
  required Iterable<String> carIds,
  required String exportedAt,
  required String appVersion,
}) {
  final byId = <String, List<ExportRecord>>{};
  for (final r in records) {
    if (r.id.length >= 12) byId.putIfAbsent(r.id, () => []).add(r);
  }
  // Typed links (the ones the app's own guards use).
  final typed = incomingAll([
    for (final r in records)
      if (_linkKind[r.col] != null)
        (
          _linkKind[r.col]!,
          ['inventory', 'shelf', 'library'].contains(r.col) ? '' : carId,
          r.id,
          r.data,
        ),
  ], carIds: carIds);
  final out = <Map<String, Object?>>[];
  final mentioned = <String, List<String>>{}; // target -> sources
  final mentionsOf = <ExportRecord, Map<String, List<String>>>{};
  for (final r in records) {
    final m = _mentions(r, byId);
    mentionsOf[r] = m;
    for (final t in m.keys) {
      mentioned.putIfAbsent(t, () => []).add('${r.col}/${r.id}');
    }
  }
  final sorted = [...records]
    ..sort((a, b) {
      final c = exportOrder
          .indexOf(a.col)
          .compareTo(exportOrder.indexOf(b.col));
      return c != 0 ? c : a.id.compareTo(b.id);
    });
  for (final r in sorted) {
    final k = _linkKind[r.col];
    final own = k == null
        ? const <String, String>{}
        : outgoingLinks(
            k,
            ['inventory', 'shelf', 'library'].contains(r.col) ? '' : carId,
            r.data,
            carIds: carIds,
          );
    final key = switch (r.col) {
      'costs' => 'cost:$carId:${r.id}',
      'budget' => 'budget:$carId:${r.id}',
      'maint' => 'maint:$carId:${r.id}',
      'jobs' => 'job:$carId:${r.id}',
      'library' => 'library:${r.id}',
      _ => '',
    };
    out.add({
      'id': r.id,
      'collection': r.col,
      'type': isReferenceRecord(r)
          ? 'Reference (not a fact about this car)'
          : exportTypes[r.col] ?? r.col,
      if (isReferenceRecord(r)) 'caution': referenceCaution,
      'title': titleOf(r.data),
      'fields': plain(r.data),
      'links': {
        'to': {for (final e in own.entries) e.key: e.value},
        'from': [
          for (final LinkFrom l in typed[key] ?? const [])
            {'record': l.source, 'as': l.what},
        ],
        'mentions': {for (final e in mentionsOf[r]!.entries) e.key: e.value},
        'mentionedBy': mentioned['${r.col}/${r.id}'] ?? const [],
      },
    });
  }
  return {
    'export': {
      'kind': 'MK\'s Garage knowledge export (read-only)',
      'car': carId,
      'exportedAt': exportedAt,
      'appVersion': appVersion,
      'readOnly': true,
      'note':
          'Every record as stored on the server at the time of export. '
          'Nothing was changed by the export. "fields" holds all stored '
          'fields, including classifications, statuses, confidence, dates, '
          'part numbers, source keys (srcKey, fp, src) and the original '
          'imported values (xl) where kept. "links.to"/"links.from" are the '
          'links the app itself checks; "mentions"/"mentionedBy" list every '
          'field that holds another exported record\'s id.',
    },
    'counts': {
      for (final c in exportOrder)
        if (records.any((r) => r.col == c))
          c: records.where((r) => r.col == c).length,
    },
    'records': out,
  };
}

/// The same export as readable Markdown, one section per record type.
String carExportText(Map<String, Object?> e) {
  final b = StringBuffer();
  final head = e['export'] as Map;
  final recs = (e['records'] as List).cast<Map<String, Object?>>();
  final car = recs.where((r) => r['collection'] == 'car').firstOrNull;
  b.writeln('# Knowledge export — ${car?['title'] ?? head['car']}');
  b.writeln();
  b.writeln(
    'Car id `${head['car']}` · exported ${head['exportedAt']} · app '
    '${head['appVersion']} · read-only (nothing was changed).',
  );
  b.writeln();
  b.writeln('${head['note']}');
  b.writeln();
  b.writeln('| Type | Records |');
  b.writeln('|---|---|');
  for (final MapEntry(:key, :value) in (e['counts'] as Map).entries) {
    b.writeln('| ${exportTypes[key] ?? key} | $value |');
  }
  String val(Object? v) {
    if (v is Map || v is List) return '`${jsonEncode(v)}`';
    final s = '$v'.replaceAll('\n', ' ⏎ ');
    return s;
  }

  String? section;
  for (final r in recs) {
    if (r['collection'] != section) {
      section = r['collection'] as String;
      b.writeln();
      b.writeln('## ${exportTypes[section] ?? section}');
    }
    b.writeln();
    b.writeln('### ${r['title']}');
    b.writeln();
    b.writeln('- **id:** `${r['id']}` (${r['collection']})');
    if (r['caution'] case final String c) b.writeln('- **$c**');
    final f = (r['fields'] as Map).cast<String, Object?>();
    final keys = f.keys.toList()..sort();
    for (final k in keys) {
      final v = f[k];
      if (v == null || (v is String && v.isEmpty)) continue;
      if (v is List && v.isEmpty) continue;
      if (v is Map && v.isEmpty) continue;
      b.writeln('- $k: ${val(v)}');
    }
    final l = r['links'] as Map;
    final to = l['to'] as Map;
    final from = l['from'] as List;
    final men = l['mentions'] as Map;
    final by = l['mentionedBy'] as List;
    if (to.isNotEmpty) {
      b.writeln('- *links to:* ${to.keys.join(', ')}');
    }
    if (from.isNotEmpty) {
      b.writeln(
        '- *linked from:* '
        '${from.map((x) => '${(x as Map)['record']} (${x['as']})').join(', ')}',
      );
    }
    if (men.isNotEmpty) {
      b.writeln(
        '- *mentions:* '
        '${men.entries.map((x) => '${x.key} (${(x.value as List).join(', ')})').join('; ')}',
      );
    }
    if (by.isNotEmpty) b.writeln('- *mentioned by:* ${by.join(', ')}');
  }
  return b.toString();
}

/// A file name part from a car title.
String slugOf(String s) {
  final t = s
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  return t.isEmpty ? 'car' : t;
}

/// One zip with a JSON and a Markdown file per car and a README.
List<int> exportZip(
  List<(String, Map<String, Object?>)> cars, {
  required String exportedAt,
  required String appVersion,
  bool finances = false,
}) {
  final a = Archive();
  void add(String name, String text) {
    a.addFile(ArchiveFile.bytes(name, utf8.encode(text)));
  }

  final readme = StringBuffer()
    ..writeln("# MK's Garage — knowledge export (read-only)")
    ..writeln()
    ..writeln(
      'Exported $exportedAt from app $appVersion for the knowledge '
      'quality audit. The export only read the records; nothing was '
      'deleted, merged, reclassified or changed.',
    )
    ..writeln()
    ..writeln(
      'Per car: `<car>.json` (complete, machine-readable) and '
      '`<car>.md` (the same, readable).',
    )
    ..writeln()
    ..writeln(
      finances
          ? '**Mode: finances INCLUDED** (costs, budget lines and amount '
                'fields), at the owner\'s explicit request.'
          : '**Mode: finances EXCLUDED** (default). No costs, budget lines, '
                'garage running costs or amount fields; links to costs are '
                'kept as ids only.',
    )
    ..writeln()
    ..writeln('| Car | Records | Files |')
    ..writeln('|---|---|---|');
  final used = <String>{};
  for (final (title, e) in cars) {
    var slug = slugOf(title);
    while (!used.add(slug)) {
      slug = '$slug-2';
    }
    add('$slug.json', const JsonEncoder.withIndent('  ').convert(e));
    add('$slug.md', carExportText(e));
    readme.writeln(
      '| $title | ${(e['records'] as List).length} | '
      '`$slug.json`, `$slug.md` |',
    );
  }
  add('README.md', readme.toString());
  return ZipEncoder().encode(a);
}
