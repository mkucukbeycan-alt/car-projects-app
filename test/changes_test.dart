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

  test('old categories read as maker + tags, spare as off the car', () {
    final up = BuildItem('x', {'name': 'Wheel', 'origin': 'Upgrade'});
    expect(up.maker, 'Aftermarket');
    expect(up.tags, ['Upgrade']);
    final rf = BuildItem('x', {'origin': 'Original, refinished'});
    expect(rf.origin, 'Original · Refinished');
    expect(rf.changed, isFalse);
    final sp = BuildItem('x', {'place': 'Spare'});
    expect(sp.where, 'Off the car: Keep as spare');
  });
  test('steering wheel: aftermarket and upgrade; old markers for sale', () {
    final wheel = BuildItem('w', {
      'name': 'Steering wheel',
      'maker': 'Aftermarket',
      'tags': ['Upgrade'],
      'place': 'Fitted',
      'fate': 'For sale',
    });
    expect(wheel.origin, 'Aftermarket · Upgrade');
    expect(wheel.fate, ''); // fitted parts have no fate
    expect(
      buildChange(
        old,
        now({'place': 'Off the car', 'fate': 'For sale', 'maker': 'Original'}),
      ),
      'Rear spacers: Fitted → Off the car: For sale',
    );
  });

  test('spec changes say factory and now', () {
    final old = [
      SpecLine({'key': 'Drive', 'factory': '4WD'}),
      SpecLine({'key': 'Colour', 'factory': 'Black'}),
    ];
    final now = [
      SpecLine({'key': 'Drive', 'factory': '4WD', 'now': 'RWD'}),
      SpecLine({'key': 'Colour', 'factory': 'Black', 'now': 'BRC metallic'}),
    ];
    expect(specChanges(old, now), [
      'Spec: Drive 4WD → RWD (factory 4WD)',
      'Spec: Colour Black → BRC metallic (factory Black)',
    ]);
    expect(specChanges(now, now), isEmpty);
    // A new car's first spec: only changed lines are news.
    expect(
      specChanges([], [
        SpecLine({'key': 'Body', 'factory': 'Cabrio'}),
      ]),
      isEmpty,
    );
  });
}
