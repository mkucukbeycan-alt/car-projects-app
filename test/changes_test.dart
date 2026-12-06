import 'package:carprojects/changes.dart';
import 'package:carprojects/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final old = BuildItem('b1', {
    'unit': 'Wheels',
    'name': 'Rear spacers',
    'number': '5 mm',
    'origin': 'Original',
    'confidence': 'Hypothesis',
    'place': 'Fitted',
  });
  Map<String, dynamic> now(Map<String, dynamic> x) => {
    'unit': 'Wheels',
    'name': 'Rear spacers',
    'number': '5 mm',
    'origin': 'Original',
    'confidence': 'Hypothesis',
    'place': 'Fitted',
    'note': '',
    ...x,
  };

  test('new item', () {
    expect(
      buildChange(null, now({'number': '997 361 605 90'})),
      'Added Rear spacers (Fitted, 997 361 605 90, Original)',
    );
  });
  test('nothing changed', () => expect(buildChange(old, now({})), isNull));
  test('number, place and confidence', () {
    expect(
      buildChange(
        old,
        now({
          'number': '10 mm',
          'place': 'Off the car',
          'confidence': 'Confirmed',
        }),
      ),
      'Rear spacers: Fitted → Off the car; number 5 mm → 10 mm; '
      'Hypothesis → Confirmed',
    );
  });
  test('history note', () {
    expect(
      buildChange(old, now({'note': 'Seen when painting calipers'})),
      'Rear spacers: note: Seen when painting calipers',
    );
  });
  test('car status and odometer', () {
    final c = Car('c', {'status': 'garage', 'km': 95000});
    expect(carChanges(c, {'status': 'forSale', 'km': 96200}), [
      'Status: In the garage → For sale',
      'Odometer: 95000 km → 96200 km',
    ]);
    expect(carChanges(c, {'status': 'garage', 'km': 95000}), isEmpty);
  });
}
