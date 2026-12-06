import 'dart:convert';
import 'dart:io';

import 'package:carprojects/logos.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(() {
    final raw =
        jsonDecode(File('assets/logos/brands.json').readAsStringSync()) as List;
    Logos.setBrands([for (final m in raw) Brand(m['n'], m['s'])]);
  });

  test('every brand has its logo file', () {
    for (final b in Logos.all) {
      expect(File(b.asset).existsSync(), isTrue, reason: b.asset);
    }
  });

  test('logo found from the make', () {
    expect(Logos.forCar('', 'Porsche')?.name, 'Porsche');
    expect(Logos.forCar('', 'Ford Mustang')?.name, 'Ford Mustang'); // pony logo
    expect(Logos.forCar('', 'Ford Escort')?.name, 'Ford');
    expect(Logos.forCar('', 'mercedes')?.name, 'Mercedes-Benz');
    expect(Logos.forCar('', ''), isNull);
    expect(Logos.forCar('bmw', 'Porsche')?.name, 'BMW'); // picked by hand wins
  });
}
