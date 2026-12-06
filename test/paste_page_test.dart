import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:carprojects/models.dart';
import 'package:carprojects/screens/cost_editor.dart';
import 'package:carprojects/screens/notebook.dart';
import 'package:carprojects/screens/plan_page.dart';
import 'package:carprojects/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Db implements FirebaseFirestore {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  testWidgets('paste a record page opens and reads a paste', (t) async {
    final st = Store('u', db: _Db());
    final car = Car('c1', {'name': '997', 'currency': 'EUR'});
    await t.pumpWidget(
      StoreScope(
        store: st,
        child: MaterialApp(home: PasteRecordPage(car: car)),
      ),
    );
    expect(t.takeException(), isNull);
    expect(find.text('Paste here'), findsOneWidget);
    await t.enterText(
      find.byType(TextField),
      '2. Decisions\nDate\tDecision\tWhy\tAlternatives rejected\n'
      '2026-09-01\tKeep 5 mm spacers. Confirmed.\tOffsets\tThicker',
    );
    await t.pump();
    expect(t.takeException(), isNull);
    expect(find.textContaining('Notebook: 1 new'), findsOneWidget);
  });

  testWidgets('new notebook, wishlist and budget screens open', (t) async {
    final st = Store('u', db: _Db());
    final car = Car('c1', {'name': '997', 'currency': 'EUR'});
    st.notes['c1'] = [
      NoteEntry('n1', {'kind': 'Question', 'title': 'Q', 'status': 'Open'}),
      NoteEntry('n2', {'kind': 'Decision', 'title': 'D', 'tarih': '2026-09'}),
    ];
    st.wish['c1'] = [
      WishItem('w1', {'title': 'Battery drain', 'must': true}),
    ];
    final b = Budget('b1', {
      'item': 'Paint',
      'tutar': 250000,
      'pb': 'TL',
      'agreed': true,
      'who': 'BRC',
      'steps': [
        {'name': 'Primer', 'tutar': 100000, 'done': true},
      ],
    });
    st.budgets['c1'] = [b];
    st.maint['c1'] = [
      MaintItem('m1', {
        'item': 'Oil',
        'every': 'Yılda 1',
        'years': 1,
        'done': ['2024-06-01'],
      }),
      MaintItem('m2', {'item': 'AOS', 'years': 8}),
    ];
    for (final page in <Widget>[
      Scaffold(body: NotebookTab(car: car)),
      Scaffold(body: WishTab(car: car)),
      Scaffold(body: PlanTab(car: car)),
      NoteEditor(car: car),
      NoteEditor(car: car, note: st.notesOf('c1').first),
      WishEditor(car: car),
      WishEditor(car: car, item: st.wishOf('c1').first),
      BudgetEditor(car: car, budget: b),
    ]) {
      await t.pumpWidget(
        StoreScope(
          store: st,
          child: MaterialApp(home: page),
        ),
      );
      expect(t.takeException(), isNull, reason: '${page.runtimeType}');
    }
  });
}
