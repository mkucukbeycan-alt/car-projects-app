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
    expect(r[4]['place'], 'Spare');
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
}
