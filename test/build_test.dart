import 'package:carprojects/build.dart';
import 'package:carprojects/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('markdown tables under headings', () {
    const md = '''
## Build sheet

### Engine in the car: 2.8 V6

| Component | What the photos show | Numbers read | Original or changed | Confidence | Photos |
| --- | --- | --- | --- | --- | --- |
| Front cover | Ford cast cover | 75TF-8505-CA | Original | Confirmed | V6/a.jpg |
| Valve covers | Painted red | None read | Original, refinished | Confirmed refinished | b.jpg |

### V8 project

| Component | What the photos show | Numbers read | Original or changed | Confidence | Photos |
| --- | --- | --- | --- | --- | --- |
| Intake | Edelbrock Performer RPM | Name cast | Aftermarket | Confirmed | c.jpg |
| Block | Small-block Ford | E0AE | Not original to the car | Hypothesis on year | d.jpg |
| Spare automatic | C4, fallback | 4K512608 | Spare | Confirmed | e.jpg |
| Water pump | Short pump | Not read | Not known | Unknown | f.jpg |
''';
    final r = parseBuildTable(md);
    expect(r.length, 6);
    expect(r[0]['unit'], 'Engine in the car: 2.8 V6');
    expect(r[0]['name'], 'Front cover');
    expect(r[0]['number'], '75TF-8505-CA');
    expect(r[0]['origin'], 'Original');
    expect(r[0]['confidence'], 'Confirmed');
    expect(r[0]['note'], 'Ford cast cover');
    expect(r[0]['photoRefs'], 'V6/a.jpg');
    expect(r[1]['origin'], 'Original, refinished');
    expect(r[2]['unit'], 'V8 project');
    expect(r[2]['origin'], 'Aftermarket');
    expect(r[3]['origin'], 'Replacement');
    expect(r[3]['confidence'], 'Hypothesis');
    // ARC-01: spare is stored as off the car, kept as spare.
    expect(r[4]['place'], 'Off the car');
    expect(r[4]['fate'], 'Keep as spare');
    expect(r[5]['origin'], 'Not known');
    expect(r[5]['confidence'], 'Unknown');
    // Every value is one the app knows.
    for (final x in r) {
      expect(buildOrigins, contains(x['origin']));
      expect(confidences, contains(x['confidence']));
      expect(buildPlaces, contains(x['place']));
    }
  });

  test('tab-separated rows, as copied from a spreadsheet', () {
    const tsv =
        'Part\tPart no\tOriginal or changed\n'
        'Alternator\t63394551\tReplacement\n'
        'Flywheel\tC5AE-6380-E\tOriginal\n';
    final r = parseBuildTable(tsv, unit: 'Engine');
    expect(r.map((x) => x['name']), ['Alternator', 'Flywheel']);
    expect(r[0]['number'], '63394551');
    expect(r.every((x) => x['unit'] == 'Engine'), isTrue);
  });

  test('no header: name and number', () {
    final r = parseBuildTable('| Distributor | DUP-123 |');
    expect(r.single['name'], 'Distributor');
    expect(r.single['number'], 'DUP-123');
  });

  test('nothing to read', () {
    expect(parseBuildTable(''), isEmpty);
    expect(parseBuildTable('just some words'), isEmpty);
  });

  test('a whole vehicle record: only build sheet tables are taken', () {
    const t = '\t';
    final rec = [
      'Ford Mustang II — Master Vehicle Record',
      'Current configuration: 2.8L Cologne V6 with 4-speed manual transmission. The 302 V8 conversion has been postponed.',
      '1. Build sheet',
      'Engine — Current 2.8L Cologne V6',
      [
        'Component',
        'What it is',
        'Numbers',
        'Original or changed',
        'Confidence',
        'Status',
      ].join(t),
      [
        'Engine markings',
        'Recorded physical engine markings',
        '24 G / E / 4 74',
        'Not known',
        'Confirmed',
        'Fitted',
      ].join(t),
      [
        'Carburettor',
        'Exact model not recovered',
        '?',
        'Not known',
        'Unknown',
        'Fitted',
      ].join(t),
      'The clutch fork candidate is recorded here as a potential spare rather than a verified shelf item, pending checks.',
      'Gearbox — Future V8 drivetrain',
      [
        'Component',
        'What it is',
        'Numbers',
        'Original or changed',
        'Confidence',
        'Status',
      ].join(t),
      [
        'Manual gearbox',
        'Ford 3-speed Toploader',
        'RAN-BM',
        'Upgrade',
        'Confirmed',
        'Off the car',
      ].join(t),
      '2. Decisions',
      ['Date', 'Decision', 'Why', 'Alternatives rejected'].join(t),
      [
        '2026-07-31',
        'Postpone the 302 conversion',
        'Clutch fork',
        'Delay',
      ].join(t),
      '3. Work done',
      ['Date', 'Km', 'Job', 'Type', 'Who did it', 'Notes'].join(t),
      [
        '2026-09-22',
        '?',
        'Exterior repaint',
        'Restoration & Upgrade',
        'Shop',
        'Booth',
      ].join(t),
      '4. Planned work and wishlist',
      [
        'Item',
        'Must do or nice to have',
        'Why',
        'Parts needed',
        'Notes',
      ].join(t),
      [
        'Wheel alignment',
        'Must do',
        'Setup',
        '?',
        'After mechanical work',
      ].join(t),
      '6. Spare parts on the shelf',
      ['Part', 'Numbers', 'Bought for', 'Status', 'Notes'].join(t),
      [
        'V8 flywheel',
        'C5AE-6380-E',
        'Future V8',
        'Retained',
        'Confirmed',
      ].join(t),
      '8. Sources and references',
      ['Source or reference', 'What it was used for'].join(t),
      ['KYB', 'Shock absorbers'].join(t),
      'Migration verification note',
      ['Area', 'Reason for verification'].join(t),
      ['VIN', 'Missing'].join(t),
    ].join('\n');
    final r = parseBuildTable(rec);
    expect(r.map((x) => x['name']), [
      'Engine markings',
      'Carburettor',
      'Manual gearbox',
    ]);
    expect(r[0]['unit'], 'Engine — Current 2.8L Cologne V6');
    expect(r[0]['number'], '24 G / E / 4 74');
    expect(r[0]['note'], 'Recorded physical engine markings');
    expect(r[1]['number'], '');
    expect(r[2]['unit'], 'Gearbox — Future V8 drivetrain');
    expect(r[2]['origin'], 'Upgrade');
    expect(r[2]['place'], 'Off the car');
  });

  test('skips vehicle identification and discussed-part tables', () {
    const t = '\t';
    final rec = [
      'Record date: 2026-12-06',
      ['Vehicle identification', 'Details', 'Confidence'].join(t),
      ['VIN', 'WP0ZZZ99Z7S000001', 'Confirmed'].join(t),
      'Brakes',
      [
        'Component',
        'What it is',
        'Numbers',
        'Original or changed',
        'Confidence',
        'Status',
      ].join(t),
      [
        'Front brake pads',
        'Brembo ceramic',
        'P65011N',
        'Replacement',
        'Confirmed',
        'Fitted',
      ].join(t),
      'Additional brake hardware identified in the discussions:',
      ['Discussed part', 'Numbers', 'Confidence'].join(t),
      ['URO front brake hardware', '013233', 'Confirmed'].join(t),
      'Windshield catalogue references discussed',
      ['Reference', 'Discussed application', 'Confidence'].join(t),
      ['997 541 911 02', 'Cabriolet tinted', 'Hypothesis'].join(t),
    ].join('\n');
    final r = parseBuildTable(rec);
    expect(r.map((x) => x['name']), ['Front brake pads']);
    expect(r[0]['unit'], 'Brakes');
  });
}
