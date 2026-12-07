// Phase 4b (ADR-9): one document store; car Documents are a filtered view.
import 'package:carprojects/integrity.dart';
import 'package:carprojects/models.dart';
import 'package:carprojects/screens/evidence.dart';
import 'package:carprojects/screens/library.dart';
import 'package:carprojects/store.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

class _Db implements FirebaseFirestore {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Store store() {
  final st = Store('u', db: _Db());
  st.carsLoaded = true;
  st.cars = [
    Car('p', {'name': '997'}),
    Car('m', {'name': 'Mustang'}),
  ];
  st.docs['p'] = [
    CarDoc('d1', {
      'kind': 'Manual',
      'title': 'PCM manual',
      'url': 'https://x/users/u/cars/p/docs/a.pdf',
      'mime': 'application/pdf',
      'tarih': '2007',
      'note': 'from the glovebox',
    }),
    CarDoc('d2', {'kind': 'Insurance', 'title': 'Kasko', 'due': '2027-03-01'}),
  ];
  return st;
}

LibraryItem lib(String id, Map<String, dynamic> m) => LibraryItem(id, m);

void main() {
  test('the copy keeps id, file, dates and note, and adds car + source', () {
    final st = store();
    final p = docCopyPlan('p', st.carDocsOf('p'), st.library);
    expect(p.toCopy.keys, ['d1', 'd2']);
    final d1 = p.toCopy['d1']!;
    expect(d1['url'], 'https://x/users/u/cars/p/docs/a.pdf');
    expect(d1['tarih'], '2007');
    expect(d1['note'], 'from the glovebox');
    expect(d1['cars'], ['p']);
    expect(d1['legacy'], 'garage/p/docs/d1');
    // After the copy: same documents on the car, each once; evidence by
    // the old id still opens.
    st.library = [for (final e in p.toCopy.entries) lib(e.key, e.value)];
    expect(st.docsOf('p').map((d) => (d.id, d.fromLib)), [
      ('d1', true),
      ('d2', true),
    ]);
    expect(st.docsOf('p').first.due, '');
    expect(st.docsOf('p').last.due, '2027-03-01');
    expect(evidenceOf(st, 'p', 'doc:d1')?.$2, 'PCM manual');
    expect(st.documentCount, 2);
    final again = docCopyPlan('p', st.carDocsOf('p'), st.library);
    expect((again.toCopy.length, again.copied.length), (0, 2));
    expect(st.copiedCarDocs('p').length, 2);
  });

  test('an id already used by another library item is left out', () {
    final st = store();
    st.library = [
      lib('d2', {'kind': 'Other', 'title': 'Something else'}),
    ];
    final p = docCopyPlan('p', st.carDocsOf('p'), st.library);
    expect(p.toCopy.keys, ['d1']);
    expect(p.clashes, ['d2']);
  });

  test('one document on two cars counts once and shows on both', () {
    final st = store();
    st.docs.clear();
    st.library = [
      lib('w', {
        'kind': 'Wiring diagram',
        'title': 'Relay box',
        'cars': ['p', 'm'],
      }),
      lib('g', {'kind': "Owner's manual", 'title': 'Jack manual'}),
    ];
    expect(st.docsOf('p').single.id, 'w');
    expect(st.docsOf('m').single.id, 'w');
    expect(st.documentCount, 2);
    expect(libraryCount(st), 2);
    // A general document (no car) is in the library only.
    expect(st.docsOf('p').any((d) => d.id == 'g'), isFalse);
  });

  test('before the copy the Library still lists the car documents', () {
    final st = store();
    expect(carReferenceDocs(st).map((x) => x.$2.id), ['d1', 'd2']);
    expect(libraryCount(st), 2);
  });

  test('library kinds and car kinds are kept as stored', () {
    expect(CarDoc('x', {'kind': 'Workshop manual'}).kind, 'Workshop manual');
    expect(LibraryItem('x', {'kind': 'Insurance'}).kind, 'Insurance');
    expect(LibraryItem('x', {'kind': 'Manual'}).kind, 'Manual');
  });
}
