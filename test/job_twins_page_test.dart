import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:carprojects/models.dart';
import 'package:carprojects/screens/job_twins.dart';
import 'package:carprojects/screens/jobs.dart';
import 'package:carprojects/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Db implements FirebaseFirestore {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  final car = Car('p', {'name': '997', 'currency': 'EUR'});
  Store store() {
    final st = Store('u', db: _Db());
    st.jobs['p'] = [
      Job('x46', {
        'tarih': '2026-09-08',
        'title': 'Cila ve Boya Koruma',
        'type': 'restoration',
        'src': 'xlsx',
        'lines': [
          {'item': 'AutoGlym Super Resin Polish'},
        ],
      }),
      Job('x42', {
        'tarih': '2026-09-07',
        'title': 'Tente Koruma',
        'type': 'restoration',
        'src': 'xlsx',
      }),
      Job('p3', {
        'tarih': '2026-09-07',
        'title': 'Autoglym Super Resin Polish applied',
        'type': 'restoration',
        'src': 'record',
        'from': 'ChatGPT',
      }),
    ];
    return st;
  }

  testWidgets('Work done shows the "listed twice" banner', (t) async {
    await t.pumpWidget(
      StoreScope(
        store: store(),
        child: MaterialApp(
          home: Scaffold(body: JobsTab(car: car)),
        ),
      ),
    );
    expect(t.takeException(), isNull);
    expect(find.text('1 job may be listed twice'), findsOneWidget);
  });

  testWidgets('Same job twice page shows the pair and a choice', (t) async {
    await t.pumpWidget(
      StoreScope(
        store: store(),
        child: MaterialApp(home: JobTwinsPage(car: car)),
      ),
    );
    expect(t.takeException(), isNull);
    expect(find.text('Pasted from ChatGPT'), findsOneWidget);
    expect(find.text('Autoglym Super Resin Polish applied'), findsOneWidget);
    // Two Excel candidates: a picker, Cila ve Boya Koruma first.
    expect(find.byType(DropdownButton<String>), findsOneWidget);
    expect(find.text('Merge'), findsOneWidget);
    expect(find.text('Not the same job'), findsOneWidget);
  });

  testWidgets('a job without costs offers Merge into another job', (t) async {
    final st = store();
    await t.pumpWidget(
      StoreScope(
        store: st,
        child: MaterialApp(
          home: JobEditor(car: car, job: st.jobsOf('p').last),
        ),
      ),
    );
    expect(t.takeException(), isNull);
    expect(find.byTooltip('Merge into another job'), findsOneWidget);
    await t.tap(find.byTooltip('Merge into another job'));
    await t.pumpAndSettle();
    expect(find.text('Merge into which job?'), findsOneWidget);
    expect(find.text('Cila ve Boya Koruma'), findsOneWidget);
  });

  testWidgets('an Excel job does not offer it', (t) async {
    final st = store();
    await t.pumpWidget(
      StoreScope(
        store: st,
        child: MaterialApp(
          home: JobEditor(car: car, job: st.jobsOf('p').first),
        ),
      ),
    );
    expect(find.byTooltip('Merge into another job'), findsNothing);
  });

  testWidgets('v0.29.5: long-press selects, tap adds, Merge and Delete', (
    t,
  ) async {
    await t.pumpWidget(
      StoreScope(
        store: store(),
        child: MaterialApp(
          home: Scaffold(body: JobsTab(car: car)),
        ),
      ),
    );
    await t.longPress(find.text('Autoglym Super Resin Polish applied'));
    await t.pump();
    expect(find.text('1 selected'), findsOneWidget);
    // The "listed twice" banner steps aside while selecting.
    expect(find.text('1 job may be listed twice'), findsNothing);
    await t.tap(find.text('Cila ve Boya Koruma'));
    await t.pump();
    expect(find.text('2 selected'), findsOneWidget);
    expect(find.text('Merge'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
    // You pick the job everything merges into; the one with costs is
    // suggested, and any of them can be picked.
    await t.tap(find.text('Merge'));
    await t.pumpAndSettle();
    expect(find.text('Merge everything into which job?'), findsOneWidget);
    expect(find.textContaining('suggested'), findsOneWidget);
    await t.tap(find.text('Autoglym Super Resin Polish applied').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Next'));
    await t.pumpAndSettle();
    expect(
      find.text('Merge 1 into “Autoglym Super Resin Polish applied”?'),
      findsOneWidget,
    );
    expect(find.textContaining('Their cost lines move'), findsOneWidget);
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    await t.tap(find.text('Tente Koruma'));
    await t.pump();
    // Delete asks first.
    await t.tap(find.text('Delete'));
    await t.pumpAndSettle();
    expect(find.text('Delete 3 jobs?'), findsOneWidget);
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(find.text('3 selected'), findsOneWidget);
    await t.tap(find.byTooltip('Cancel'));
    await t.pump();
    expect(find.textContaining('selected'), findsNothing);
  });
}
