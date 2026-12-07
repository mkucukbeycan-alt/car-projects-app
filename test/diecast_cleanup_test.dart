import 'package:carprojects/integrity.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('car parts and touched diecast models are told apart', () {
    final c = diecastCleanup({
      'd1': {'model': '911 GT3', 'durum': 'Koleksiyon', 'pb': 'USD'},
      'd2': {
        'model': 'Mustang',
        'sheet': 0,
        'state': 'Fitted',
        'carId': 'c1',
        'note': 'x',
      },
      'p1': {'name': 'Mega fuse #1', 'state': 'In stock', 'cost': 'k'},
    });
    expect(c.carParts.keys, ['p1']);
    expect(c.touched, {
      'd2': ['carId', 'state'],
    });
  });

  test('a clean diecast list needs nothing', () {
    expect(
      diecastCleanup({
        'd1': {'model': 'a', 'durum': 'Satıldı', 'note': 'n', 'pb': 'TL'},
      }).isEmpty,
      isTrue,
    );
  });
}
