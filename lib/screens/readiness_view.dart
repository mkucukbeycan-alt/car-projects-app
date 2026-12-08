// Readiness on screen (Stage 3): the label of a work item, derived on read
// from every car's work items (cross-car conflicts show at once, board
// doc 35), memoised by the identity of the lists it reads.
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../readiness.dart';
import '../store.dart';
import '../theme.dart';

List<Object> _claimsKey = const [];
Map<String, List<String>> _claims = const {};
List<Object> _itemsKey = const [];
Map<String, Item> _items = const {};
Map<String, ShelfItem> _shelf = const {};

/// [needClaims] over all cars, recomputed only when a car's list changes.
Map<String, List<String>> claimsOf(Store st) {
  final key = <Object>[for (final c in st.cars) st.wishOf(c.id)];
  if (key.length != _claimsKey.length ||
      [for (var k = 0; k < key.length; k++) identical(key[k], _claimsKey[k])]
          .contains(false)) {
    _claimsKey = key;
    _claims = needClaims({for (final c in st.cars) c.id: st.wishOf(c.id)});
  }
  return _claims;
}

void _inventory(Store st) {
  final key = <Object>[st.items, st.shelf];
  if (_itemsKey.length == 2 &&
      identical(key[0], _itemsKey[0]) &&
      identical(key[1], _itemsKey[1])) {
    return;
  }
  _itemsKey = key;
  _items = {for (final i in st.items) i.id: i};
  _shelf = {for (final x in st.shelf) x.id: x};
}

/// The readiness of [w] on [car], as the lists show it.
Readiness readinessFor(Store st, String car, WishItem w) {
  _inventory(st);
  return readinessOf(
    w,
    wishes: st.wishOf(car),
    notes: st.notesOf(car),
    items: _items,
    claims: claimsOf(st),
    shelf: _shelf,
  );
}

/// The inventory by id (memoised), for need states.
Map<String, Item> itemsById(Store st) {
  _inventory(st);
  return _items;
}

Map<String, ShelfItem> shelfById(Store st) {
  _inventory(st);
  return _shelf;
}

Color readyColor(ReadyLabel l) => switch (l) {
  ReadyLabel.ready => PL.green,
  ReadyLabel.noBlockers => PL.green,
  ReadyLabel.parts => PL.orange,
  ReadyLabel.prerequisite || ReadyLabel.investigation => PL.yellow,
  _ => PL.muted,
};

/// One short line: "Awaiting parts · Strut mount: ordered".
String readyText(Readiness r) =>
    [r.label.label, if (r.reasons.isNotEmpty) r.reasons.first].join(' · ');

/// The readiness line under a work item's title; nothing for an item that
/// is not active or has nothing recorded.
Widget? readinessLine(Store st, String car, WishItem w) {
  if (!w.active) return null;
  final r = readinessFor(st, car, w);
  if (r.label == ReadyLabel.notAssessed && r.stale.isEmpty) return null;
  return Text(
    readyText(r),
    style: TextStyle(color: readyColor(r.label), fontSize: 12),
    overflow: TextOverflow.ellipsis,
  );
}
