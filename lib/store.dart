// Live copy of the garage. Firestore keeps an offline copy on the phone, so
// everything works without signal and syncs when back online.
//
// users/{uid}/garage/{carId}            the car
// users/{uid}/garage/{carId}/costs/*    what was spent
// users/{uid}/garage/{carId}/budget/*   what is planned (Bütçe)
// users/{uid}/garage/{carId}/maint/*    maintenance plan (Bakım_Planı)
// users/{uid}/garage/{carId}/jobs/*     jobs done (Yapılanlar)
// users/{uid}/garage/{carId}/build/*, photos/*  build sheet and photos
// users/{uid}/garage/{carId}/docs/*             papers: registration, insurance…
// users/{uid}/garage/{carId}/notes/*    notebook: decisions, diagnostics,
//                                       open questions
// users/{uid}/garage/{carId}/wish/*     wishlist and planned work
// users/{uid}/shelf/*, parts/*, gcosts/*  the garage: shelf, spare parts,
//                                       running costs; meta/garage settings
// users/{uid}/library/*                 manuals and parts catalogues
// users/{uid}/meta/kur                  exchange rates, shared with the
//                                       diecast app (same Firebase project)
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:garage_money/garage_money.dart';
import 'package:material_ui/material_ui.dart';

import 'car_files.dart';
import 'sync.dart';
import 'edit.dart';
import 'importer.dart';
import 'models.dart';
import 'packages.dart';
import 'changes.dart';
import 'build.dart' show forSaving;
import 'record.dart';
import 'reimport.dart';
import 'inventory.dart';
import 'integrity.dart'
    show
        DiecastCleanup,
        DocCopyPlan,
        KeyStep,
        MigrationLog,
        diecastCleanup,
        legacyDocPath,
        parseStepPath;

class Store extends ChangeNotifier {
  final String uid;
  final FirebaseFirestore db;
  Store(this.uid, {FirebaseFirestore? db})
    : db = db ?? FirebaseFirestore.instance;

  DocumentReference<Map<String, dynamic>> get root =>
      db.collection('users').doc(uid);
  CollectionReference<Map<String, dynamic>> get carsRef =>
      root.collection('garage');
  CollectionReference<Map<String, dynamic>> costsRef(String car) =>
      carsRef.doc(car).collection('costs');
  CollectionReference<Map<String, dynamic>> budgetRef(String car) =>
      carsRef.doc(car).collection('budget');
  CollectionReference<Map<String, dynamic>> maintRef(String car) =>
      carsRef.doc(car).collection('maint');
  CollectionReference<Map<String, dynamic>> jobsRef(String car) =>
      carsRef.doc(car).collection('jobs');
  CollectionReference<Map<String, dynamic>> buildRef(String car) =>
      carsRef.doc(car).collection('build');
  CollectionReference<Map<String, dynamic>> photosRef(String car) =>
      carsRef.doc(car).collection('photos');
  CollectionReference<Map<String, dynamic>> notesRef(String car) =>
      carsRef.doc(car).collection('notes');
  CollectionReference<Map<String, dynamic>> docsRef(String car) =>
      carsRef.doc(car).collection('docs');
  CollectionReference<Map<String, dynamic>> wishRef(String car) =>
      carsRef.doc(car).collection('wish');
  CollectionReference<Map<String, dynamic>> get shelfRef =>
      root.collection('shelf');
  CollectionReference<Map<String, dynamic>> get partsRef =>
      root.collection('parts');
  CollectionReference<Map<String, dynamic>> get gcostsRef =>
      root.collection('gcosts');
  CollectionReference<Map<String, dynamic>> get libraryRef =>
      root.collection('library');

  /// Physical parts (Phase 3). Its own collection: users/{uid}/items
  /// belongs to the diecast app, which shares this Firebase project.
  CollectionReference<Map<String, dynamic>> get itemsRef =>
      root.collection('inventory');

  /// The diecast app's models. Read only, by the cleanup check.
  CollectionReference<Map<String, dynamic>> get diecastRef =>
      root.collection('items');
  CollectionReference<Map<String, dynamic>> get migrationsRef =>
      root.collection('migrations');

  /// Generic writers for the simple lists (shelf, parts, garage costs,
  /// maintenance items, jobs).
  String saveDoc(
    CollectionReference<Map<String, dynamic>> col,
    Map<String, dynamic> data, {
    String? id,
  }) {
    final ref = id == null ? col.doc() : col.doc(id);
    ref.set(clean(data)).catchError(_onError);
    return ref.id;
  }

  void deleteDoc(CollectionReference<Map<String, dynamic>> col, String id) =>
      col.doc(id).delete().catchError(_onError);

  void saveGarageCurrency(String c) =>
      metaRef('garage')
          .set({'currency': c}, SetOptions(merge: true))
          .catchError(_onError);
  DocumentReference<Map<String, dynamic>> metaRef(String id) =>
      root.collection('meta').doc(id);

  List<Car> cars = [];
  final costs = <String, List<Cost>>{};
  final budgets = <String, List<Budget>>{};
  final maint = <String, List<MaintItem>>{};
  final jobs = <String, List<Job>>{};
  final build = <String, List<BuildItem>>{};
  final photos = <String, List<CarPhoto>>{};
  final notes = <String, List<NoteEntry>>{};
  final wish = <String, List<WishItem>>{};
  final docs = <String, List<CarDoc>>{};
  List<ShelfItem> shelf = [];
  List<LibraryItem> library = [];

  /// Library items linked to one car.
  List<LibraryItem> libraryOf(String car) =>
      library.where((l) => l.cars.contains(car)).toList();
  List<SparePart> parts = [];
  List<Item> items = []; // physical inventory (ADR-1)
  List<GarageCost> gcosts = [];
  String garageCurrency = 'USD';
  List<Rate> rates = [];
  bool carsLoaded = false;
  Object? error;

  final _subs = <StreamSubscription>[];
  final _carSubs = <String, List<StreamSubscription>>{};

  Money get money => Money(rates);

  Car? car(String id) {
    for (final c in cars) {
      if (c.id == id) return c;
    }
    return null;
  }

  List<Cost> costsOf(String car) => costs[car] ?? const [];
  List<Budget> budgetOf(String car) => budgets[car] ?? const [];
  List<MaintItem> maintOf(String car) => maint[car] ?? const [];
  List<Job> jobsOf(String car) => jobs[car] ?? const [];
  List<BuildItem> buildOf(String car) => build[car] ?? const [];
  List<CarPhoto> photosOf(String car) => photos[car] ?? const [];
  List<NoteEntry> notesOf(String car) => notes[car] ?? const [];
  List<WishItem> wishOf(String car) => wish[car] ?? const [];

  /// A car's documents (ADR-9): library items linked to it, then any of
  /// its own older documents not yet copied into the library.
  List<CarDoc> docsOf(String car) {
    final ids = {for (final l in library) l.id};
    return [
      for (final l in library)
        if (l.cars.contains(car)) CarDoc(l.id, l.data, fromLib: true),
      for (final d in docs[car] ?? const <CarDoc>[])
        if (!ids.contains(d.id)) d,
    ];
  }

