import 'package:carprojects/systems.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('groups map to the 8 systems (Drivetrain split 2026-12-15)', () {
    final cases = {
      'Steering wheel': 'Interior',
      'Side markers': 'Electrical',
      'Engine mounts': 'Engine',
      'Engine: 2.8 V6': 'Engine',
      'Rear spacers': 'Chassis',
      'Calipers': 'Chassis',
      'Central locking': 'Electrical',
      'Window motor': 'Electrical',
      'Windscreen': 'Body & exterior',
      'Paint': 'Body & exterior',
      'Gearbox': 'Transmission',
      'Toploader 3-speed': 'Transmission',
      'Rear axle': 'Driveline',
      'Rear main seal (RMS)': 'Engine',
      'Battery': 'Electrical',
      'Insurance': 'General',
      'Shocks': 'Chassis',
      'Interior': 'Interior',
      'Something odd': 'General',
      'Engine': 'Engine',
    };
    cases.forEach((g, want) => expect(systemOf(g), want, reason: g));
  });
  test('falls back to the item name', () {
    expect(systemOf('', 'Kayser AOS'), 'Engine');
    expect(systemOf('Misc', 'Brake pads'), 'Chassis');
  });
}
