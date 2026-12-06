import 'package:carprojects/systems.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('groups map to the 8 systems', () {
    final cases = {
      'Steering wheel': 'Interior',
      'Side markers': 'Electrical',
      'Engine mounts': 'Engine',
      'Engine: 2.8 V6': 'Engine',
      'Rear spacers': 'Brakes & wheels',
      'Calipers': 'Brakes & wheels',
      'Central locking': 'Electrical',
      'Window motor': 'Electrical',
      'Windscreen': 'Body & paint',
      'Paint': 'Body & paint',
      'Gearbox': 'Drivetrain',
      'Toploader 3-speed': 'Drivetrain',
      'Rear main seal (RMS)': 'Engine',
      'Battery': 'Electrical',
      'Insurance': 'Papers & general',
      'Shocks': 'Suspension & steering',
      'Interior': 'Interior',
      'Something odd': 'Papers & general',
      'Engine': 'Engine',
    };
    cases.forEach((g, want) => expect(systemOf(g), want, reason: g));
  });
  test('falls back to the item name', () {
    expect(systemOf('', 'Kayser AOS'), 'Engine');
    expect(systemOf('Misc', 'Brake pads'), 'Brakes & wheels');
  });
}