  /// The car's own (pre-library) document records, copied or not.
  List<CarDoc> carDocsOf(String car) => docs[car] ?? const [];

  /// Every document once: library items plus car documents not copied.
  int get documentCount {
    final ids = {for (final l in library) l.id};
    return library.length +
        [
          for (final l in docs.values)
            for (final d in l)
              if (!ids.contains(d.id)) d,
        ].length;
  }

  List<CarPhoto> photosOfItem(String car, String item) =>
      photosOf(car).where((p) => p.items.contains(item)).toList();

  void start() {
    _subs.add(
      carsRef.snapshots().listen((q) {
        cars = q.docs.map((d) => Car(d.id, d.data())).toList()
          ..sort((a, b) => a.ord.compareTo(b.ord));
        _watchCars();
        carsLoaded = true;
        notifyListeners();
      }, onError: _onError),
    );
    _subs.add(
      libraryRef.snapshots().listen((q) {
        library = q.docs.map((d) => LibraryItem(d.id, d.data())).toList()
          ..sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
          );
        notifyListeners();
      }, onError: _onError),
    );
    _subs.add(
      shelfRef.snapshots().listen((q) {
        shelf = q.docs.map((d) => ShelfItem(d.id, d.data())).toList()
          ..sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
          );
        notifyListeners();
      }, onError: _onError),
    );
    _subs.add(
      partsRef.snapshots().listen((q) {
        parts = q.docs.map((d) => SparePart(d.id, d.data())).toList()
          ..sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
          );
        notifyListeners();
      }, onError: _onError),
    );
    _subs.add(
      itemsRef.snapshots().listen((q) {
        items = q.docs.map((d) => Item(d.id, d.data())).toList()
          ..sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
          );
        notifyListeners();
      }, onError: _onError),
    );
    _subs.add(
      gcostsRef.snapshots().listen((q) {
        gcosts = q.docs.map((d) => GarageCost(d.id, d.data())).toList()
          ..sort((a, b) => b.tarih.compareTo(a.tarih));
        notifyListeners();
      }, onError: _onError),
    );
    _subs.add(
      metaRef('garage').snapshots().listen((d) {
        garageCurrency = switch (d.data()?['currency']) {
          'EUR' => 'EUR',
          'TL' => 'TL',
          _ => 'USD',
        };
        notifyListeners();
      }, onError: _onError),
    );
    _subs.add(
      metaRef('kur').snapshots().listen((d) {
        final rows = (d.data()?['rows'] as List?) ?? const [];
        rates = [
          for (final r in rows)
            if (r is Map && r['u'] is num && r['e'] is num)
              Rate(
                '${r['d']}',
                (r['u'] as num).toDouble(),
                (r['e'] as num).toDouble(),
              ),
        ]..sort((a, b) => a.date.compareTo(b.date));
        notifyListeners();
      }, onError: _onError),
    );
  }

  /// One listener pair per car; there are only a handful of cars.
  void _watchCars() {
    final ids = cars.map((c) => c.id).toSet();
    for (final gone in _carSubs.keys.where((k) => !ids.contains(k)).toList()) {
      for (final s in _carSubs.remove(gone)!) {
        s.cancel();
      }
      costs.remove(gone);
      budgets.remove(gone);
      maint.remove(gone);
      jobs.remove(gone);
      build.remove(gone);
      photos.remove(gone);
      notes.remove(gone);
      wish.remove(gone);
      docs.remove(gone);
    }
    for (final id in ids.where((k) => !_carSubs.containsKey(k))) {
      _carSubs[id] = [
        costsRef(id).snapshots().listen((q) {
          costs[id] = q.docs.map((d) => Cost(d.id, d.data())).toList()
            ..sort((a, b) => b.tarih.compareTo(a.tarih));
          notifyListeners();
        }, onError: _onError),
        budgetRef(id).snapshots().listen((q) {
          budgets[id] = q.docs.map((d) => Budget(d.id, d.data())).toList()
            ..sort((a, b) => (a.no ?? 1 << 30).compareTo(b.no ?? 1 << 30));
          notifyListeners();
        }, onError: _onError),
        maintRef(id).snapshots().listen((q) {
          maint[id] = q.docs.map((d) => MaintItem(d.id, d.data())).toList()
            ..sort((a, b) => a.ord.compareTo(b.ord));
          notifyListeners();
        }, onError: _onError),
        jobsRef(id).snapshots().listen((q) {
          jobs[id] = q.docs.map((d) => Job(d.id, d.data())).toList()
            ..sort((a, b) => b.tarih.compareTo(a.tarih));
          notifyListeners();
        }, onError: _onError),
        buildRef(id).snapshots().listen((q) {
          build[id] = q.docs.map((d) => BuildItem(d.id, d.data())).toList()
            ..sort((a, b) => a.ord.compareTo(b.ord));
          notifyListeners();
        }, onError: _onError),
        photosRef(id).snapshots().listen((q) {
          photos[id] = q.docs.map((d) => CarPhoto(d.id, d.data())).toList()
            ..sort((a, b) => b.tarih.compareTo(a.tarih));
          notifyListeners();
        }, onError: _onError),
        notesRef(id).snapshots().listen((q) {
          notes[id] = q.docs.map((d) => NoteEntry(d.id, d.data())).toList()
            ..sort((a, b) => b.tarih.compareTo(a.tarih));
          notifyListeners();
        }, onError: _onError),
        wishRef(id).snapshots().listen((q) {
          wish[id] = q.docs.map((d) => WishItem(d.id, d.data())).toList()
            ..sort((a, b) => a.ord.compareTo(b.ord));
          notifyListeners();
        }, onError: _onError),
        docsRef(id).snapshots().listen((q) {
          docs[id] = q.docs.map((d) => CarDoc(d.id, d.data())).toList()
            ..sort((a, b) => b.tarih.compareTo(a.tarih));
          notifyListeners();
        }, onError: _onError),
      ];
    }
  }

  /// Reports a save the server rejected, through [error] (audit RSK-02).
  void reportSyncError(String what, Object e) => _onError(SyncError(what, e));

  void _onError(Object e) {
    error = e;
    notifyListeners();
  }

  // ---------------- editing ----------------
  // Writes are not awaited by the screens: Firestore applies them to the
  // offline copy at once and syncs when there is signal.

  /// A fresh id for a car not saved yet (its photo is uploaded under it).
  String newCarId() => carsRef.doc().id;

  String saveCar(Map<String, dynamic> data, {String? id, bool isNew = false}) {
    final ref = id == null ? carsRef.doc() : carsRef.doc(id);
    final old = id == null || isNew ? null : car(id);
    if (old != null) {
      for (final t in carChanges(old, data)) {
        logChange(old.id, t, group: 'Car');
      }
    }
    if (id == null || isNew) {
      data['ord'] = cars.fold<num>(0, (m, c) => c.ord > m ? c.ord : m) + 1;
      ref.set(clean(data)).catchError(_onError);
    } else {
      // Merge, so fields this form does not show (projects, import info)
      // stay; emptied fields are removed.
      ref
          .set({
            for (final e in data.entries)
              e.key:
                  e.value == null ||
                      (e.value is String && e.value.trim().isEmpty)
                  ? FieldValue.delete()
                  : e.value is String
                  ? e.value.trim()
                  : e.value,
          }, SetOptions(merge: true))
          .catchError(_onError);
    }
    return ref.id;
  }

  // ---------------- automatic history ----------------
  // Every change to what is on a car is written to its notebook as a
  // dated "Change" entry, so the history keeps itself.

  void logChange(String car, String title, {String group = ''}) =>
      saveDoc(notesRef(car), {
        'kind': 'Change',
        'tarih': todayStr(),
        'title': title,
        'group': group,
        'confidence': 'Confirmed',
        'status': 'Settled',
        'from': 'app',
        'src': 'auto',
      });

  BuildItem? _buildItem(String car, String? id) {
    if (id == null) return null;
    for (final b in buildOf(car)) {
      if (b.id == id) return b;
    }
    return null;
  }

  /// Saves a build sheet item and logs what changed.
  String saveBuild(String car, Map<String, dynamic> data, {String? id}) {
    final t = buildChange(_buildItem(car, id), data);
    final nid = saveDoc(buildRef(car), data, id: id);
    if (t != null) logChange(car, t, group: '${data['unit'] ?? ''}');
    return nid;
  }

  /// Audit ARC-02: the old part goes off the car and the new one is fitted
  /// in one batch, so neither is saved without the other. The change log
  /// is written only once the batch has not failed. Returns the new id.
  String replaceBuild(
    String car,
    BuildItem old,
    Map<String, dynamic> oldData,
    Map<String, dynamic> newData,
  ) {
    final ref = buildRef(car).doc();
    _commit([
      (b) => b.set(buildRef(car).doc(old.id), clean(oldData)),
      (b) => b.set(ref, clean(newData)),
    ], what: 'Replacing ${old.name}').then((s) {
      if (s == SyncState.failed) return;
      final fate = '${oldData['fate'] ?? ''}';
      logChange(
        car,
        'Replaced ${old.name}: the old one is off the car'
        '${fate.isEmpty ? '' : ' ($fate)'}, '
        '${newData['name']} fitted'
        '${'${newData['fittedOn'] ?? ''}'.isEmpty ? '' : ' (${newData['fittedOn']})'}',
        group: old.unit,
      );
    });
    return ref.id;
  }

  void deleteBuild(String car, BuildItem b) {
    deleteDoc(buildRef(car), b.id);
    logChange(car, 'Removed ${b.name} from the build sheet', group: b.unit);
  }

  /// Saves a wishlist item and logs a new item or a change of status.
  String saveWish(String car, Map<String, dynamic> data, {String? id}) {
    WishItem? old;
    for (final w in wishOf(car)) {
      if (w.id == id) old = w;
    }
    final nid = saveDoc(wishRef(car), data, id: id);
    final st = '${data['status'] ?? 'Open'}';
    if (old == null) {
      logChange(car, 'Wishlist: added ${data['title']}', group: 'Wishlist');
    } else if (old.status != st) {
      logChange(car, 'Wishlist: ${data['title']} → $st', group: 'Wishlist');
    }
    return nid;
  }

  /// Points planned-work item [w] at budget line [b], keeping every other
  /// field of the stored item.
  void linkWishBudget(String car, WishItem w, Budget b) {
    saveDoc(wishRef(car), {...w.data, 'budget': b.id}, id: w.id);
    logChange(
      car,
      'Wishlist: ${w.title} linked to budget line ${b.item}',
      group: 'Wishlist',
    );
  }

  /// Deletes one wishlist item (the owner confirmed it) and logs it.
  void deleteWish(String car, WishItem w) {
    deleteDoc(wishRef(car), w.id);
    logChange(car, 'Wishlist: deleted ${w.title}', group: 'Wishlist');
  }

  // ---------------- maintenance review (ADR-5, ADR-8, Phase 5) ----------------

  /// Records wishlist item [w] as Work done: a new job linked to [maint],
  /// and the wish set Done with a link to it. One batch.
  Future<SyncState> wishToWork(
    String car,
    WishItem w, {
    required String date,
    int? km,
    List<String> maint = const [],
  }) {
    final job = jobsRef(car).doc();
    final s = _commit([
      (b) => b.set(job, {
        'tarih': date,
        'title': w.title,
        'type': CostType.maintenance.key,
        'lines': const [],
        'maint': maint,
        'km': ?km,
        'note': [
          'From the wishlist${w.from.isEmpty ? '' : ' (${w.from})'}.',
          if (w.why.isNotEmpty) w.why,
          if (w.note.isNotEmpty) w.note,
        ].join(' '),
        'src': 'review',
        'wish': w.id,
        'ord': DateTime.now().millisecondsSinceEpoch,
      }),
      (b) =>
          b.update(wishRef(car).doc(w.id), {'status': 'Done', 'job': job.id}),
    ], what: 'Recording ${w.title}');
    logChange(
      car,
      'Wishlist: ${w.title} → Work done (${date.isEmpty ? 'date not known' : date})',
      group: 'Wishlist',
    );
    return s;
  }

  /// Keeps [w] in the wishlist as it is; it leaves the review list.
  void keepWish(String car, WishItem w) =>
      wishRef(car).doc(w.id).update({'reviewed': true}).catchError(_onError);

  /// Turns legacy done entry [entry] of [m] into Work done: links it to
  /// [link] when given, otherwise makes a new record. The entry is kept in
  /// `doneMoved` ("entry→jobId") so it can be undone. One batch.
  Future<SyncState> moveDone(
    String car,
    MaintItem m,
    String entry, {
    Job? link,
  }) {
    final date = entry.split('|').first;
    final km = entry.contains('|') ? int.tryParse(entry.split('|')[1]) : null;
    final job = link == null ? jobsRef(car).doc() : jobsRef(car).doc(link.id);
    final s = _commit([
      if (link == null)
        (b) => b.set(job, {
          'tarih': date,
          'title': m.item,
          'type': CostType.maintenance.key,
          'lines': const [],
          'maint': [m.id],
          'km': ?km,
          'note': m.src == 'xlsx'
              ? 'From the maintenance plan (ticked in Bakım_Planı).'
              : 'From the maintenance plan.',
          'src': 'migrated',
          'ord': DateTime.now().millisecondsSinceEpoch,
        })
      else
        (b) => b.update(job, {
          'maint': FieldValue.arrayUnion([m.id]),
          if (link.km == null && km != null) 'km': km,
        }),
      (b) => b.update(maintRef(car).doc(m.id), {
        'done': FieldValue.arrayRemove([entry]),
        'doneMoved': FieldValue.arrayUnion(['$entry→${job.id}']),
      }),
    ], what: 'Moving ${m.item}');
    logChange(
      car,
      'Maintenance: ${m.item} $date → Work done'
      '${link == null ? '' : ' (linked to ${link.title})'}',
      group: m.group.isEmpty ? 'Maintenance' : m.group,
    );
    return s;
  }

  /// Takes back [moved] ("entry→jobId") of [m]: the entry returns, and the
  /// Work done record made for it is deleted (a linked one only loses the
  /// link).
  Future<SyncState> undoMoveDone(String car, MaintItem m, String moved) {
    final i = moved.lastIndexOf('→');
    final entry = moved.substring(0, i), jobId = moved.substring(i + 1);
    final j = jobsOf(car).where((x) => x.id == jobId).firstOrNull;
    final made = j != null && j.src == 'migrated' && j.lines.isEmpty;
    final s = _commit([
      if (made)
        (b) => b.delete(jobsRef(car).doc(jobId))
      else if (j != null)
        (b) => b.update(jobsRef(car).doc(jobId), {
          'maint': FieldValue.arrayRemove([m.id]),
        }),
      (b) => b.update(maintRef(car).doc(m.id), {
        'done': FieldValue.arrayUnion([entry]),
        'doneMoved': FieldValue.arrayRemove([moved]),
      }),
    ], what: 'Undo ${m.item}');
    logChange(
      car,
      'Maintenance: ${m.item} ${entry.split('|').first} back as an older entry',
      group: m.group.isEmpty ? 'Maintenance' : m.group,
    );
    return s;
  }

  // ---------------- work packages and duplicate review (ADR-10) ----------------

  /// Combines [drop] into [keep] under [title]; one batch. See combineData.
  Future<SyncState> combineWishes(
    String car,
    WishItem keep,
    WishItem drop, {
    required String title,
  }) {
    final (k, d) = combineData(keep, drop, title: title, today: todayStr());
    final s = _commit([
      (b) => b.set(wishRef(car).doc(keep.id), clean(k)),
      (b) => b.set(wishRef(car).doc(drop.id), clean(d)),
    ], what: 'Combining ${drop.title} into $title');
    logChange(
      car,
      'Wishlist: ${drop.title} combined into $title',
      group: 'Wishlist',
    );
    return s;
  }

  /// Undoes a combine: both items as they were before it. One batch.
  Future<SyncState>? undoCombine(String car, WishItem drop) {
    final r = uncombineData(drop);
    if (r == null) return null;
    final (k, d) = r;
    final s = _commit([
      (b) => b.set(wishRef(car).doc(drop.mergedInto), clean(k)),
      (b) => b.set(wishRef(car).doc(drop.id), clean(d)),
    ], what: 'Undoing the combine of ${drop.title}');
    logChange(
      car,
      'Wishlist: combine of ${drop.title} undone',
      group: 'Wishlist',
    );
    return s;
  }

  /// Puts [w] into package [parent] ('' takes it out).
  void setWishParent(
    String car,
    WishItem w,
    String parent, {
    String name = '',
  }) {
    wishRef(car).doc(w.id).update({'parent': parent}).catchError(_onError);
    logChange(
      car,
      parent.isEmpty
          ? 'Wishlist: ${w.title} taken out of its package'
          : 'Wishlist: ${w.title} is now part of $name',
      group: 'Wishlist',
    );
  }

  /// The owner reviewed [a] and [b] as different work.
  Future<SyncState> keepBothWishes(String car, WishItem a, WishItem b) {
    final s = _commit([
      (x) => x.update(wishRef(car).doc(a.id), {
        'distinct': FieldValue.arrayUnion([b.id]),
      }),
      (x) => x.update(wishRef(car).doc(b.id), {
        'distinct': FieldValue.arrayUnion([a.id]),
      }),
    ], what: 'Keeping ${a.title} and ${b.title}');
    logChange(
      car,
      'Wishlist: ${a.title} and ${b.title} kept as different work',
      group: 'Wishlist',
    );
    return s;
  }

  /// Starts a restoration project (ADR-11): one package marked as a
  /// project, with [milestones] (title, days) as its tasks. One batch.
  Future<SyncState> startProject(
    String car,
    String name,
    List<(String, double?)> milestones,
  ) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final p = wishRef(car).doc();
    final s = _commit([
      (b) => b.set(p, {
        'title': name,
        'must': true,
        'status': 'In progress',
        'project': true,
        'from': 'Project',
        'ord': now,
      }),
      for (var i = 0; i < milestones.length; i++)
        (b) => b.set(wishRef(car).doc(), {
          'title': milestones[i].$1,
          'must': true,
          'status': 'Planned',
          'parent': p.id,
          'effort': ?milestones[i].$2,
          'from': 'Project',
          'ord': now + i + 1,
        }),
    ], what: 'Starting $name');
    logChange(
      car,
      'Wishlist: restoration project $name started with '
      '${milestones.length} milestones',
      group: 'Wishlist',
    );
    return s;
  }

  void setWishStatus(String car, WishItem w, String status) {
    wishRef(car).doc(w.id).update({'status': status}).catchError(_onError);
    if (w.status != status) {
      logChange(car, 'Wishlist: ${w.title} → $status', group: 'Wishlist');
    }
  }

  /// Saves a spare part; a part kept for a car logs its moves on that car.
  String savePart(Map<String, dynamic> data, {String? id}) {
    SparePart? old;
    for (final p in parts) {
      if (p.id == id) old = p;
    }
    final nid = saveDoc(partsRef, data, id: id);
    final car = '${data['carId'] ?? ''}';
    final st = '${data['status'] ?? ''}';
    if (car.isNotEmpty && this.car(car) != null) {
      if (old == null) {
        logChange(car, 'Spare part: ${data['name']} ($st)', group: 'Spares');
      } else {
        final no = '${data['partNo'] ?? ''}'.trim();
        final d = [
          if (old.status != st) '${old.status} → $st',
          if (old.carId != car) 'now kept for this car',
          if (old.partNo != no)
            'part number ${old.partNo.isEmpty ? '—' : old.partNo} → ${no.isEmpty ? '—' : no}',
        ];
        if (d.isNotEmpty) {
          logChange(
            car,
            'Spare part: ${data['name']}: ${d.join('; ')}',
            group: 'Spares',
          );
        }
      }
    }
    return nid;
  }

  /// Deletes the car, every record under it and the files it owns
  /// (audit DEF-01 / RSK-04).
  ///
  /// Records are read from Firestore itself (server, or this device's copy
  /// when offline), not only from what is loaded on screen. Records go
  /// first; if that fails nothing else is touched, so the car stays whole.
  /// Files are removed afterwards, best effort: those that cannot be
  /// removed are listed in the outcome and [cleanupCarFiles] retries them.
  /// Library files, spare parts and the garage shelf are shared and stay.
  Future<DeleteOutcome> deleteCar(String id, {FileStore? files}) async {
    final fs = files ?? FirebaseFileStore();
    final cols = [
      costsRef(id),
      budgetRef(id),
      maintRef(id),
      jobsRef(id),
      buildRef(id),
      photosRef(id),
      notesRef(id),
      wishRef(id),
      docsRef(id),
    ];
    final refs = <String, DocumentReference<Map<String, dynamic>>>{};
    final urls = <String>{};
    void urlsOf(Map<String, dynamic>? m) {
      if (m == null) return;
      for (final k in ['photo', 'thumb', 'bay', 'url']) {
        if (m[k] is String) urls.add(m[k] as String);
      }
      if (m['specSheets'] is List) {
        for (final x in m['specSheets'] as List) {
          if (x is Map) urlsOf(x.cast<String, dynamic>());
        }
      }
    }

    try {
      final carDoc = await carsRef.doc(id).get();
      urlsOf(carDoc.data());
      for (final col in cols) {
        final q = await col.get();
        for (final d in q.docs) {
          refs[d.reference.path] = d.reference;
          urlsOf(d.data());
        }
      }
    } catch (e) {
      _onError(e);
      return DeleteOutcome(SyncState.failed, error: e);
    }
    final c = car(id);
    if (c != null) {
      urls.addAll([c.photo, c.thumb, c.bay]);
      for (final sh in c.specSheets) {
        urls.addAll([sh.url, sh.thumb]);
      }
    }
    // Also what is loaded on screen, in case it is not in the local copy yet.
    for (final r in [
      for (final x in costsOf(id)) costsRef(id).doc(x.id),
      for (final x in budgetOf(id)) budgetRef(id).doc(x.id),
      for (final x in maintOf(id)) maintRef(id).doc(x.id),
      for (final x in jobsOf(id)) jobsRef(id).doc(x.id),
      for (final x in buildOf(id)) buildRef(id).doc(x.id),
      for (final x in photosOf(id)) photosRef(id).doc(x.id),
      for (final x in notesOf(id)) notesRef(id).doc(x.id),
      for (final x in wishOf(id)) wishRef(id).doc(x.id),
      for (final x in carDocsOf(id)) docsRef(id).doc(x.id),
    ]) {
      refs[r.path] = r;
    }
    for (final x in photosOf(id)) {
      urls.addAll([x.url, x.thumb]);
    }
    for (final x in carDocsOf(id)) {
      urls.addAll([x.url, x.thumb]);
    }
    final state = await _commit([
      for (final r in refs.values) (b) => b.delete(r),
      // Library documents stay; they only lose the link to this car (a
      // document linked to no car is a general one).
      for (final l in library)
        if (l.cars.contains(id))
          (b) => b.update(libraryRef.doc(l.id), {
            'cars': FieldValue.arrayRemove([id]),
          }),
      (b) => b.delete(carsRef.doc(id)),
    ], what: 'Deleting the car');
    if (state == SyncState.failed) {
      return DeleteOutcome(state, error: error);
    }
    final referenced = [for (final u in urls) ?fs.pathOf(u)];
    final (removed, left) = await cleanupCarFiles(
      id,
      files: fs,
      referenced: referenced,
    );
    return DeleteOutcome(
      state,
      recordCount: refs.length + 1,
      filesRemoved: removed,
      filesLeft: left,
    );
  }

  /// Removes the files in a deleted car's storage folder that no other
  /// record uses. Returns how many were removed and which are left.
  Future<(int, List<String>)> cleanupCarFiles(
    String id, {
    FileStore? files,
    List<String> referenced = const [],
  }) async {
    final fs = files ?? FirebaseFileStore();
    return removeCarFiles(
      fs,
      folder: carFolder(uid, id),
      referenced: referenced,
      usedElsewhere: _filesInUse(fs, except: id),
    );
  }

  /// Storage paths used by every record loaded, other than car [except].
  Set<String> _filesInUse(FileStore fs, {required String except}) {
    final urls = <String>[
      for (final c in cars)
        if (c.id != except) ...[
          c.photo,
          c.thumb,
          c.bay,
          for (final sh in c.specSheets) ...[sh.url, sh.thumb],
        ],
      for (final e in photos.entries)
        if (e.key != except)
          for (final x in e.value) ...[x.url, x.thumb],
      for (final e in docs.entries)
        if (e.key != except)
          for (final x in e.value) ...[x.url, x.thumb],
      for (final l in library) ...[l.url, l.thumb],
    ];
    return {for (final u in urls) ?fs.pathOf(u)};
  }

  String saveCost(String car, Map<String, dynamic> data, {String? id}) {
    final ref = id == null ? costsRef(car).doc() : costsRef(car).doc(id);
    final old = costsOf(car).where((c) => c.id == id).firstOrNull;
    ref.set(clean(carryOver(old?.data, data))).catchError(_onError);
    return ref.id;
  }

  /// Points a cost at a budget line ('' to unlink), keeping the rest.
  void linkCost(String car, String costId, String budget) =>
      costsRef(car)
          .doc(costId)
          .update({'budget': budget.isEmpty ? FieldValue.delete() : budget})
          .catchError(_onError);

  void deleteCost(String car, String id) =>
      costsRef(car).doc(id).delete().catchError(_onError);

  String saveBudget(String car, Map<String, dynamic> data, {String? id}) {
    final ref = id == null ? budgetRef(car).doc() : budgetRef(car).doc(id);
    final old = budgetOf(car).where((b) => b.id == id).firstOrNull;
    ref.set(clean(carryOver(old?.data, data))).catchError(_onError);
    return ref.id;
  }

  void deleteBudget(String car, String id) =>
      budgetRef(car).doc(id).delete().catchError(_onError);

  void saveRates(List<Rate> list) {
    final rows = [
      for (final r in list..sort((a, b) => a.date.compareTo(b.date)))
        {'d': r.date, 'u': r.usd, 'e': r.eur},
    ];
    metaRef('kur').set({'rows': rows}).catchError(_onError);
  }

  /// Rates from [got] for days not saved yet. Never changes a saved day.
  int addMissingRates(List<Rate> got) {
    final have = {for (final r in rates) r.date: r};
    var n = 0;
    for (final r in got) {
      if (have.containsKey(r.date)) continue;
      have[r.date] = r;
      n++;
    }
    if (n > 0) saveRates(have.values.toList());
    return n;
  }

  /// How an Excel import would change [carId] (a new car when null): a
  /// reviewed three-way merge, see reimport.dart. Writes nothing.
  ReimportPlan planImport(ImportPlan p, String? carId) {
    List<AppRecord> recs(Iterable<(String, Map<String, dynamic>)> l) => [
      for (final (id, d) in l) AppRecord(id, d),
    ];
    final id = carId ?? '';
    return planReimport(
      budgets: p.budgets,
      costs: p.costs,
      maint: p.maint,
      jobs: p.jobs,
      appBudgets: recs([for (final x in budgetOf(id)) (x.id, x.data)]),
      appCosts: recs([for (final x in costsOf(id)) (x.id, x.data)]),
      appMaint: recs([for (final x in maintOf(id)) (x.id, x.data)]),
      appJobs: recs([for (final x in jobsOf(id)) (x.id, x.data)]),
      newId: () => carsRef.doc().id,
    );
  }

  /// Records of [carId] that something links to; they are never offered
  /// for deletion.
  Set<String> linkedRecords(String carId) => linkedIds(
    costs: [for (final c in costsOf(carId)) c.data],
    jobs: [for (final j in jobsOf(carId)) j.data],
    wishes: [
      for (final w in wishOf(carId)) {'budget': w.budget},
    ],
  );

  /// Writes an Excel import into [carId], or into a new car when null, as
  /// [plan] and your [choices] say (audit RSK-01, ADR-2/3). Only the
  /// sheet's own fields are written; links, deals and notes set in the app
  /// stay. Nothing is deleted unless you chose it in the preview.
  Future<ImportOutcome> applyImport(
    ImportPlan p,
    ReimportPlan plan,
    ReimportChoices choices, {
    String? carId,
    String newName = '',
    String currency = 'USD',
  }) async {
    final id = carId ?? carsRef.doc().id;
    final old = car(id);
    final (writes, deletes) = reimportWrites(
      plan,
      choices,
      newId: () => carsRef.doc().id,
    );
    final linked = linkedRecords(id);
    CollectionReference<Map<String, dynamic>> col(XlKind k) => switch (k) {
      XlKind.cost => costsRef(id),
      XlKind.budget => budgetRef(id),
      XlKind.maint => maintRef(id),
      XlKind.job => jobsRef(id),
    };
    final del = [
      for (final d in deletes)
        if (!linked.contains(d.$2)) d,
    ];
    final ops = <void Function(WriteBatch)>[
      (b) => b.set(carsRef.doc(id), {
        if (old == null) ...{
          'name': newName,
          'currency': currency,
          'status': CarStatus.garage.key,
          'ord': cars.fold<num>(0, (m, c) => c.ord > m ? c.ord : m) + 1,
        },
        'faiz': ?p.faiz,
        'margin': ?p.margin,
        'stopaj': p.stopaj,
        'projects': {...?old?.projects, ...p.projects}.toList(),
        'importFile': p.fileName,
        'importedAt': todayStr(),
      }, SetOptions(merge: true)),
      for (final w in writes)
        (b) => b.set(col(w.kind).doc(w.docId), {
          ...clean(w.data),
          'xl': w.data['xl'], // nulls kept: "Excel had no value"
          for (final f in w.clear) f: FieldValue.delete(),
        }, SetOptions(merge: true)),
      for (final (k, d) in del) (b) => b.delete(col(k).doc(d)),
    ];
    final state = await _commit(ops, what: 'Excel import');
    final rates = state == SyncState.failed ? 0 : addMissingRates(p.rates);
    if (state != SyncState.failed && old != null) {
      final added = plan.withStatus(RowStatus.added).length;
      final changed = writes.length - added;
      logChange(
        id,
        'Excel import from ${p.fileName}: $added added, $changed checked or '
        'updated${del.isEmpty ? '' : ', ${del.length} deleted (your choice)'}',
      );
    }
    return ImportOutcome(id, p.costs.length, del.length, rates, state);
  }

  CollectionReference<Map<String, dynamic>> _xlRef(String car, XlKind k) =>
      switch (k) {
        XlKind.cost => costsRef(car),
        XlKind.budget => budgetRef(car),
        XlKind.maint => maintRef(car),
        XlKind.job => jobsRef(car),
      };

  /// Migrations run so far, newest first (read once, not watched).
  Future<List<MigrationLog>> migrations() async {
    final q = await migrationsRef.get();
    return [for (final d in q.docs) MigrationLog(d.id, d.data())]
      ..sort((a, b) => b.at.compareTo(a.at));
  }

  /// Writes `srcKey` and `fp` on the records in [steps] (two new fields;
  /// nothing else changes, no id changes). The run is logged first under
  /// migrations/, with every record it touches, so it can be undone.
  Future<SyncState> runSourceKeys(List<KeyStep> steps, int skipped) async {
    final log = migrationsRef.doc();
    final at = DateTime.now().toIso8601String();
    final logged = await _commit([
      (b) => b.set(log, {
        'kind': 'source-keys',
        'at': at,
        'status': 'running',
        'paths': [for (final s in steps) s.path],
        'skipped': skipped,
      }),
    ], what: 'Migration log');
    if (logged == SyncState.failed) return logged;
    final state = await _commit([
      for (final s in steps)
        (b) => b.update(_xlRef(s.carId, s.kind).doc(s.docId), {
          'srcKey': s.srcKey,
          'fp': s.fp,
        }),
    ], what: 'Source keys');
    if (state != SyncState.failed) {
      log.update({'status': 'done'}).catchError(_onError);
      final perCar = <String, int>{};
      for (final s in steps) {
        perCar[s.carId] = (perCar[s.carId] ?? 0) + 1;
      }
      for (final MapEntry(key: car, value: n) in perCar.entries) {
        logChange(
          car,
          'Data check: source keys added to $n imported records '
          '(Excel re-import protection)',
        );
      }
    }
    return state;
  }

  /// Takes back what [m] wrote: removes `srcKey` and `fp` from its records.
  Future<SyncState> undoSourceKeys(MigrationLog m) async {
    final ops = <void Function(WriteBatch)>[];
    for (final p in m.paths) {
      final s = parseStepPath(p);
      if (s == null) continue;
      final (car, k, id) = s;
      ops.add(
        (b) => b.update(_xlRef(car, k).doc(id), {
          'srcKey': FieldValue.delete(),
          'fp': FieldValue.delete(),
        }),
      );
    }
    final state = await _commit(ops, what: 'Undo source keys');
    if (state != SyncState.failed) {
      migrationsRef.doc(m.id).update({'status': 'undone'}).catchError(_onError);
    }
    return state;
  }

  // ---------------- physical inventory (ADR-1, Phase 3) ----------------

  Item? item(String id) => items.where((i) => i.id == id).firstOrNull;

  /// Items for [car] (its spares and what is fitted to it).
  List<Item> itemsOf(String car) => items.where((i) => i.carId == car).toList();

  /// Saves an item; a change of state, car or place is logged on the car.
  String saveItem(Map<String, dynamic> data, {String? id}) {
    final old = id == null ? null : item(id);
    final nid = saveDoc(itemsRef, data, id: id);
    final car = '${data['carId'] ?? ''}';
    final name = '${data['name'] ?? ''}';
    final st = '${data['state'] ?? ''}';
    final d = old == null
        ? ['added ($st)']
        : [
            if (old.state != st) '${old.state} → $st',
            if (old.carId != car)
              car.isEmpty ? 'back to the workshop' : 'now kept for this car',
          ];
    for (final c in {car, ?old?.carId}) {
      if (c.isNotEmpty && this.car(c) != null && d.isNotEmpty) {
        logChange(c, 'Part: $name: ${d.join('; ')}', group: 'Inventory');
      }
    }
    return nid;
  }

  /// Creates [rows] as items in one batch (e.g. from one purchase).
  Future<SyncState> addItems(
    List<Map<String, dynamic>> rows, {
    String log = '',
  }) {
    final car = '${rows.isEmpty ? '' : rows.first['costCar'] ?? ''}';
    final s = _commit([
      for (final r in rows) (b) => b.set(itemsRef.doc(), clean(r)),
    ], what: 'New parts');
    if (log.isNotEmpty && car.isNotEmpty) {
      logChange(car, log, group: 'Inventory');
    }
    return s;
  }

  /// Marks a purchase as not a physical part (labour, shipping, service),
  /// or clears that. Only this field changes; totals are not affected.
  void setCostInv(String car, String cost, String inv) =>
      costsRef(car)
          .doc(cost)
          .update({'inv': inv.isEmpty ? FieldValue.delete() : inv})
          .catchError(_onError);

  /// Links [i] to a purchase ('' unlinks). Only the link fields change.
  void linkItemToCost(
    Item i,
    String car,
    String cost, {
    double? unitCost,
    String pb = '',
  }) {
    itemsRef
        .doc(i.id)
        .update({
          'costCar': car,
          'cost': cost,
          'unitCost': unitCost ?? FieldValue.delete(),
          'pb': pb,
        })
        .catchError(_onError);
  }

  /// Fits [i] into build sheet position [slot] of [car]: the item becomes
  /// Fitted on that car and the position lists it, in one batch.
  Future<SyncState> fitItem(Item i, String car, BuildItem slot) {
    final old = i.slot.isEmpty ? null : i.slot;
    final s = _commit([
      (b) => b.update(itemsRef.doc(i.id), {
        'carId': car,
        'state': 'Fitted',
        'slot': slot.id,
      }),
      if (old != null && old != slot.id && i.carId.isNotEmpty)
        (b) => b.update(buildRef(i.carId).doc(old), {
          'items': FieldValue.arrayRemove([i.id]),
        }),
      (b) => b.update(buildRef(car).doc(slot.id), {
        'items': FieldValue.arrayUnion([i.id]),
      }),
    ], what: 'Fitting ${i.name}');
    logChange(
      car,
      'Part: ${i.name} fitted as ${slot.name}',
      group: 'Inventory',
    );
    return s;
  }

  /// Takes [i] off: it gets [state] (Removed, In stock, For sale, Sold…),
  /// leaves its position, and goes back to the workshop when [toWorkshop].
  Future<SyncState> unfitItem(
    Item i, {
    String state = 'Removed',
    bool toWorkshop = false,
  }) {
    final s = _commit([
      (b) => b.update(itemsRef.doc(i.id), {
        'state': state,
        'slot': '',
        if (toWorkshop) 'carId': '',
      }),
      if (i.slot.isNotEmpty && i.carId.isNotEmpty)
        (b) => b.update(buildRef(i.carId).doc(i.slot), {
          'items': FieldValue.arrayRemove([i.id]),
        }),
    ], what: 'Moving ${i.name}');
    if (i.carId.isNotEmpty) {
      logChange(
        i.carId,
        'Part: ${i.name} → $state${toWorkshop ? ', back to the workshop' : ''}',
        group: 'Inventory',
      );
    }
    return s;
  }

  /// Copies spare parts of the old list into the inventory with the same
  /// ids (ADR-1). The old records are not changed. Logged; can be undone.
  Future<SyncState> copySpareParts(List<SparePart> list) async {
    final log = migrationsRef.doc();
    final today = todayStr();
    final logged = await _commit([
      (b) => b.set(log, {
        'kind': 'spare-copy',
        'at': DateTime.now().toIso8601String(),
        'status': 'running',
        'paths': [for (final p in list) 'inventory/${p.id}'],
        'skipped': 0,
      }),
    ], what: 'Migration log');
    if (logged == SyncState.failed) return logged;
    final state = await _commit([
      for (final p in list)
        (b) => b.set(itemsRef.doc(p.id), clean(spareToItem(p, today))),
    ], what: 'Copying spare parts');
    if (state != SyncState.failed) {
      log.update({'status': 'done'}).catchError(_onError);
    }
    return state;
  }

  /// Takes back a spare-part copy: deletes the copies it made (the old
  /// spare parts were never changed).
  Future<SyncState> undoSpareCopy(MigrationLog m) async {
    final state = await _commit([
      for (final p in m.paths)
        if (p.startsWith('inventory/') || p.startsWith('items/'))
          (b) => b.delete(itemsRef.doc(p.split('/').last)),
    ], what: 'Undo spare part copy');
    if (state != SyncState.failed) {
      migrationsRef.doc(m.id).update({'status': 'undone'}).catchError(_onError);
    }
    return state;
  }

  /// Adds pasted build sheet lines to a car, after the ones it has.
  Future<void> addBuildItems(String car, List<Map<String, dynamic>> rows) {
    if (rows.isNotEmpty) {
      logChange(car, 'Pasted ${rows.length} parts into the build sheet');
    }
    var ord = buildOf(car).fold<num>(0, (m, b) => b.ord > m ? b.ord : m);
    return _commit([
      for (final r in rows)
        (b) =>
            b.set(buildRef(car).doc(), clean({...forSaving(r), 'ord': ++ord})),
    ]);
  }

  /// Adds what [rec] holds to a car: build sheet lines, notebook entries,
  /// wishlist, jobs and spare parts. [from] names where it came from.
  Future<void> addRecord(String car, RecordImport rec, String from) {
    final n = [
      if (rec.build.isNotEmpty) '${rec.build.length} build sheet parts',
      if (rec.notes.isNotEmpty) '${rec.notes.length} notebook entries',
      if (rec.wish.isNotEmpty) '${rec.wish.length} wishlist items',
      if (rec.jobs.isNotEmpty) '${rec.jobs.length} jobs',
      if (rec.spares.isNotEmpty) '${rec.spares.length} spare parts',
    ];
    if (n.isNotEmpty) {
      logChange(
        car,
        'Imported a ${from.isEmpty ? '' : '$from '}record: ${n.join(', ')}',
      );
    }
    var ord = buildOf(car).fold<num>(0, (m, b) => b.ord > m ? b.ord : m);
    var word = wishOf(car).fold<num>(0, (m, b) => b.ord > m ? b.ord : m);
    var jord = DateTime.now().millisecondsSinceEpoch;
    Map<String, dynamic> tag(Map<String, dynamic> r) =>
        clean({...r, if (from.isNotEmpty) 'from': from, 'src': 'record'});
    return _commit([
      for (final r in rec.build)
        (b) =>
            b.set(buildRef(car).doc(), clean({...forSaving(r), 'ord': ++ord})),
      for (final r in rec.notes) (b) => b.set(notesRef(car).doc(), tag(r)),
      for (final r in rec.wish)
        (b) => b.set(wishRef(car).doc(), tag({...r, 'ord': ++word})),
      for (final r in rec.jobs)
        (b) => b.set(jobsRef(car).doc(), tag({...r, 'ord': ++jord})),
      for (final r in rec.spares)
        (b) => b.set(partsRef.doc(), tag({...r, 'carId': car})),
    ]);
  }

  /// Runs [ops] in batches under Firestore's 500-write limit (audit RSK-02).
  ///
  /// Firestore confirms a commit only once the server has it. Offline the
  /// writes are already in this device's copy, so this waits at most four
  /// seconds and then reports [SyncState.pending] instead of hanging. A
  /// rejection that arrives later is still reported through [error], named
  /// by [what], so it is never lost.
  /// Reads the diecast collection once and finds what this app wrote there
  /// before 0.12.1 (see [diecastCleanup]).
  Future<DiecastCleanup> scanDiecast() async {
    final q = await diecastRef.get();
    return diecastCleanup({for (final d in q.docs) d.id: d.data()});
  }

  /// Moves this app's parts out of the diecast collection into its own,
  /// same ids, and takes the car-only fields off diecast models. Diecast
  /// fields are never changed. Logged in migrations.
  Future<SyncState> runDiecastCleanup(DiecastCleanup c) async {
    final log = migrationsRef.doc();
    final logged = await _commit([
      (b) => b.set(log, {
        'kind': 'diecast-cleanup',
        'at': DateTime.now().toIso8601String(),
        'status': 'running',
        'paths': [
          for (final id in c.carParts.keys) 'inventory/$id',
          for (final id in c.touched.keys) 'items/$id',
        ],
        'skipped': 0,
      }),
    ], what: 'Migration log');
    if (logged == SyncState.failed) return logged;
    final state = await _commit([
      for (final MapEntry(:key, :value) in c.carParts.entries) ...[
        (b) => b.set(itemsRef.doc(key), value),
        (b) => b.delete(diecastRef.doc(key)),
      ],
      for (final MapEntry(:key, :value) in c.touched.entries)
        (b) => b.update(diecastRef.doc(key), {
          for (final f in value) f: FieldValue.delete(),
        }),
    ], what: 'Diecast collection cleanup');
    if (state != SyncState.failed) {
      log.update({'status': 'done'}).catchError(_onError);
    }
    return state;
  }

  // ---------------- documents into the library (ADR-9, Phase 4b) ----------------

  /// Copies one car's own documents into the library (same ids, same
  /// files, every field kept). Logged first so it can be undone.
  Future<SyncState> runDocCopy(DocCopyPlan p) async {
    final log = migrationsRef.doc();
    final logged = await _commit([
      (b) => b.set(log, {
        'kind': 'docs-to-library',
        'at': DateTime.now().toIso8601String(),
        'status': 'running',
        'car': p.carId,
        'paths': [for (final id in p.toCopy.keys) 'library/$id'],
        'skipped': p.clashes.length,
      }),
    ], what: 'Migration log');
    if (logged == SyncState.failed) return logged;
    final state = await _commit([
      for (final MapEntry(:key, :value) in p.toCopy.entries)
        (b) => b.set(libraryRef.doc(key), clean(value)),
    ], what: 'Copying documents to the library');
    if (state != SyncState.failed) {
      log.update({'status': 'done'}).catchError(_onError);
      logChange(
        p.carId,
        'Data check: ${p.toCopy.length} documents copied into the garage '
        'library (same ids and files)',
        group: 'Documents',
      );
    }
    return state;
  }

  /// Takes back a copy run: deletes the library items it created that
  /// still point back to a car document. The car documents were never
  /// touched by the copy, so they show again.
  Future<SyncState> undoDocCopy(MigrationLog m) async {
    final lib = {for (final l in library) l.id: l};
    final state = await _commit([
      for (final p in m.paths)
        if (p.startsWith('library/'))
          if (lib[p.substring(8)] case final l?
              when l.legacy.startsWith('garage/') && _oldRecordExists(l))
            (b) => b.delete(libraryRef.doc(l.id)),
    ], what: 'Undo the document copy');
    if (state != SyncState.failed) {
      migrationsRef.doc(m.id).update({'status': 'undone'}).catchError(_onError);
    }
    return state;
  }

  /// The car document a library copy came from is still there (so undoing
  /// the copy loses nothing).
  bool _oldRecordExists(LibraryItem l) {
    final p = l.legacy.split('/'); // garage/{car}/docs/{id}
    return p.length == 4 && carDocsOf(p[1]).any((d) => d.id == p[3]);
  }

  /// Car document records that have a library copy pointing back at them.
  List<CarDoc> copiedCarDocs(String car) {
    final lib = {for (final l in library) l.id: l};
    return [
      for (final d in carDocsOf(car))
        if (lib[d.id]?.legacy == legacyDocPath(car, d.id)) d,
    ];
  }

  /// Second, separate step: removes the old car document records that are
  /// already copied. Files are not touched (the library uses them).
  Future<SyncState> removeCopiedCarDocs(String car) async {
    final old = copiedCarDocs(car);
    final state = await _commit([
      for (final d in old) (b) => b.delete(docsRef(car).doc(d.id)),
    ], what: 'Removing the old document records');
    if (state != SyncState.failed && old.isNotEmpty) {
      logChange(
        car,
        'Data check: ${old.length} old document records removed (the '
        'library copies stay)',
        group: 'Documents',
      );
    }
    return state;
  }

  Future<SyncState> _commit(
    List<void Function(WriteBatch)> ops, {
    String what = 'Saving',
  }) async {
    final futures = <Future<void>>[];
    for (var i = 0; i < ops.length; i += 400) {
      final b = db.batch();
      for (final op in ops.skip(i).take(400)) {
        op(b);
      }
      futures.add(b.commit());
    }
    final (state, err) = await settle(
      Future.wait(futures),
      onLateError: (e) => _onError(SyncError(what, e)),
    );
    if (err != null) _onError(SyncError(what, err));
    return state;
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    for (final l in _carSubs.values) {
      for (final s in l) {
        s.cancel();
      }
    }
    super.dispose();
  }
}

/// A save the server rejected, named by what was being saved.
class SyncError {
  final String what;
  final Object cause;
  const SyncError(this.what, this.cause);
  @override
  String toString() => '$what was not saved to the server: $cause';
}

class ImportOutcome {
  final String carId;
  final int costs;
  final int removed;
  final int rates;
  final SyncState state;
  const ImportOutcome(
    this.carId,
    this.costs,
    this.removed,
    this.rates, [
    this.state = SyncState.confirmed,
  ]);
}

/// Makes a [Store] available to the widget tree.
class StoreScope extends InheritedNotifier<Store> {
  const StoreScope({super.key, required Store store, required super.child})
    : super(notifier: store);

  static Store of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<StoreScope>()!.notifier!;
}
