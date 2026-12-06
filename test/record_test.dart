import 'package:carprojects/models.dart';
import 'package:carprojects/record.dart';
import 'package:flutter_test/flutter_test.dart';

const t = '\t';
String r(List<String> c) => c.join(t);

final rec = [
  'Porsche 997.1 — Master Restoration Record',
  '1. Build sheet',
  'Brakes',
  r([
    'Component',
    'What it is',
    'Numbers',
    'Original or changed',
    'Confidence',
    'Status',
  ]),
  r([
    'Front brake pads',
    'Brembo',
    'P65011N',
    'Replacement',
    'Confirmed',
    'Fitted',
  ]),
  '2. Decisions',
  r(['Date', 'Decision', 'Why', 'Alternatives rejected']),
  r([
    '2026-09-01',
    'Retain 5 mm spacers for now. Confirmed.',
    'Offsets',
    'Thicker rear',
  ]),
  r(['?', 'Treat TPMS as absent. Hypothesis.', 'No 482', '?']),
  '3. Work done',
  r(['Date', 'Km', 'Job', 'Type', 'Who did it', 'Notes']),
  r(['2026-09-01', '?', 'Front pads replaced', 'Maintenance', '?', 'Brembo']),
  r([
    '2026-08',
    '?',
    'Bumper removed',
    'Restoration & Upgrade',
    'Paint shop',
    '',
  ]),
  'Diagnostic history and measurements',
  r(['Date', 'System', 'Observation', 'Confidence', 'Outcome']),
  r([
    '2026-10-06',
    'Battery',
    'Drains in 3–5 days.',
    'Confirmed',
    'Root cause unresolved.',
  ]),
  r(['2026-09-06', 'Side markers', 'No errors.', 'Confirmed', 'Resolved.']),
  '4. Planned work and wishlist',
  r(['Item', 'Must do or nice to have', 'Why', 'Parts needed', 'Notes']),
  r(['Diagnose battery drain', 'Must do', 'Drains', 'Meter', '']),
  r(['DSC controller', 'Nice to have', 'PASM', 'DSC', 'Deferred']),
  '5. Maintenance schedule',
  r(['Item', 'Interval (years / km)', 'Last done', 'Notes']),
  r(['Engine oil', '?', '?', 'Unknown']),
  '6. Spare parts on the shelf',
  r(['Part', 'Numbers', 'Bought for', 'Status', 'Notes']),
  r(['Dansk AOS', '99710713800', 'AOS job', 'On shelf', 'Qty 2']),
  r(['Pierburg pump', '7.28015.02.0', 'Cooling', 'Purchase unconfirmed', '']),
  '7. Open questions',
  'Engine and cooling system',
  '- Unknown: Exact AOS hose numbers.',
  '- Confirmed unresolved symptom: Frunk light does not work.',
  '8. Sources and references',
  r(['Source', 'Reference', 'What it is for']),
  r(['Bilstein', 'bilstein.com', 'Dampers']),
].join('\n');

void main() {
  test('sorts a whole record into its parts', () {
    final x = parseRecord(rec);
    expect(x.build.map((b) => b['name']), ['Front brake pads']);
    final d = x.notes.where((n) => n['kind'] == 'Decision').toList();
    expect(d.length, 2);
    expect(d[0]['tarih'], '2026-09-01');
    expect(d[0]['status'], 'Settled');
    expect(d[0]['alt'], 'Thicker rear');
    expect(d[1]['tarih'], '');
    expect(d[1]['confidence'], 'Hypothesis');
    expect(d[1]['status'], 'Open');
    final g = x.notes.where((n) => n['kind'] == 'Diagnostic').toList();
    expect(g.map((n) => n['status']), ['Open', 'Settled']);
    expect(g[0]['group'], 'Battery');
    final q = x.notes.where((n) => n['kind'] == 'Question').toList();
    expect(q.map((n) => n['title']), [
      'Exact AOS hose numbers.',
      'Frunk light does not work.',
    ]);
    expect(q[0]['group'], 'Engine and cooling system');
    expect(q.every((n) => n['status'] == 'Open'), isTrue);
    expect(x.wish.map((w) => w['must']), [true, false]);
    expect(x.jobs.map((j) => j['tarih']), ['2026-09-01', '2026-08']);
    expect(x.jobs[0]['type'], 'maintenance');
    expect(x.jobs[1]['note'], 'Done by: Paint shop');
    expect(x.spares.map((s) => s['name']), ['Dansk AOS']);
    expect(x.otherParts, 1);
  });

  test('leaves out what the car already has', () {
    final x = withoutKnown(
      parseRecord(rec),
      notes: [('Question', 'Exact AOS hose numbers')],
      wish: ['diagnose battery drain'],
      jobs: [('2026-09-01', 'FREN PAD DEĞİŞİMİ', true)],
      parts: ['Dansk AOS99710713800'],
      build: ['Brakes|Front brake pads'],
    );
    expect(x.build, isEmpty);
    expect(x.notes.where((n) => n['kind'] == 'Question').length, 1);
    expect(x.wish.map((w) => w['title']), ['DSC controller']);
    expect(x.jobs.map((j) => j['title']), ['Bumper removed']);
    expect(x.spares, isEmpty);
  });

  test('budget line with an agreed price', () {
    final b = Budget('b1', {
      'item': 'Paint',
      'tutar': 250000,
      'pb': 'TL',
      'agreed': true,
      'who': 'BRC',
      'steps': [
        {'name': 'Primer', 'tutar': 100000, 'done': true},
        {'name': 'Paint'},
      ],
    });
    expect(b.agreed, isTrue);
    expect(b.who, 'BRC');
    expect(b.steps.map((s) => s.done), [true, false]);
    expect(b.steps[1].toMap(), {'name': 'Paint'});
  });
}
