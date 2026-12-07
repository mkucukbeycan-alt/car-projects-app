// The Library station also counts manuals kept in car documents (UAT).
import 'package:carprojects/models.dart';
import 'package:carprojects/screens/library.dart';
import 'package:carprojects/store.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

class _Db implements FirebaseFirestore {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  test(
    'car manuals and spec sheets count in the library; other papers do not',
    () {
      final st = Store('u', db: _Db());
      st.carsLoaded = true;
      st.cars = [
        Car('p', {'name': '997'}),
      ];
      st.docs['p'] = [
        CarDoc('m1', {'kind': 'Manual', 'title': 'Owner manual'}),
        CarDoc('m2', {'kind': 'Manual', 'title': 'PCM manual'}),
        CarDoc('s1', {'kind': 'Spec sheet', 'title': 'Option codes'}),
        CarDoc('i1', {'kind': 'Insurance', 'title': 'Kasko'}),
      ];
      expect(carReferenceDocs(st).map((x) => x.$2.id), ['m1', 'm2', 's1']);
      expect(libraryCount(st), 3);
    },
  );
}
