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
//                                       running costs
// users/{uid}/library/*                 manuals and parts catalogues
// users/{uid}/rates/fx                  the garage's own exchange rates
// users/{uid}/garageSettings/main       garage settings; `ownRates` true
//                                       once you switched to them
// Before the switch the app still reads its old place, meta/kur and
// meta/garage, in the folder of the diecast app (same Firebase project).
// After it, this app never reads or writes `meta` or `items`: the two
// apps are independent (owner, 2026-12-08).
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
import 'duplicates.dart';
import 'reimport.dart';
import 'protect.dart';
import 'allocation.dart';
import 'knowledge_export.dart' show ExportRecord;
import 'deposit.dart';
import 'own_rates.dart';
import 'review.dart' show keepMovedJobReasons;
import 'inventory.dart';
import 'shelf.dart';
import 'job_parts.dart';
import 'part_history.dart';
import 'assembly.dart';
import 'location.dart' show locOfPosition;
import 'sub_levels.dart';
import 'tidy_car.dart' show noteWithFacts;
import 'tidy_parts.dart';
import 'integrity.dart'
    show
        DocCopyPlan,
        KeyStep,
        MigrationLog,
        batchesFor,
        legacyDocPath,
        parseStepPath;

part 'store_protect.dart';
part 'store_export.dart';

/// The car is still on the server (audit ARC-05).
class _StillThere implements Exception {}

class Store extends ChangeNotifier {
  final String uid;
  final FirebaseFirestore db;
  Store(this.uid, {FirebaseFirestore? db})
    : db = db ?? FirebaseFirestore.instance;

  /// How long a save waits for the server before it counts as pending.
  @visibleForTesting
  Duration syncWait = const Duration(seconds: 4);

  /// Commits one batch. Tests replace it to make a batch fail or hang.
  @visibleForTesting
  Future<void> Function(WriteBatch b, int index) commitBatch = (b, _) =>
      b.commit();

  /// How long a protected deletion's mark protects a record (v0.22.2).
  /// Tests shorten it to make a mark expire.
  @visibleForTesting
  Duration protectTtl = markTtl;

  /// Runs at the start of each copy chunk transaction (document or spare
  /// part copy). Tests use it to make one chunk fail (BA-V3).
  @visibleForTesting
  Future<void> Function(int chunk)? onCopyChunk;

  /// Reads a query from the server, never from this device's copy (audit
  /// ARC-12). Tests replace it to make the read fail.
  @visibleForTesting
  Future<QuerySnapshot<Map<String, dynamic>>> Function(
    Query<Map<String, dynamic>> q,
  )
  serverGet = (q) => q.get(const GetOptions(source: Source.server));

  DocumentReference<Map<String, dynamic>> get root =>
      db.collection('users').doc(uid);
  CollectionReference<Map<String, dynamic>> get carsRef =>
      root.collection('garage');

  /// Source-key claims of car [car]'s Excel records (v0.22.2, IV-02).
  CollectionReference<Map<String, dynamic>> xlKeysRef(String car) =>
      carsRef.doc(car).collection('xlkeys');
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

  /// The garage's own exchange rates (2026-12-08). Not the diecast app's.
  DocumentReference<Map<String, dynamic>> get ownRatesRef =>
      root.collection('rates').doc('fx');

  /// TCMB monthly deposit rates (TL, USD, EUR), loaded from the garage's
  /// own weekly job (lib/deposit.dart). Not the diecast app's.
  DocumentReference<Map<String, dynamic>> get depositRef =>
      root.collection('rates').doc('deposit');

  /// Garage settings, once moved out of the diecast app's `meta` folder.
  DocumentReference<Map<String, dynamic>> get garageSettingsRef =>
      root.collection('garageSettings').doc('main');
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

  /// Keeps an assistant chat as one Knowledge entry. Saved again, under the
  /// [id] given before, only the chat is brought up to date: a title or
  /// system he changed stays. Returns the entry's id.
  String saveChat(String car, Map<String, dynamic> data, {String? id}) {
    if (id == null || !notesOf(car).any((n) => n.id == id)) {
      return saveDoc(notesRef(car), data);
    }
    notesRef(car)
        .doc(id)
        .set({
          for (final k in ['from', 'answer']) k: data[k],
        }, SetOptions(merge: true))
        .catchError(_onError);
    return id;
  }

  /// Saves a garage cost from its editor. An existing one is merged, so
  /// fields the editor does not show (alloc/allocRev, `from`) are kept.
  String saveGarageCost(Map<String, dynamic> data, {String? id}) {
    if (id == null) return saveDoc(gcostsRef, data);
    // Emptied fields are removed, as a full save would.
    final kept = clean(data);
    gcostsRef
        .doc(id)
        .set({
          for (final k in data.keys)
            k: kept.containsKey(k) ? kept[k] : FieldValue.delete(),
        }, SetOptions(merge: true))
        .catchError(_onError);
    return id;
  }

  /// Changes only the given fields of a photo (BD-03): a field not named
  /// here, such as a presentation choice made on another device, is never
  /// overwritten by an older copy of the photo.
  /// Links or unlinks a car photo to a Work done record (owner 2026-12-11).
  void setJobPhoto(String car, String job, String photo, bool on) =>
      jobsRef(car)
          .doc(job)
          .update({
            'photos': on
                ? FieldValue.arrayUnion([photo])
                : FieldValue.arrayRemove([photo]),
          })
          .catchError(_onError);

  // ---- several photos at once (v0.30.0, owner 2026-12-12: 500+ Mustang
  // photos). Each is one batch per 400 writes and one change-log line.

  /// Deletes the photos [ids]; Work done records showing them drop them.
  Future<SyncState> deletePhotos(String car, List<String> ids) {
    if (ids.isEmpty) return Future.value(SyncState.confirmed);
    final s = _commit([
      for (final j in jobsOf(car))
        if (j.photos.any(ids.contains))
          (b) => b.update(jobsRef(car).doc(j.id), {
            'photos': FieldValue.arrayRemove(ids),
          }),
      for (final w in wishOf(car))
        if (w.photos.any(ids.contains))
          (b) => b.update(wishRef(car).doc(w.id), {
            'photos': FieldValue.arrayRemove(ids),
          }),
      for (final id in ids) (b) => b.delete(photosRef(car).doc(id)),
    ], what: 'Deleting photos');
    logChange(
      car,
      ids.length == 1 ? 'Deleted a photo' : 'Deleted ${ids.length} photos',
      group: 'Photos',
    );
    return s;
  }

  /// Links the photos [ids] to Work done record [job].
  Future<SyncState> linkPhotosToJob(String car, String job, List<String> ids) {
    if (ids.isEmpty) return Future.value(SyncState.confirmed);
    final s = _commit([
      (b) => b.update(jobsRef(car).doc(job), {
        'photos': FieldValue.arrayUnion(ids),
      }),
    ], what: 'Linking photos');
    final t = jobsOf(car).where((j) => j.id == job).firstOrNull?.title ?? '';
    logChange(
      car,
      '${ids.length == 1 ? 'A photo' : '${ids.length} photos'} linked to '
      'Work done “$t”',
      group: 'Photos',
    );
    return s;
  }

  /// Tags the photos [ids] with build sheet part [item].
  Future<SyncState> linkPhotosToPart(
    String car,
    String item,
    List<String> ids,
  ) {
    if (ids.isEmpty) return Future.value(SyncState.confirmed);
    final s = _commit([
      for (final id in ids)
        (b) => b.update(photosRef(car).doc(id), {
          'items': FieldValue.arrayUnion([item]),
        }),
    ], what: 'Linking photos');
    final n = buildOf(car).where((b) => b.id == item).firstOrNull?.name ?? '';
    logChange(
      car,
      '${ids.length == 1 ? 'A photo' : '${ids.length} photos'} linked to '
      'part “$n”',
      group: 'Photos',
    );
    return s;
  }

  /// Sets when the photos [ids] were taken (a day, a month or a year).
  Future<SyncState> setPhotosTaken(String car, String taken, List<String> ids) {
    if (ids.isEmpty) return Future.value(SyncState.confirmed);
    final s = _commit([
      for (final id in ids)
        (b) => b.update(photosRef(car).doc(id), {'taken': taken}),
    ], what: 'Saving photo dates');
    logChange(
      car,
      '${ids.length == 1 ? 'A photo' : '${ids.length} photos'}: taken date '
      'set',
      group: 'Photos',
    );
    return s;
  }

  /// Writes [fields] (from each photo) on the photos [ids] at once and
  /// logs [what] (v0.31.0, owner 2026-12-12: tag 50 photos in one go).
  Future<SyncState> _photosEach(
    String car,
    List<String> ids,
    Map<String, dynamic> Function(CarPhoto p) fields,
    String what,
  ) {
    final ps = [
      for (final p in photosOf(car))
        if (ids.contains(p.id)) p,
    ];
    if (ps.isEmpty) return Future.value(SyncState.confirmed);
    final s = _commit([
      for (final p in ps) (b) => b.update(photosRef(car).doc(p.id), fields(p)),
    ], what: 'Saving photos');
    logChange(
      car,
      '${ps.length == 1 ? 'A photo' : '${ps.length} photos'}: $what',
      group: 'Photos',
    );
    return s;
  }

  /// Sets the purpose of the photos [ids].
  Future<SyncState> setPhotosRole(String car, String role, List<String> ids) =>
      _photosEach(car, ids, (_) => {'role': role}, 'purpose $role');

  /// Sets the system of the photos [ids] ('' clears it).
  Future<SyncState> setPhotosSystem(
    String car,
    String system,
    List<String> ids,
  ) => _photosEach(
    car,
    ids,
    (p) => {
      'system': system,
      'also': [
        for (final a in p.also)
          if (a != system) a,
      ],
    },
    system.isEmpty ? 'system cleared' : 'system $system',
  );

  /// Adds [words] to the notes of the photos [ids], once, so search finds
  /// them (for example "V6").
  Future<SyncState> addPhotosWords(String car, String words, List<String> ids) {
    final w = words.trim();
    if (w.isEmpty) return Future.value(SyncState.confirmed);
    return _photosEach(car, ids, (p) {
      final has = p.note.toLowerCase().contains(w.toLowerCase());
      return {'note': has ? p.note : (p.note.isEmpty ? w : '${p.note} $w')};
    }, 'words "$w" added');
  }

  /// Marks the photos [ids] sorted, or back to sort.
  Future<SyncState> setPhotosDone(String car, bool done, List<String> ids) =>
      _photosEach(
        car,
        ids,
        (_) => {'done': done ? true : FieldValue.delete()},
        done ? 'marked done' : 'back to sort',
      );

  void updatePhoto(String car, String id, Map<String, dynamic> fields) =>
      photosRef(car).doc(id).update(fields).catchError(_onError);

  void deleteDoc(CollectionReference<Map<String, dynamic>> col, String id) =>
      col.doc(id).delete().catchError(_onError);

  void saveGarageCurrency(String c) =>
      (ownRatesOn ? garageSettingsRef : metaRef('garage'))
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

  /// The rates the sums use: the garage's own once switched, before that
  /// the old shared table.
  List<Rate> rates = [];

  /// The old shared table (meta/kur); read only until the switch.
  List<Rate> sharedRates = [];

  /// The garage's own table (rates/fx).
  List<Rate> ownRates = [];

  /// Switched to the garage's own rates and settings.
  bool ownRatesOn = false;
  Map<String, dynamic> garageSettings = const {};

  /// Settings > Show everything (owner 2026-12-08). Off: the everyday
  /// screens only (the agreed skeleton). On: every tool, as before. Only
  /// what is shown changes; no record is touched.
  bool get showAll => garageSettings['showAll'] == true;

  Future<void> setShowAll(bool on) {
    garageSettings = {...garageSettings, 'showAll': on};
    notifyListeners();
    return garageSettingsRef.set({'showAll': on}, SetOptions(merge: true));
  }

  /// When the last full backup was finished ('' = never).
  String get lastBackup => '${garageSettings['lastBackup'] ?? ''}';

  Future<void> setLastBackup(String at) =>
      garageSettingsRef.set({'lastBackup': at}, SetOptions(merge: true));

  /// Order of the photos on a part, a folder and a Work done (owner
  /// 2026-12-18: "better to view by date, ascending or descending"). By
  /// when each was taken, else uploaded; newest first unless switched.
  bool get photosOldestFirst => garageSettings['photosOldest'] == true;

  Future<void> setPhotosOldestFirst(bool on) {
    garageSettings = {...garageSettings, 'photosOldest': on};
    notifyListeners();
    return garageSettingsRef.set({'photosOldest': on}, SetOptions(merge: true));
  }

  /// [ps] in the chosen date order (see [photosOldestFirst]).
  List<CarPhoto> byDate(Iterable<CarPhoto> ps) =>
      sortPhotosByDate(ps, oldestFirst: photosOldestFirst);

  String _legacyCurrency = 'USD';
  final _legacySubs = <StreamSubscription>[];
  bool carsLoaded = false;
  Object? error;

  final _subs = <StreamSubscription>[];
  final _carSubs = <String, List<StreamSubscription>>{};

  /// TCMB monthly deposit rates; empty until loaded once (Rates page).
  DepositRates deposit = DepositRates.none;

  Money get money => Money(rates, deposit: deposit);

  /// When the deposit rates were last loaded ('' = never), and whether
  /// the stored copy has been read yet.
  String depositLoaded = '';
  bool depositSeen = false;

  /// Saves TCMB monthly deposit rates (lib/deposit.dart).
  Future<void> saveDeposit(DepositRates d) {
    deposit = d;
    depositLoaded = todayStr();
    notifyListeners();
    return depositRef.set(depositToDoc(d, depositLoaded));
  }

  /// Loads the published TCMB deposit rates when the stored copy is
  /// missing or more than a week old ([force]: always). Returns a short
  /// message for the screen.
  Future<String> refreshDeposit({bool force = false}) async {
    for (var i = 0; i < 40 && !depositSeen; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    if (!force &&
        isDay(depositLoaded) &&
        daysBetween(depositLoaded, todayStr()) < 7) {
      return 'Deposit rates up to date (${depositMonth(deposit.latest)}).';
    }
    final (d, why) = await fetchDeposit();
    if (d == null) return 'Deposit rates could not be loaded ($why).';
    await saveDeposit(d);
    return 'Deposit rates loaded to ${depositMonth(d.latest)}.';
  }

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

  /// Every car's Work done, for garage-cost shares (Stage 3).
  Map<String, List<Job>> get jobsByCar => {
    for (final c in cars) c.id: jobsOf(c.id),
  };

  /// The car's build sheet: parts, facts and "Not fitted" lines. Sub-levels
  /// (folders of the parts map) are left out, so nothing that counts,
  /// reports or checks parts sees them; a part in a folder reads as a
  /// part on the car itself.
  List<BuildItem> buildOf(String car) => [
    for (final b in build[car] ?? const <BuildItem>[])
      if (!b.isGroup) b,
  ];

  /// Every line of the build sheet, sub-levels too.
  List<BuildItem> buildAllOf(String car) => build[car] ?? const [];

  /// The sub-levels (folders) of the car's parts map.
  List<BuildItem> subLevelsOf(String car) => [
    for (final b in build[car] ?? const <BuildItem>[])
      if (b.isGroup) b,
  ];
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

  /// The technical documents the assistant may open for a question about
  /// [car]: its own and those kept for the whole garage.
  List<CarDoc> technicalDocsOf(String car) => [
    for (final d in docsOf(car))
      if (technicalDocKinds.contains(d.kind)) d,
    for (final l in library)
      if (l.cars.isEmpty && technicalDocKinds.contains(l.kind))
        CarDoc(l.id, l.data, fromLib: true),
  ];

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
          ..sort((a, b) => naturalCompare(a.name, b.name));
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
      depositRef.snapshots().listen((d) {
        deposit = depositFromDoc(d.data());
        depositLoaded = '${d.data()?['loaded'] ?? ''}';
        depositSeen = true;
        notifyListeners();
      }, onError: _onError),
    );
    _subs.add(
      ownRatesRef.snapshots().listen((d) {
        ownRates = ratesFromRows(d.data()?['rows']);
        _pickRates();
      }, onError: _onError),
    );
    _subs.add(
      garageSettingsRef.snapshots().listen((d) {
        garageSettings = d.data() ?? const {};
        ownRatesOn = garageSettings['ownRates'] == true;
        // The old shared place is read only until the switch.
        if (ownRatesOn) {
          for (final x in _legacySubs) {
            x.cancel();
          }
          _legacySubs.clear();
          sharedRates = [];
        } else if (_legacySubs.isEmpty) {
          _watchLegacy();
        }
        _pickRates();
      }, onError: _onError),
    );
  }

  void _watchLegacy() {
    _legacySubs.add(
      metaRef('garage').snapshots().listen((d) {
        _legacyCurrency = '${d.data()?['currency'] ?? 'USD'}';
        _pickRates();
      }, onError: _onError),
    );
    _legacySubs.add(
      metaRef('kur').snapshots().listen((d) {
        sharedRates = ratesFromRows(d.data()?['rows']);
        _pickRates();
      }, onError: _onError),
    );
  }

  void _pickRates() {
    rates = ownRatesOn ? ownRates : sharedRates;
    final c = ownRatesOn
        ? '${garageSettings['currency'] ?? _legacyCurrency}'
        : _legacyCurrency;
    garageCurrency = switch (c) {
      'EUR' => 'EUR',
      'TL' => 'TL',
      _ => 'USD',
    };
    notifyListeners();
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

  /// Saves a build sheet item and logs what changed. Parts sitting on it
  /// (the timing cover on the V6) go where it goes, in the same batch.
  String saveBuild(String car, Map<String, dynamic> data, {String? id}) {
    final t = buildChange(_buildItem(car, id), data);
    final carry = id == null
        ? const <(BuildItem, Map<String, dynamic>)>[]
        : _carried(car, id, data);
    final String nid;
    if (carry.isEmpty) {
      nid = saveDoc(buildRef(car), data, id: id);
    } else {
      nid = id!;
      _commit([
        (b) => b.set(buildRef(car).doc(id), clean(data)),
        for (final (x, m) in carry)
          (b) => b.set(buildRef(car).doc(x.id), m, SetOptions(merge: true)),
      ], what: 'Saving ${data['name'] ?? ''}');
    }
    if (t != null) {
      logChange(
        car,
        carry.isEmpty
            ? t
            : '$t (with ${carry.length} part${carry.length == 1 ? '' : 's'} '
                  'on it)',
        group: '${data['unit'] ?? ''}',
      );
    }
    return nid;
  }

  /// The parts on [id] (and on those) that move when it is saved as
  /// [data], with the fields they take.
  List<(BuildItem, Map<String, dynamic>)> _carried(
    String car,
    String id,
    Map<String, dynamic> data,
  ) => [
    for (final x in allLinesOn(id, buildOf(car)))
      if (carriedWith(x, data) case final m?) (x, m),
  ];

  /// Puts line [b] on unit [unitId] ('' = straight on the car again). It
  /// takes the unit's place. Logged.
  void setBuildOn(String car, BuildItem b, String unitId) {
    final u = _buildItem(car, unitId);
    // Into a sub-level: filed there, under its main group; no place to
    // take (a folder has no status).
    final g = u == null ? _subLevel(car, unitId) : null;
    final m = <String, dynamic>{
      'on': unitId,
      if (u != null) ...?carriedWith(b, {'place': u.place, 'fate': u.fate}),
      if (g != null) 'system': g.system,
    };
    _commit([
      (x) => x.set(buildRef(car).doc(b.id), m, SetOptions(merge: true)),
    ], what: 'Moving ${b.name}');
    final from = _buildItem(car, b.on);
    logChange(
      car,
      u != null
          ? '${b.name} is now on ${u.name}'
          : g != null
          ? '${b.name} is now in ${g.name}'
          : '${b.name} is no longer on ${from?.name ?? 'another part'}',
      group: b.unit,
    );
  }

  BuildItem? _subLevel(String car, String id) {
    if (id.isEmpty) return null;
    for (final g in subLevelsOf(car)) {
      if (g.id == id) return g;
    }
    return null;
  }

  /// Adds a sub-level (a folder of the parts map, owner 2026-12-18) under
  /// main group [system], inside sub-level [inside] ('' = straight under
  /// the main group). Logged. Returns its id.
  String addSubLevel(
    String car,
    String name,
    String system, {
    String inside = '',
    String note = '',
  }) {
    final ord = buildAllOf(car).fold<num>(0, (m, b) => b.ord > m ? b.ord : m);
    final id = saveDoc(buildRef(car), {
      'kind': 'group',
      'name': name.trim(),
      'system': system,
      'on': inside,
      'note': note.trim(),
      'place': 'Fitted',
      'ord': ord + 1,
    });
    final where = _subLevel(car, inside)?.name ?? system;
    logChange(car, 'New sub-level ${name.trim()} in $where', group: 'Parts');
    return id;
  }

  /// Renames sub-level [g] and sets its note. Logged when the name changes.
  void editSubLevel(String car, BuildItem g, String name, String note) {
    _commit([
      (x) => x.set(buildRef(car).doc(g.id), {
        'name': name.trim(),
        'note': note.trim(),
      }, SetOptions(merge: true)),
    ], what: 'Saving ${g.name}');
    if (name.trim() != g.name) {
      logChange(car, 'Sub-level ${g.name} renamed ${name.trim()}');
    }
  }

  /// Moves sub-level [g] under main group [system], inside sub-level
  /// [inside] ('' = straight under it). When the main group changes,
  /// the sub-levels and parts filed in it go with it (parts on an engine
  /// in it keep their own group). Logged.
  void moveSubLevel(String car, BuildItem g, String system, String inside) {
    final groups = subLevelsOf(car);
    final tree = folderTree(g.id, groups);
    final regroup = system != g.system;
    _commit([
      (x) => x.set(buildRef(car).doc(g.id), {
        'system': system,
        'on': inside,
      }, SetOptions(merge: true)),
      if (regroup)
        for (final b in buildAllOf(car))
          if (b.id != g.id && tree.contains(b.on) && b.system != system)
            (x) => x.set(buildRef(car).doc(b.id), {
              'system': system,
            }, SetOptions(merge: true)),
    ], what: 'Moving ${g.name}');
    final to = _subLevel(car, inside);
    logChange(
      car,
      'Sub-level ${g.name} moved to '
      '${to == null ? system : folderLabel(to, groups)}',
    );
  }

  /// Deletes sub-level [g]. What was in it (parts and sub-levels) moves up
  /// to where [g] was; no part is deleted. Logged.
  Future<SyncState> deleteSubLevel(String car, BuildItem g) async {
    final s = await _commit([
      for (final b in buildAllOf(car))
        if (b.on == g.id && b.id != g.id)
          (x) => x.set(buildRef(car).doc(b.id), {
            'on': g.on,
          }, SetOptions(merge: true)),
      (x) => x.delete(buildRef(car).doc(g.id)),
    ], what: 'Deleting ${g.name}');
    if (s != SyncState.failed) {
      logChange(
        car,
        'Sub-level ${g.name} deleted; what was in it moved up',
        group: 'Parts',
      );
    }
    return s;
  }

  /// Makes lines sub-levels ([group] true) or parts again, in one batch.
  /// Only the kind changes: a line made a part again gets back the status
  /// and details it had. Logged.
  Future<SyncState> setSubLevel(
    String car,
    List<BuildItem> lines, {
    required bool group,
  }) async {
    if (lines.isEmpty) return SyncState.confirmed;
    final s = await _commit([
      for (final b in lines)
        (x) => x.set(buildRef(car).doc(b.id), {
          'kind': group ? 'group' : '',
        }, SetOptions(merge: true)),
    ], what: group ? 'Making sub-levels' : 'Making parts');
    if (s != SyncState.failed) {
      final names = lines.map((b) => b.name).take(6).join(', ');
      final more = lines.length > 6 ? '…' : '';
      logChange(
        car,
        group
            ? 'Made sub-levels of the parts map: $names$more'
            : '${lines.length == 1 ? '$names is' : '$names$more are'} '
                  'a part again, not a sub-level',
        group: 'Parts',
      );
    }
    return s;
  }

  /// Makes line [b] a fact (not a part) or a part again. Logged.
  void setBuildFact(String car, BuildItem b, bool fact) {
    _commit([
      (x) => x.set(buildRef(car).doc(b.id), {
        'kind': fact ? 'fact' : '',
      }, SetOptions(merge: true)),
    ], what: 'Saving ${b.name}');
    logChange(
      car,
      fact
          ? '${b.name} is now a fact, not a part'
          : '${b.name} is a part again',
      group: b.unit,
    );
  }

  /// One unit recorded on two lines (owner 2026-12-15: "V8 engine
  /// assembly and block are the same thing"): [gone] is merged into
  /// [keep] in one batch. [keep] takes [gone]'s missing details, photos,
  /// physical parts, the lines sitting on it, and every record that
  /// pointed at it (fitted parts, Work done, Factory vs now); then [gone]
  /// is deleted. Logged.
  Future<SyncState> mergeBuild(
    String car,
    BuildItem keep,
    BuildItem gone,
  ) async {
    if (keep.id == gone.id) return SyncState.confirmed;
    String sw(Object? x) => '$x' == gone.id ? keep.id : '$x';
    List<String> swap(List<String> ids) =>
        {for (final x in ids) sw(x)}.toList();
    final c = this.car(car);
    final spec = c?.data['spec'];
    final s = await _commit([
      (b) => b.set(
        buildRef(car).doc(keep.id),
        clean(mergedLine(keep, gone)),
        SetOptions(merge: true),
      ),
      for (final x in linesOn(gone.id, buildOf(car)))
        (b) => b.set(buildRef(car).doc(x.id), {
          'on': keep.id,
        }, SetOptions(merge: true)),
      for (final ph in photosOf(car))
        if (ph.items.contains(gone.id) || ph.roles.containsKey(gone.id))
          (b) => b.update(photosRef(car).doc(ph.id), {
            'items': swap(ph.items),
            'roles': {
              for (final e in ph.roles.entries)
                if (e.key != gone.id || !ph.roles.containsKey(keep.id))
                  sw(e.key): e.value,
            },
          }),
      for (final i in items)
        if (i.slot == gone.id)
          (b) => b.update(itemsRef.doc(i.id), {'slot': keep.id}),
      for (final j in jobsOf(car))
        if (((j.data['parts'] as List?) ?? const []).any(
          (x) => x is Map && x['slot'] == gone.id,
        ))
          (b) => b.update(jobsRef(car).doc(j.id), {
            'parts': [
              for (final x in (j.data['parts'] as List))
                if (x is Map && x['slot'] == gone.id)
                  {...x, 'slot': keep.id}
                else
                  x,
            ],
          }),
      if (spec is List &&
          spec.any(
            (l) => l is Map && (l['parts'] as List?)?.contains(gone.id) == true,
          ))
        (b) => b.update(carsRef.doc(car), {
          'spec': [
            for (final l in spec)
              if (l is Map && l['parts'] is List)
                {
                  ...l,
                  'parts': swap([for (final x in l['parts'] as List) '$x']),
                }
              else
                l,
          ],
        }),
      (b) => b.delete(buildRef(car).doc(gone.id)),
    ], what: 'Merging ${gone.name} into ${keep.name}');
    if (s != SyncState.failed) {
      logChange(
        car,
        'Merged ${gone.name} into ${keep.name} (one part, recorded twice)',
        group: keep.unit,
      );
    }
    return s;
  }

  /// Tidy up (owner 2026-12-18): facts about one unit move into [unit]'s
  /// note and their own lines go, in one batch. Photos and Factory vs Now
  /// evidence that pointed at a fact point at the unit instead.
  Future<SyncState> moveFactsToUnit(
    String car,
    BuildItem unit,
    List<BuildItem> facts,
  ) async {
    final gone = {for (final f in facts) f.id};
    if (gone.isEmpty || gone.contains(unit.id)) return SyncState.confirmed;
    String sw(Object? x) => gone.contains('$x') ? unit.id : '$x';
    List<String> swap(List<String> ids) =>
        {for (final x in ids) sw(x)}.toList();
    final c = this.car(car);
    final spec = c?.data['spec'];
    final s = await _commit([
      (b) => b.set(buildRef(car).doc(unit.id), {
        'note': noteWithFacts(unit.note, facts),
      }, SetOptions(merge: true)),
      for (final ph in photosOf(car))
        if (ph.items.any(gone.contains) || ph.roles.keys.any(gone.contains))
          (b) => b.update(photosRef(car).doc(ph.id), {
            'items': swap(ph.items),
            'roles': {
              for (final e in ph.roles.entries)
                if (!gone.contains(e.key) || !ph.roles.containsKey(unit.id))
                  sw(e.key): e.value,
            },
          }),
      if (spec is List &&
          spec.any(
            (l) =>
                l is Map &&
                ((l['parts'] as List?) ?? const []).any(
                  (x) => gone.contains('$x'),
                ),
          ))
        (b) => b.update(carsRef.doc(car), {
          'spec': [
            for (final l in spec)
              if (l is Map && l['parts'] is List)
                {
                  ...l,
                  'parts': swap([for (final x in l['parts'] as List) '$x']),
                }
              else
                l,
          ],
        }),
      for (final f in facts) (b) => b.delete(buildRef(car).doc(f.id)),
    ], what: 'Moving facts into ${unit.name}');
    if (s != SyncState.failed) {
      logChange(
        car,
        'Facts moved into the note of ${unit.name}: '
        '${facts.map((f) => f.name).join(', ')}',
        group: unit.unit,
      );
    }
    return s;
  }

  /// Writes the moves the owner ticked on the tidy page, in one batch,
  /// with one change-log line. Only the named fields change.
  Future<SyncState> tidyBuild(
    String car,
    List<(BuildItem, Map<String, dynamic>)> moves,
  ) async {
    if (moves.isEmpty) return SyncState.confirmed;
    final s = await _commit([
      for (final (x, m) in moves)
        (b) => b.set(buildRef(car).doc(x.id), m, SetOptions(merge: true)),
    ], what: 'Tidying the parts list');
    if (s != SyncState.failed) {
      logChange(
        car,
        'Parts list tidied: ${moves.length} line'
        '${moves.length == 1 ? '' : 's'} moved '
        '(${moves.map((e) => e.$1.name).take(6).join(', ')}'
        '${moves.length > 6 ? '…' : ''})',
        group: 'Parts',
      );
    }
    return s;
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
      // What sits on the old one comes off with it.
      for (final (x, m) in _carried(car, old.id, oldData))
        (b) => b.set(buildRef(car).doc(x.id), m, SetOptions(merge: true)),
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
    // What sat on it stays, straight on the car (in the sub-level the
    // deleted line was in, if any).
    final on = linesOn(b.id, buildOf(car));
    final folder = _subLevel(car, b.on)?.id ?? '';
    if (on.isNotEmpty) {
      _commit([
        for (final x in on)
          (w) => w.set(buildRef(car).doc(x.id), {
            'on': folder,
          }, SetOptions(merge: true)),
      ], what: 'Deleting ${b.name}');
    }
    // Parts fitted as this line stay fitted, on no line (owner 2026-12-15:
    // a deleted line left its tyre pointing at nothing).
    final held = [
      for (final i in items)
        if (i.fitted && i.carId == car && i.slot == b.id) i,
    ];
    if (held.isNotEmpty) {
      _commit([
        for (final i in held) (w) => w.update(itemsRef.doc(i.id), {'slot': ''}),
      ], what: 'Deleting ${b.name}');
    }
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
  Future<LinkSave> linkWishBudget(String car, WishItem w, Budget b) async {
    final r = await saveLinked(
      wishRef(car).doc(w.id),
      {'budget': b.id},
      kind: 'wish',
      car: car,
      before: w.data,
      update: true,
      what: 'Linking ${w.title}',
    );
    if (r.ok) {
      logChange(
        car,
        'Wishlist: ${w.title} linked to budget line ${b.item}',
        group: 'Wishlist',
      );
    }
    return r;
  }

  /// Deletes one wishlist item (the owner confirmed it) and logs it.
  void deleteWish(String car, WishItem w) {
    deleteDoc(wishRef(car), w.id);
    logChange(car, 'Wishlist: deleted ${w.title}', group: 'Wishlist');
  }

  // ---------------- maintenance review (ADR-5, ADR-8, Phase 5) ----------------

  /// Records wishlist item [w] as Work done: a new job linked to [maint],
  /// and the wish set Done with a link to it. One batch. When [w] holds
  /// costs paid ahead (owner 2026-12-19), they move to the job through
  /// the checked expense save (shares never above a cost), and only then
  /// leave the wish, so a cost is never linked twice.
  Future<SyncState> wishToWork(
    String car,
    WishItem w, {
    required String date,
    int? km,
    List<String> maint = const [],
    CostType type = CostType.maintenance,
    String src = 'review',
    bool fitParts = false,
  }) {
    final job = jobsRef(car).doc();
    // Its linked parts in hand, fitted by this work (owner 2026-12-21):
    // each carries its purchase share, unless the wish's own costs already
    // link that purchase (then it is counted once, on that line).
    final fit = fitParts
        ? wishPartsInHand(w, {for (final i in items) i.id: i}, car)
        : const <Item>[];
    final data = <String, dynamic>{
      'tarih': date,
      'title': w.title,
      'type': type.key,
      // Photos taken while it was planned or under way (owner 2026-12-15).
      if (w.photos.isNotEmpty) 'photos': w.photos,
      'lines': [for (final l in w.lines) l.toMap()],
      if (fit.isNotEmpty)
        'parts': [
          for (final (k, i) in fit.indexed)
            {'e': 'p${k + 1}', 'act': 'fitted', 'item': i.id},
        ],
      'maint': maint,
      'km': ?km,
      'note': [
        'From the wishlist${w.from.isEmpty ? '' : ' (${w.from})'}.',
        if (w.why.isNotEmpty) w.why,
        if (w.note.isNotEmpty) w.note,
      ].join(' '),
      'src': src,
      'wish': w.id,
      'ord': DateTime.now().millisecondsSinceEpoch,
    };
    final keys = outgoingLinks('job', car, data).keys.toSet();
    final Future<SyncState> s;
    if (w.lines.isNotEmpty || fit.isNotEmpty) {
      s = saveJobAllocated(car, data, id: job.id).then((r) async {
        if (!r.ok) {
          _onError(
            SyncError(
              'Recording ${w.title}',
              'Not recorded as Work done: ${r.message}',
            ),
          );
          return SyncState.failed;
        }
        await _commit([
          (b) => b.update(wishRef(car).doc(w.id), {
            'status': 'Done',
            'job': r.id,
            'lines': FieldValue.delete(),
          }),
        ], what: 'Recording ${w.title}');
        return r.pending ? SyncState.pending : SyncState.confirmed;
      });
    } else if (keys.isEmpty) {
      s = _commit([
        (b) => b.set(job, data),
        (b) =>
            b.update(wishRef(car).doc(w.id), {'status': 'Done', 'job': job.id}),
      ], what: 'Recording ${w.title}');
    } else {
      // Linked to maintenance items: they are checked on the server in the
      // same transaction (IV-01, strict offline linking).
      s =
          _linkResult(
            job.id,
            db.runTransaction((t) async {
              final p = await guardTargets(t, keys);
              if (p.isNotEmpty) return p;
              t.set(job, data);
              t.update(wishRef(car).doc(w.id), {
                'status': 'Done',
                'job': job.id,
              });
              return const <String>[];
            }),
            'Recording ${w.title}',
          ).then((r) {
            if (!r.ok) {
              _onError(SyncError('Recording ${w.title}', r.message));
              return SyncState.failed;
            }
            return r.pending ? SyncState.pending : SyncState.confirmed;
          });
    }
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

  /// Merges pasted job [pasted] into Excel job [excel] of [car] (same job
  /// twice, owner confirmed): its wording and whole record go into the
  /// Excel job ([mergeTwinUpdate]), whatever pointed at it (wishlist,
  /// library, maintenance ticks) points at the Excel job, and the pasted
  /// copy is removed. One batch.
  Future<SyncState> mergeJobTwin(String car, Job pasted, Job excel) =>
      mergeJobsInto(car, [pasted], excel, why: 'same job twice');

  /// Merges every job of [froms] into [into] (v0.29.5, several selected
  /// in Work done): each one's wording and whole record go into [into]
  /// ([mergeTwinUpdate], one after the other), links that pointed at them
  /// point at [into], and they are removed. One batch. Jobs with money
  /// lines or parts are skipped here, unless [linesMoved] says
  /// [mergeJobsChosen] already moved their money lines to [into].
  Future<SyncState> mergeJobsInto(
    String car,
    List<Job> froms,
    Job into, {
    String why = '',
    bool linesMoved = false,
  }) {
    final gone = [
      for (final f in froms)
        if (f.id != into.id &&
            f.parts.isEmpty &&
            (linesMoved || f.lines.isEmpty))
          f,
    ];
    if (gone.isEmpty) return Future.value(SyncState.confirmed);
    final ids = {for (final f in gone) f.id};
    final to = into.id;
    var cur = into;
    final update = <String, dynamic>{};
    for (final f in gone) {
      final u = mergeTwinUpdate(cur, f);
      update.addAll(u);
      cur = Job(to, {...cur.data, ...u});
    }
    final s = _commit([
      (b) => b.update(jobsRef(car).doc(to), update),
      for (final w in wishOf(car))
        if (ids.contains(w.job))
          (b) => b.update(wishRef(car).doc(w.id), {'job': to}),
      for (final l in library)
        if (l.jobs.any(ids.contains) &&
            (l.cars.isEmpty || l.cars.contains(car)))
          (b) => b.update(libraryRef.doc(l.id), {
            'jobs': [
              for (final j in l.jobs)
                if (!ids.contains(j)) j,
              if (!l.jobs.contains(to)) to,
            ],
          }),
      for (final m in maintOf(car))
        if (m.doneMoved.any((x) => ids.any((i) => x.endsWith('→$i'))))
          (b) => b.update(maintRef(car).doc(m.id), {
            'doneMoved': [
              for (final x in m.doneMoved)
                if (x.lastIndexOf('→') case final k
                    when k >= 0 && ids.contains(x.substring(k + 1)))
                  '${x.substring(0, k + 1)}$to'
                else
                  x,
            ],
          }),
      for (final f in gone) (b) => b.delete(jobsRef(car).doc(f.id)),
    ], what: 'Merging into ${into.title}');
    for (final f in gone) {
      logChange(
        car,
        'Work done: “${f.title}” merged into “${into.title}”'
        '${why.isEmpty ? '' : ' ($why)'}',
        group: 'Jobs',
      );
    }
    return s;
  }

  /// Marks [pasted] as not the same job as [excel]: the pair is no longer
  /// offered.
  Future<SyncState> notJobTwin(String car, Job pasted, Job excel) => _commit([
    (b) => b.update(jobsRef(car).doc(pasted.id), {
      'notSame': FieldValue.arrayUnion([excel.id]),
    }),
  ], what: 'Saving ${pasted.title}');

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

  /// Takes back [moved] ("entry→jobId") of [m]: the entry returns exactly
  /// as it was stored (a year-only date stays year-only). The Work done
  /// record made for it is deleted only when it is still as the move made
  /// it and nothing links to it (audit ARC-04); otherwise it stays and only
  /// loses the link to [m], and the reasons are returned.
  Future<(SyncState, List<String>)> undoMoveDone(
    String car,
    MaintItem m,
    String moved,
  ) async {
    final i = moved.lastIndexOf('→');
    final entry = moved.substring(0, i), jobId = moved.substring(i + 1);
    final j = jobsOf(car).where((x) => x.id == jobId).firstOrNull;
    var why = const <String>[];
    if (j != null && j.src == 'migrated') {
      final linkedFrom =
          wishOf(car).where((w) => w.job == jobId).length +
          library.where((l) => l.jobs.contains(jobId)).length +
          maintOf(car)
              .where(
                (x) =>
                    x.id != m.id &&
                    x.doneMoved.any((d) => d.endsWith('→$jobId')),
              )
              .length;
      why = keepMovedJobReasons(j, m, entry, linkedFrom: linkedFrom);
    }
    void logUndo(List<String> kept) => logChange(
      car,
      'Maintenance: ${m.item} ${entry.split('|').first} back as an older '
      'entry${kept.isEmpty ? '' : ' (Work done record kept: ${kept.join(', ')})'}',
      group: m.group.isEmpty ? 'Maintenance' : m.group,
    );
    Map<String, dynamic> tickBack() => {
      'done': FieldValue.arrayUnion([entry]),
      'doneMoved': FieldValue.arrayRemove([moved]),
    };
    if (j != null && j.src == 'migrated' && why.isEmpty) {
      // Looks untouched here; deleting it is checked on the server, in a
      // transaction, against edits and links from other devices (IV-04).
      final r = await protectedDelete(
        [
          DelTarget(
            ref: jobsRef(car).doc(jobId),
            key: refKey(XlKind.job, car, jobId),
            label: 'Work done ${j.title}',
            keep: (now) => keepMovedJobReasons(Job(jobId, now), m, entry),
            // The tick being undone points at it; the undo removes it.
            ignoreFrom: {sourceKey('maint', car, m.id)},
            alsoOnDelete: (t) => t.update(maintRef(car).doc(m.id), tickBack()),
          ),
        ],
        of: 'undo-move-done',
        what: 'Undo ${m.item}',
      );
      if (r.deleted.isNotEmpty) {
        logUndo(const []);
        return (SyncState.confirmed, const <String>[]);
      }
      if (r.unconfirmed > 0) return (SyncState.pending, const <String>[]);
      if (r.kept.isEmpty) {
        // Not checked on the server: a destructive undo is refused.
        return (
          SyncState.failed,
          [
            'nothing changed: undoing this needs a connection, to check '
                'the Work done record on the server (${r.error})',
          ],
        );
      }
      why = [
        for (final k in r.kept)
          k.contains(': ') ? k.substring(k.indexOf(': ') + 2) : k,
      ];
    }
    // The record stays: only the link to [m] goes, and the tick comes back.
    final s = await _commit([
      if (j != null)
        (b) => b.update(jobsRef(car).doc(jobId), {
          'maint': FieldValue.arrayRemove([m.id]),
        }),
      (b) => b.update(maintRef(car).doc(m.id), tickBack()),
    ], what: 'Undo ${m.item}');
    if (s != SyncState.failed) logUndo(why);
    return (s, why);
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

  /// Undoes a combine as [plan] says, with the conflicting fields in
  /// [revert] going back too (audit ARC-03). Both records are read again
  /// inside one transaction: when either changed after the plan was made,
  /// nothing is written and the result says so.
  Future<(SyncState, String)> undoCombine(
    String car,
    UndoCombinePlan plan, {
    Set<String> revert = const {},
  }) async {
    if (!plan.ok) return (SyncState.failed, plan.refused);
    final dropRef = wishRef(car).doc(plan.dropId);
    final keepRef = wishRef(car).doc(plan.keepId);
    var changed = false;
    final f = db.runTransaction((t) async {
      final k = await t.get(keepRef), d = await t.get(dropRef);
      if (!k.exists ||
          !d.exists ||
          !_sameMap(k.data()!, plan.keepNow) ||
          !_sameMap(d.data()!, plan.dropNow)) {
        changed = true;
        return;
      }
      t.set(keepRef, clean(plan.keepWith(revert)));
      t.set(dropRef, clean(plan.drop));
    });
    final (state, err) = await settle(
      f,
      wait: syncWait,
      onLateError: (e) => _onError(SyncError('Undoing the combine', e)),
    );
    if (state == SyncState.failed) {
      _onError(SyncError('Undoing the combine', err!));
      return (state, 'Not undone: $err');
    }
    if (changed) {
      return (
        SyncState.failed,
        'One of the two items changed while you were deciding. Nothing was '
            'undone; open it again.',
      );
    }
    final title = '${plan.drop['title'] ?? ''}';
    logChange(
      car,
      'Wishlist: combine of $title undone'
      '${revert.isEmpty ? '' : ' (also reverted: ${revert.join(', ')})'}'
      '${plan.conflicts.length > revert.length ? ' (later edits kept)' : ''}',
      group: 'Wishlist',
    );
    return (state, '');
  }

  static bool _sameMap(Map<String, dynamic> a, Map<String, dynamic> b) {
    for (final k in {...a.keys, ...b.keys}) {
      if (!sameValue(a[k], b[k])) return false;
    }
    return true;
  }

  /// Puts Work done [j] under wishlist job [parent] (owner 2026-12-21): the
  /// wishlist item recorded as [j] ([mine]) moves into [parent]; a record
  /// made outside the wishlist gets a Done item inside [parent], linked
  /// both ways, so the job's progress counts it. One batch.
  Future<SyncState> putJobUnderWish(
    String car,
    Job j,
    WishItem parent, {
    WishItem? mine,
  }) {
    final w = mine == null ? wishRef(car).doc() : wishRef(car).doc(mine.id);
    final s = _commit([
      if (mine != null)
        (b) => b.update(w, {'parent': parent.id})
      else ...[
        (b) => b.set(w, {
          'title': j.title,
          'parent': parent.id,
          'status': 'Done',
          'job': j.id,
          'need': parent.need,
          'must': parent.need == 'must',
          'src': 'job',
          'ord': DateTime.now().millisecondsSinceEpoch,
        }),
        (b) => b.update(jobsRef(car).doc(j.id), {'wish': w.id}),
      ],
    ], what: 'Putting ${j.title} under ${parent.title}');
    logChange(
      car,
      'Work done: ${j.title} is now part of ${parent.title}',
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

  /// Tidy up (owner 2026-12-18): adds [add] (stored need maps) to the
  /// parts planned-work item [w] needs, keeping the ones it has.
  Future<SyncState> addWishNeeds(
    String car,
    WishItem w,
    List<Map<String, dynamic>> add,
  ) {
    final s = _commit([
      (x) => x.update(wishRef(car).doc(w.id), {
        'needs': [for (final n in w.needs) n.toMap(), ...add],
      }),
    ], what: 'Adding parts to ${w.title}');
    logChange(
      car,
      'Wishlist: ${w.title} needs ${add.map((n) => n['name']).join(', ')}',
      group: 'Wishlist',
    );
    return s;
  }

  /// Tidy up: remembers that the owner answered suggestion [key] of [car]
  /// "not the same" (or "leave it"), so it is not offered again.
  Future<SyncState> dismissTidy(String car, String key) => _commit([
    (x) => x.update(carsRef.doc(car), {
      'tidyDismissed': FieldValue.arrayUnion([key]),
    }),
  ], what: 'Saving your answer');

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
      'Wishlist: project $name started with ${milestones.length} jobs',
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
      xlKeysRef(id),
    ];
    final refs = <String, DocumentReference<Map<String, dynamic>>>{};
    final urls = <String>{};
    void urlsOf(Map<String, dynamic>? m) {
      if (m == null) return;
      for (final k in ['photo', 'thumb', 'bay', 'url', 'orig', 'origThumb']) {
        if (m[k] is String) urls.add(m[k] as String);
      }
      if (m['specSheets'] is List) {
        for (final x in m['specSheets'] as List) {
          if (x is Map) urlsOf(x.cast<String, dynamic>());
        }
      }
    }

    final libIds = <String>{
      for (final l in library)
        if (l.cars.contains(id)) l.id,
    };
    try {
      final carDoc = await carsRef.doc(id).get();
      urlsOf(carDoc.data());
      // Library items of this car, also when the library is not loaded.
      final lq = await libraryRef.where('cars', arrayContains: id).get();
      libIds.addAll(lq.docs.map((d) => d.id));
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
      for (final x in buildAllOf(id)) buildRef(id).doc(x.id),
      for (final x in photosOf(id)) photosRef(id).doc(x.id),
      for (final x in notesOf(id)) notesRef(id).doc(x.id),
      for (final x in wishOf(id)) wishRef(id).doc(x.id),
      for (final x in carDocsOf(id)) docsRef(id).doc(x.id),
    ]) {
      refs[r.path] = r;
    }
    for (final x in photosOf(id)) {
      urls.addAll([x.url, x.thumb, x.orig, x.origThumb]);
    }
    for (final x in carDocsOf(id)) {
      urls.addAll([x.url, x.thumb]);
    }
    final at = DateTime.now().toIso8601String();
    final log = migrationsRef.doc();
    final ops = <void Function(WriteBatch)>[
      for (final r in refs.values) (b) => b.delete(r),
      // Library documents stay; they lose the link to this car but keep a
      // note of it (a document linked to no car shows as a general one).
      for (final lid in libIds)
        (b) => b.update(libraryRef.doc(lid), {
          'cars': FieldValue.arrayRemove([id]),
          'formerCars': FieldValue.arrayUnion([
            {'id': id, 'name': c?.title ?? '', 'deleted': at},
          ]),
        }),
      // The car itself last: while it is there, the deletion is unfinished.
      (b) => b.delete(carsRef.doc(id)),
    ];
    // The log first (audit IV-03), so a deletion that stops part way shows
    // in Data checks › Past runs, with what landed. It also records that
    // the car's files still need a cleanup (audit ARC-05).
    final n = batchesFor(ops.length);
    final logged = await _commit([
      (b) => b.set(log, {
        'kind': 'car-files',
        'at': at,
        'status': 'waiting',
        'car': id,
        'name': c?.title ?? '',
        'paths': [for (final u in urls) ?fs.pathOf(u)],
        'skipped': 0,
        'batches': n,
        'records': refs.length + 1,
      }),
    ], what: 'Deleting the car');
    if (logged == SyncState.failed) {
      return DeleteOutcome(logged, error: error);
    }
    var done = 0;
    final state = await _commitLogged(
      log,
      ops,
      what: 'Deleting the car',
      onBatch: (ok) => done += ok ? 1 : 0,
    );
    if (state == SyncState.failed) {
      return DeleteOutcome(
        state,
        error: error,
        recordCount: refs.length + 1,
        batchesDone: done,
        batches: n,
      );
    }
    if (state == SyncState.pending) {
      // Files go only once the server has the deletion (audit ARC-05).
      return DeleteOutcome(
        state,
        recordCount: refs.length + 1,
        filesKept:
            'The deletion has not reached the server yet, so its files are '
            'kept for now.',
      );
    }
    final (removed, left, kept) = await _cleanupLogged(log.id, id, fs, [
      for (final u in urls) ?fs.pathOf(u),
    ]);
    return DeleteOutcome(
      state,
      recordCount: refs.length + 1,
      filesRemoved: removed,
      filesLeft: left,
      filesKept: kept,
    );
  }

  /// Removes the files of deleted car [id] that no other record uses,
  /// after asking the server (audit ARC-05/12): the car must be gone there,
  /// and the library, the other cars and their photos and documents are
  /// read from the server, not from this device. If any of that fails,
  /// nothing is removed and the third value says why. Returns (removed,
  /// files that could not be removed, why nothing was removed).
  Future<(int, List<String>, String)> cleanupCarFiles(
    String id, {
    FileStore? files,
    List<String> referenced = const [],
  }) async {
    final fs = files ?? FirebaseFileStore();
    final Set<String> used;
    try {
      used = await _serverFilesInUse(fs, except: id);
    } on _StillThere {
      return (
        0,
        const <String>[],
        'The car is still on the server (its deletion has not reached it '
            'yet), so its files are kept.',
      );
    } catch (e) {
      return (
        0,
        const <String>[],
        'Could not ask the server which files other records use ($e), so '
            'the files are kept. Try again with a connection.',
      );
    }
    final (removed, left) = await removeCarFiles(
      fs,
      folder: carFolder(uid, id),
      referenced: referenced,
      usedElsewhere: {
        ...used,
        ..._filesInUse(fs, except: id),
      },
    );
    return (removed, left, '');
  }

  /// [cleanupCarFiles] for the run logged as [logId], which then records
  /// the outcome.
  Future<(int, List<String>, String)> _cleanupLogged(
    String logId,
    String id,
    FileStore fs,
    List<String> referenced,
  ) async {
    final r = await cleanupCarFiles(id, files: fs, referenced: referenced);
    final (removed, left, kept) = r;
    migrationsRef
        .doc(logId)
        .update({
          'status': kept.isNotEmpty
              ? 'waiting'
              : left.isEmpty
              ? 'done'
              : 'files left',
          'removed': FieldValue.increment(removed),
          'left': left,
          'reason': kept,
        })
        .catchError(_onError);
    return r;
  }

  /// Retries the file cleanup of a deleted car from its log entry (Data
  /// checks › Past runs).
  Future<(int, List<String>, String)> retryCarFiles(
    MigrationLog m, {
    FileStore? files,
  }) => _cleanupLogged(
    m.id,
    '${m.data['car'] ?? ''}',
    files ?? FirebaseFileStore(),
    m.paths,
  );

  /// Storage paths that records other than car [except] use, read from the
  /// server (audit ARC-12). Throws [_StillThere] when car [except] still
  /// exists on the server, and any read error as it is.
  Future<Set<String>> _serverFilesInUse(
    FileStore fs, {
    required String except,
  }) async {
    final cs = await serverGet(carsRef);
    if (cs.docs.any((d) => d.id == except)) throw _StillThere();
    final urls = <Object?>[];
    void add(Map<String, dynamic> m) {
      urls.addAll([
        m['photo'],
        m['thumb'],
        m['bay'],
        m['url'],
        m['orig'],
        m['origThumb'],
      ]);
      if (m['specSheets'] is List) {
        for (final x in m['specSheets'] as List) {
          if (x is Map) urls.addAll([x['url'], x['thumb']]);
        }
      }
    }

    for (final d in cs.docs) {
      add(d.data());
      for (final col in [photosRef(d.id), docsRef(d.id)]) {
        for (final x in (await serverGet(col)).docs) {
          add(x.data());
        }
      }
    }
    for (final x in (await serverGet(libraryRef)).docs) {
      add(x.data());
    }
    return {
      for (final u in urls)
        if (u is String && u.isNotEmpty) ?fs.pathOf(u),
    };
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
          for (final x in e.value) ...[x.url, x.thumb, x.orig, x.origThumb],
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

  /// Switches the sums to the garage's own rates and moves the garage
  /// settings out of the diecast app's folder (owner, 2026-12-08). The old
  /// shared table is not changed. Logged; [undoOwnRates] switches back.
  Future<SyncState> switchToOwnRates({required int days}) async {
    final at = DateTime.now().toIso8601String();
    return _commit([
      (b) => b.set(garageSettingsRef, {
        'ownRates': true,
        'currency': garageCurrency,
        'switchedAt': at,
      }, SetOptions(merge: true)),
      (b) => b.set(migrationsRef.doc(), {
        'kind': 'own-rates',
        'at': at,
        'status': 'done',
        'paths': ['rates/fx', 'garageSettings/main'],
        'skipped': 0,
        'days': days,
        'currency': garageCurrency,
      }),
    ], what: 'Switching to the garage\'s own rates');
  }

  /// Back to the old shared table (the own table is kept). Logged.
  Future<SyncState> undoOwnRates() {
    final at = DateTime.now().toIso8601String();
    return _commit([
      (b) => b.set(garageSettingsRef, {
        'ownRates': false,
        'switchedBack': at,
      }, SetOptions(merge: true)),
      (b) => b.set(migrationsRef.doc(), {
        'kind': 'own-rates-undo',
        'at': at,
        'status': 'done',
        'paths': ['garageSettings/main'],
        'skipped': 0,
      }),
    ], what: 'Switching back to the shared rates');
  }

  /// Saves the whole rate table [list]: into the garage's own table when
  /// [own] (default: whichever the sums use now). After the switch the old
  /// shared table is never written.
  void saveRates(List<Rate> list, {bool? own}) {
    final rows = [
      for (final r in list..sort((a, b) => a.date.compareTo(b.date)))
        {'d': r.date, 'u': r.usd, 'e': r.eur},
    ];
    ((own ?? ownRatesOn) ? ownRatesRef : metaRef('kur'))
        .set({'rows': rows})
        .catchError(_onError);
  }

  /// The table [own] selects (default: the one the sums use).
  List<Rate> ratesFor({bool? own}) => (own ?? ownRatesOn) ? ownRates : rates;

  /// Rates from [got] for days not saved yet. Never changes a saved day.
  int addMissingRates(List<Rate> got, {bool? own}) {
    final have = {for (final r in ratesFor(own: own)) r.date: r};
    var n = 0;
    for (final r in got) {
      if (have.containsKey(r.date)) continue;
      have[r.date] = r;
      n++;
    }
    if (n > 0) saveRates(have.values.toList(), own: own);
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

  /// What links to each Excel-owned record, across every car, the
  /// inventory, the shelf and the library (audit ARC-11). Keys: [refKey].
  Map<String, List<String>> incomingRefs() => incomingLinks(
    carIds: [for (final c in cars) c.id],
    costs: {
      for (final c in cars) c.id: [for (final x in costsOf(c.id)) x.data],
    },
    jobs: {
      for (final c in cars) c.id: [for (final x in jobsOf(c.id)) x.data],
    },
    wishes: {
      for (final c in cars) c.id: [for (final x in wishOf(c.id)) x.data],
    },
    maint: {
      for (final c in cars) c.id: [for (final x in maintOf(c.id)) x.data],
    },
    items: [for (final x in items) x.toMap()],
    shelf: [for (final x in shelf) x.data],
    library: [for (final x in library) x.data],
  );

  /// Why record [id] of kind [k] in car [carId] must not be deleted: what
  /// links to it; empty when nothing does.
  List<String> linkedFrom(String carId, XlKind k, String id) =>
      incomingRefs()[refKey(k, carId, id)] ?? const [];

  /// Runs after the server check of an import and before its writes. Tests
  /// use it to change records in that gap (audit BB-04).
  @visibleForTesting
  Future<void> Function()? beforeImportWrite;

  /// Runs at the start of each import transaction (part -1 = the car).
  /// Tests use it to make the server slow or refuse (audit BB-06).
  @visibleForTesting
  Future<void> Function(int part)? onImportTx;

  /// Something worth knowing that is not an error, e.g. a part of an
  /// import that was confirmed after the import screen gave up waiting.
  String? notice;

  /// Writes an Excel import into [carId], or into a new car when null, as
  /// [plan] and your [choices] say (audit RSK-01, ADR-2/3). Only the
  /// sheet's own fields are written; links, deals and notes set in the app
  /// stay. Nothing is deleted unless you chose it in the preview.
  ///
  /// [settings] is the car settings plan you reviewed; it is applied as
  /// shown, and a setting changed since is left out (audit BB-01).
  ///
  /// Checked against the server (audit BB-04): the car's records and what
  /// links to them are read from the server, never from this device's
  /// copy; when they cannot be read, nothing is written. The writes then go
  /// in transactions that read each record again and write it only when it
  /// is still as the preview showed it (a new record: when it does not
  /// exist yet); a record changed in between is left out with the rows that
  /// depend on it.
  Future<ImportOutcome> applyImport(
    ImportPlan p,
    ReimportPlan plan,
    ReimportChoices choices, {
    String? carId,
    String newName = '',
    String currency = 'USD',
    List<SettingPlan>? settings,
  }) async {
    final id = carId ?? carsRef.doc().id;
    final old = car(id);
    final reviewed = settings ?? settingsPlanFor(p, old);
    ImportOutcome stop(String why, {int written = 0}) => ImportOutcome.withKept(
      id,
      0,
      0,
      0,
      SyncState.failed,
      keptLinked: 0,
      skipped: [why],
      written: written,
      run: ImportRun.failed,
    );

    // 1. The records as the server has them (BB-04).
    final _ImportView view;
    try {
      view = carId == null ? _ImportView.empty() : await _importView(id);
    } catch (e) {
      _onError(SyncError('Checking the import', e));
      return stop(
        'Nothing was imported: the records could not be checked against '
        'the server ($e). Nothing in the app changed; run the import again '
        'when you are online.',
      );
    }
    // 2. Checked against them (audit ARC-15): rows changed since the
    // preview, undecided rows and the rows that depend on them are left out
    // and listed; the rest goes ahead.
    final ImportApply a = importApply(
      plan,
      choices,
      newId: () => carsRef.doc().id,
      current: (k, docId) => view.records[k]![docId],
      keyTaken: (k, key) =>
          view.records[k]!.values.any((d) => '${d['srcKey'] ?? ''}' == key),
    );
    final skipped = [...a.skipped];
    // Deleting only what nothing links to, on the server (audit ARC-11).
    final del = [
      for (final d in a.deletes)
        if (view.links[refKey(d.$1, id, d.$2)] == null) d,
    ];
    var keptLinked = a.deletes.length - del.length;

    await beforeImportWrite?.call();

    // 3. The car, its settings checked again in the transaction (BB-01).
    var stale = <String>[];
    var taken = <String, dynamic>{};
    var tags = <String>[];
    final carRef = carsRef.doc(id);
    final carTx = db.runTransaction((t) async {
      await onImportTx?.call(-1);
      final snap = await t.get(carRef);
      if (old == null && carId == null) {
        if (snap.exists) throw StateError('the new car id is taken');
        t.set(carRef, {
          'name': newName,
          'currency': currency,
          'status': CarStatus.garage.key,
          'ord': cars.fold<num>(0, (m, c) => c.ord > m ? c.ord : m) + 1,
          'faiz': ?p.faiz,
          'margin': ?p.margin,
          'stopaj': p.stopaj,
          'projects': p.projects,
          'importFile': p.fileName,
          'importedAt': todayStr(),
        });
        return (<String, dynamic>{}, <String>[], <String>[]);
      }
      if (!snap.exists) throw StateError('the car is not on the server');
      final now = snap.data()!;
      final (w, base, st) = settingsApply(reviewed, now, choices);
      final had = {
        for (final x in (now['projects'] as List?) ?? const []) '$x',
      };
      final newTags = [
        for (final x in p.projects)
          if (!had.contains(x)) x,
      ];
      // update, with one path per baseline field: only what changes is
      // touched (the other baselines and fields stay).
      t.update(carRef, {
        ...w,
        for (final MapEntry(:key, :value) in base.entries)
          'xlSettings.$key': value,
        'projects': {
          ...[for (final x in (now['projects'] as List?) ?? const []) '$x'],
          ...p.projects,
        }.toList(),
        'importFile': p.fileName,
        'importedAt': todayStr(),
      });
      return (w, st, newTags);
    });
    final (carState, carErr) = await settle(
      carTx.then((r) {
        (taken, stale, tags) = r;
      }),
      wait: syncWait * 3,
      onLateError: (e) => _onError(SyncError('Excel import', e)),
    );
    if (carState == SyncState.failed) {
      _onError(SyncError('Excel import', carErr!));
      return stop('Nothing was imported: $carErr. Nothing in the app changed.');
    }
    if (carState == SyncState.pending) {
      // No answer yet is not "nothing imported" (audit BB-06): the car's
      // part may still be saved. The records are not sent until it is.
      carTx.then(
        (_) => _notice(
          'Excel import of ${p.fileName}: the server has now confirmed the '
          'car settings. The records were not imported; run the import '
          'again.',
        ),
        onError: (Object e) => _notice(
          'Excel import of ${p.fileName}: the server refused it ($e). '
          'Nothing was saved; you can run the preview again.',
        ),
      );
      return ImportOutcome.withKept(
        id,
        0,
        0,
        0,
        SyncState.pending,
        keptLinked: 0,
        run: ImportRun.pending,
        skipped: [
          'Not confirmed yet: the server has not answered about the car '
              'settings. They may still be saved. No records were sent. Do '
              'not import again yet: wait until the app says the server '
              'answered, check the car, then run the preview again.',
        ],
      );
    }
    // The car's part is now confirmed by the server (audit BC-03): a new
    // car exists, settings taken from Excel are saved. Whatever happens to
    // the records, the result says so.
    final carSaved = [
      if (old == null && carId == null) 'the new car "$newName"',
      if (taken.isNotEmpty) 'car settings ${taken.keys.join(', ')}',
      if (tags.isNotEmpty) 'project tags ${tags.join(', ')}',
    ];
    for (final f in stale) {
      skipped.add(
        'Car setting $f: changed since the preview, not updated; run the '
        'import again to review it',
      );
    }

    // 4. The records, in transactions that read each one again (BB-04).
    CollectionReference<Map<String, dynamic>> col(XlKind k) => _xlRef(id, k);
    // Deletions go separately, protected (IV-01), after the writes.
    final ops = <(XlKind, String, XlWrite?)>[
      for (final w in a.writes) (w.kind, w.docId, w),
    ];
    final run = carsRef.doc().id; // this import, for source-key claims
    // Records that stand for a new row's key but were written before
    // claims existed (no claim yet), read from the server: they hold the
    // key as if claimed, so the row is not added twice (IV-02).
    final legacy = <String, List<String>>{}; // claim path -> record ids
    try {
      for (final w in a.writes) {
        final sk = '${w.data['srcKey'] ?? ''}';
        if (sk.isEmpty || a.expected[xlRecordKey(w.kind, w.docId)] != null) {
          continue;
        }
        final cpath = xlKeysRef(id).doc(claimIdOf(w.kind, sk)).path;
        if (legacy.containsKey(cpath)) continue;
        final q = await serverGet(col(w.kind).where('srcKey', isEqualTo: sk));
        legacy[cpath] = [for (final d in q.docs) d.id];
      }
    } catch (e) {
      _onError(SyncError('Excel import', e));
      return stop(
        'The records were not imported: the server could not be asked '
        'whether these rows already exist ($e). '
        '${carSaved.isEmpty ? 'Nothing in the app changed.' : 'Saved before that: ${carSaved.join(', ')}.'}',
      );
    }
    final lost = <String>{}; // records left out at save time
    var written = 0, deleted = 0;
    const size = 100;
    var state = SyncState.confirmed;
    for (var i = 0; i < ops.length; i += size) {
      final part = ops.skip(i).take(size).toList();
      final before = {...lost};
      final n = i ~/ size;
      final f = db.runTransaction((t) async {
        await onImportTx?.call(n);
        final out = <String>{};
        final why = <String>[];
        final snaps = [for (final o in part) await t.get(col(o.$1).doc(o.$2))];
        // Source-key claims (IV-02): the key each write stands for, and
        // the one an updated record stood for before, with their holders,
        // all read before any write.
        final claims = <String, Map<String, dynamic>?>{};
        final valid = <String, bool>{}; // record path -> stands for its key
        Future<void> readClaim(XlKind k, String key) async {
          if (key.isEmpty) return;
          final c = xlKeysRef(id).doc(claimIdOf(k, key));
          if (claims.containsKey(c.path)) return;
          final cs = await t.get(c);
          final ids = legacy[c.path] ?? const <String>[];
          claims[c.path] =
              cs.data() ??
              (ids.isEmpty
                  ? null
                  : {
                      'kind': k.name,
                      'key': key,
                      'record': ids.first,
                      'also': ids.skip(1).toList(),
                      'run': 'before-claims',
                    });
          for (final m in claimMembers(claims[c.path])) {
            final r = col(k).doc(m);
            if (valid.containsKey('${r.path}|$key')) continue;
            final ms = await t.get(r);
            valid['${r.path}|$key'] =
                ms.exists && recordKeyOf(k, ms.data()!) == key;
          }
        }

        for (final (j, (k, _, x)) in part.indexed) {
          await readClaim(k, '${x!.data['srcKey'] ?? ''}');
          final old = snaps[j].data();
          if (old != null) await readClaim(k, recordKeyOf(k, old));
        }
        Set<String> holders(XlKind k, String key, String cpath) => {
          for (final m in claimMembers(claims[cpath]))
            if (valid['${col(k).doc(m).path}|$key'] ?? false) m,
        };
        var w = 0;
        for (final (j, (k, docId, x)) in part.indexed) {
          final key = xlRecordKey(k, docId);
          final exp = a.expected[key];
          final s = snaps[j];
          final still = exp == null
              ? !s.exists
              : s.exists && _sameMap(s.data()!, exp);
          final dep = x!.deps.where(
            (k) => before.contains(k) || out.contains(k),
          );
          final label =
              '${xlSheet[k]} ${x.data['no'] ?? ''} '
              '${x.data['item'] ?? x.data['title'] ?? docId}';
          String? reason = !still
              ? 'changed while importing, after the check; run it again'
              : dep.isNotEmpty
              ? 'a record it links to was left out'
              : null;
          // The claim on the key this record will stand for.
          final sk = '${x.data['srcKey'] ?? ''}';
          final cpath = xlKeysRef(id).doc(claimIdOf(k, sk)).path;
          ClaimStep step = const ClaimKeep();
          if (reason == null && sk.isNotEmpty) {
            step = claimFor(
              k: k,
              key: sk,
              docId: docId,
              run: run,
              isNew: exp == null,
              separate: x.separate,
              claim: claims[cpath],
              valid: holders(k, sk, cpath),
            );
            if (step is ClaimTaken) {
              reason =
                  'this row was imported meanwhile (another device or run '
                  'holds its source key), so it is not added twice; run the '
                  'preview again';
            }
          }
          if (reason != null) {
            out.add(key);
            why.add('$label: $reason'.replaceAll(RegExp(r'\s+'), ' '));
            continue;
          }
          final data = {
            ...clean(x.data),
            'xl': x.data['xl'], // nulls kept: "Excel had no value"
          };
          if (exp == null) {
            t.set(col(k).doc(docId), data); // new: checked not to exist
          } else {
            // An existing record: only the sheet's fields are touched.
            t.update(col(k).doc(docId), {
              ...data,
              for (final f in x.clear) f: FieldValue.delete(),
            });
          }
          w++;
          if (step case ClaimSet(:final data)) {
            claims[cpath] = data;
            valid['${col(k).doc(docId).path}|$sk'] = true;
            t.set(db.doc(cpath), data);
          }
          // Renumbered: the key it stood for before is released, and its
          // other holders keep it.
          final was = s.exists ? recordKeyOf(k, s.data()!) : '';
          if (was.isNotEmpty && was != sk) {
            final wpath = xlKeysRef(id).doc(claimIdOf(k, was)).path;
            final c = claims[wpath];
            if (c != null && claimMembers(c).contains(docId)) {
              final next = claimWithout(c, docId, holders(k, was, wpath));
              claims[wpath] = next;
              next == null
                  ? t.delete(db.doc(wpath))
                  : t.set(db.doc(wpath), next);
            }
          }
        }
        return (out, why, w, 0);
      });
      final (s, err) = await settle(
        f.then((r) {
          lost.addAll(r.$1);
          skipped.addAll(r.$2);
          written += r.$3;
          deleted += r.$4;
        }),
        wait: syncWait * 3,
        onLateError: (e) => _onError(SyncError('Excel import', e)),
      );
      if (s != SyncState.confirmed) {
        state = s;
        final rest = ops.length - i - part.length;
        if (s == SyncState.failed) {
          _onError(SyncError('Excel import', err!));
          skipped.add(
            '${part.length} record(s) not written: the server refused '
            '($err).',
          );
        } else {
          // No answer is not "not written" (audit BB-06): it may land.
          f.then(
            (r) => _notice(
              'Excel import of ${p.fileName}: the server has now confirmed '
              '${r.$3 + r.$4} more record(s)'
              '${r.$1.isEmpty ? '' : ' (${r.$1.length} left out as changed)'}'
              '.',
            ),
            onError: (Object e) => _notice(
              'Excel import of ${p.fileName}: the server refused the part '
              'that had not answered ($e). Nothing of that part was saved; '
              'you can run the preview again.',
            ),
          );
          skipped.add(
            '${part.length} record(s) not confirmed yet: the server has not '
            'answered. They may still be saved; do not import again until '
            'the app says the server answered and you have checked the car.',
          );
        }
        if (rest > 0) {
          skipped.add(
            s == SyncState.failed
                ? '$rest record(s) not sent: the import stopped there. Run '
                      'it again to finish; the preview shows only what is '
                      'still different.'
                : '$rest record(s) not sent: the import stopped there. Do '
                      'not import again yet: wait until the app says the '
                      'server answered, check the car, then run the preview '
                      'again.',
          );
        }
        break;
      }
    }
    // 5. The deletions you ticked, protected against links made meanwhile
    // on another device (IV-01): only once the writes are confirmed.
    if (del.isNotEmpty && state != SyncState.confirmed) {
      skipped.add(
        '${del.length} deletion(s) not done: the import stopped before them',
      );
    } else if (del.isNotEmpty) {
      final r = await protectedDelete(
        [
          for (final (k, d) in del)
            DelTarget(
              ref: col(k).doc(d),
              key: refKey(k, id, d),
              label: _goneLabel(plan, k, d),
              xl: k,
              car: id,
              keep: (now) {
                final exp = a.expected[xlRecordKey(k, d)];
                return exp == null || _sameMap(now, exp)
                    ? const []
                    : ['changed since the preview, run it again'];
              },
            ),
        ],
        of: 'import-delete',
        what: 'Excel import of ${p.fileName}: deleting rows you ticked',
      );
      deleted += r.deleted.length;
      keptLinked += r.kept.where((x) => x.contains('used by')).length;
      for (final k in r.kept) {
        skipped.add('Kept: $k');
      }
      if (r.state != SyncState.confirmed) {
        state = r.state;
        skipped.add('Deleting the rows you ticked: ${r.message}');
      }
    }
    final rates = written + deleted == 0 && a.writes.isNotEmpty
        ? 0
        : addMissingRates(p.rates);
    if (old != null) {
      final added = plan.withStatus(RowStatus.added).length;
      logChange(
        id,
        'Excel import from ${p.fileName}: $written records added or '
        'updated ($added new rows in the sheet)'
        '${deleted == 0 ? '' : ', $deleted deleted (your choice)'}'
        '${keptLinked == 0 ? '' : ', $keptLinked kept because something '
                  'links to them now'}'
        '${skipped.isEmpty ? '' : ', ${skipped.length} left out (see '
                  'the import result)'}'
        '${taken.isEmpty ? '' : ', settings taken from Excel: '
                  '${taken.keys.join(', ')}'}',
      );
    }
    return ImportOutcome.withKept(
      id,
      p.costs.length,
      deleted,
      rates,
      state,
      keptLinked: keptLinked,
      skipped: skipped,
      written: written,
      saved: carSaved,
      run: switch (state) {
        SyncState.confirmed => ImportRun.confirmed,
        // Something is confirmed: records, or the car's own part (BC-03).
        _ when written + deleted > 0 || carSaved.isNotEmpty =>
          ImportRun.partial,
        SyncState.pending => ImportRun.pending,
        SyncState.failed => ImportRun.failed,
      },
    );
  }

  /// A row gone from the sheet, by its No and name, for messages.
  static String _goneLabel(ReimportPlan plan, XlKind k, String d) {
    final app =
        plan.rows.where((r) => r.kind == k && r.docId == d).firstOrNull?.app ??
        const {};
    return '${xlSheet[k]} ${app['no'] ?? ''} '
            '${app['item'] ?? app['title'] ?? d}'
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  void _notice(String text) {
    notice = text;
    notifyListeners();
  }

  /// The records of [car] an import writes, and what links to them, read
  /// from the server (audit BB-04). Throws when the server cannot be read.
  Future<_ImportView> _importView(String car) async {
    Future<Map<String, Map<String, dynamic>>> read(
      Query<Map<String, dynamic>> q,
    ) async => {for (final d in (await serverGet(q)).docs) d.id: d.data()};
    final costs = await read(costsRef(car));
    final budget = await read(budgetRef(car));
    final maint = await read(maintRef(car));
    final jobs = await read(jobsRef(car));
    final wish = await read(wishRef(car));
    final items = await read(itemsRef);
    final shelf = await read(shelfRef);
    final library = await read(libraryRef);
    return _ImportView(
      {
        XlKind.cost: costs,
        XlKind.budget: budget,
        XlKind.maint: maint,
        XlKind.job: jobs,
      },
      incomingLinks(
        carIds: [car],
        costs: {car: costs.values},
        jobs: {car: jobs.values},
        wishes: {car: wish.values},
        maint: {car: maint.values},
        items: items.values,
        shelf: shelf.values,
        library: [
          for (final l in library.values)
            if (((l['cars'] as List?) ?? const []).isEmpty ||
                ((l['cars'] as List?) ?? const []).contains(car))
              l,
        ],
      ),
    );
  }

  /// The car settings part of an import preview (audit ARC-09). The
  /// workbook holds no withholding rate, so withholding never changes on an
  /// existing car.
  List<SettingPlan> settingsPlanFor(ImportPlan p, Car? old) => settingsPlan(
    old?.data,
    {'faiz': p.faiz, 'margin': p.margin, 'stopaj': null},
  );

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
        'batches': batchesFor(steps.length),
      }),
    ], what: 'Migration log');
    if (logged == SyncState.failed) return logged;
    final state = await _commitLogged(log, [
      for (final s in steps)
        (b) => b.update(_xlRef(s.carId, s.kind).doc(s.docId), {
          'srcKey': s.srcKey,
          'fp': s.fp,
        }),
    ], what: 'Source keys');
    if (state != SyncState.failed) {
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

  /// Marks old spare part [p] as already in the inventory as [i] (matched
  /// by hand, owner 2026-12-15). Only this field of the old record changes;
  /// nothing is copied or deleted. '' clears it.
  Future<SyncState> matchSpare(SparePart p, Item? i) {
    final s = _commit([
      (b) => b.update(partsRef.doc(p.id), {
        'copiedTo': i?.id ?? FieldValue.delete(),
      }),
    ], what: 'Matching ${p.name}');
    final car = i?.carId.isNotEmpty == true ? i!.carId : p.carId;
    if (car.isNotEmpty) {
      logChange(
        car,
        i == null
            ? 'Old spare ${p.name}: match cleared'
            : 'Old spare ${p.name} is already in the inventory as ${i.name}',
        group: 'Inventory',
      );
    }
    return s;
  }

  /// Where [i] sits: its own location, or, fitted in a build sheet position
  /// without one, that position's (owner 2026-12-15).
  Map<String, String> locOfItem(Item i) {
    if (i.loc.isNotEmpty || !i.fitted || i.slot.isEmpty) return i.loc;
    final b = buildOf(i.carId).where((x) => x.id == i.slot).firstOrNull;
    return b == null
        ? i.loc
        : locOfPosition(
            system: b.system,
            unit: b.unit,
            name: b.name,
            position: b.position,
          );
  }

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
  }) async {
    final car = '${rows.isEmpty ? '' : rows.first['costCar'] ?? ''}';
    final keys = {for (final r in rows) ...outgoingLinks('item', '', r).keys};
    SyncState s;
    if (keys.isEmpty) {
      s = await _commit([
        for (final r in rows) (b) => b.set(itemsRef.doc(), clean(r)),
      ], what: 'New parts');
    } else {
      // Made from a purchase: the purchase is checked on the server in the
      // same transaction (IV-01, strict offline linking).
      final r = await _linkResult(
        '',
        db.runTransaction((t) async {
          final p = await guardTargets(t, keys);
          if (p.isNotEmpty) return p;
          for (final r in rows) {
            t.set(itemsRef.doc(), clean(r));
          }
          return const <String>[];
        }),
        'New parts',
      );
      if (!r.ok) {
        _onError(SyncError('New parts', r.message));
        return SyncState.failed;
      }
      s = r.pending ? SyncState.pending : SyncState.confirmed;
    }
    if (s != SyncState.failed && log.isNotEmpty && car.isNotEmpty) {
      logChange(car, log, group: 'Inventory');
    }
    return s;
  }

  /// Splits [i] into pieces named [names] (owner 2026-12-15: "Door handle,
  /// pair" -> LH + RH): [i] becomes the first piece, the rest are new
  /// records of the same purchase; the price share is divided, so the
  /// shares still add up to what [i] carried. One transaction, the
  /// purchase checked on the server (IV-01).
  Future<LinkSave> splitItem(Item i, List<String> names) async {
    final why = whyNotSplit(i);
    if (why.isNotEmpty || names.length < 2) {
      return LinkSave.refused(
        i.id,
        why.isEmpty ? 'Give at least two names' : 'Cannot split: $why.',
      );
    }
    final rows = splitRows(i, names, date: todayStr());
    final keys = outgoingLinks('item', '', rows.first).keys.toSet();
    final r = await _linkResult(
      '',
      db.runTransaction((t) async {
        final p = keys.isEmpty ? const <String>[] : await guardTargets(t, keys);
        if (p.isNotEmpty) return p;
        final cur = await t.get(itemsRef.doc(i.id));
        final now = cur.exists ? Item(i.id, cur.data()!) : null;
        if (now == null || whyNotSplit(now).isNotEmpty) {
          return ['${i.name} changed meanwhile'];
        }
        t.set(itemsRef.doc(i.id), clean(rows.first));
        for (final row in rows.skip(1)) {
          t.set(itemsRef.doc(), clean(row));
        }
        return const <String>[];
      }),
      'Splitting ${i.name}',
    );
    final car = i.costCar.isNotEmpty ? i.costCar : i.carId;
    if (r.ok && car.isNotEmpty) {
      logChange(
        car,
        'Part: ${i.name} split into ${names.join(', ')}',
        group: 'Inventory',
      );
    }
    return r;
  }

  /// Merges [gone] into [keep]: one part recorded twice (owner 2026-12-15,
  /// the Porsche battery as "Akü" and "Battery"). Every photo, build sheet
  /// position, Work done, planned work and library link to [gone] moves to
  /// [keep]; histories and notes are joined ([mergedItem]); [gone] is
  /// deleted. Purchases are never changed: totals come from the costs.
  Future<LinkSave> mergeItems(Item keep, Item gone) async {
    if (keep.id == gone.id) return LinkSave(keep.id);
    String sw(Object? x) => '$x' == gone.id ? keep.id : '$x';
    List<String> swap(List<String> ids) =>
        {for (final x in ids) sw(x)}.toList();
    final r = await _linkResult(
      keep.id,
      db.runTransaction((t) async {
        final p = await guardTargets(t, [itemKey(keep.id)]);
        if (p.isNotEmpty) return p;
        final g = await t.get(itemsRef.doc(gone.id));
        if (!g.exists) return ['${gone.name} no longer exists'];
        t.set(
          itemsRef.doc(keep.id),
          clean(mergedItem(keep, gone, date: todayStr())),
        );
        for (final c in cars) {
          for (final ph in photosOf(c.id)) {
            if (ph.parts.contains(gone.id)) {
              t.update(photosRef(c.id).doc(ph.id), {'parts': swap(ph.parts)});
            }
          }
          for (final b in buildOf(c.id)) {
            if (b.items.contains(gone.id)) {
              t.update(buildRef(c.id).doc(b.id), {'items': swap(b.items)});
            }
          }
          for (final j in jobsOf(c.id)) {
            final ps = (j.data['parts'] as List?) ?? const [];
            if (ps.any((x) => x is Map && x['item'] == gone.id)) {
              t.update(jobsRef(c.id).doc(j.id), {
                'parts': [
                  for (final x in ps)
                    if (x is Map && x['item'] == gone.id)
                      {...x, 'item': keep.id}
                    else
                      x,
                ],
              });
            }
          }
          for (final w in wishOf(c.id)) {
            final ns = (w.data['needs'] as List?) ?? const [];
            if (ns.any(
              (n) =>
                  n is Map &&
                  ((n['items'] as List?) ?? const []).contains(gone.id),
            )) {
              t.update(wishRef(c.id).doc(w.id), {
                'needs': [
                  for (final n in ns)
                    if (n is Map)
                      {
                        ...n,
                        if (n['items'] is List)
                          'items': swap([
                            for (final x in n['items'] as List) '$x',
                          ]),
                      }
                    else
                      n,
                ],
              });
            }
          }
        }
        for (final l in library) {
          if (l.parts.contains(gone.id)) {
            t.update(libraryRef.doc(l.id), {'parts': swap(l.parts)});
          }
        }
        t.delete(itemsRef.doc(gone.id));
        return const <String>[];
      }),
      'Merging ${gone.name} into ${keep.name}',
    );
    final car = keep.carId.isNotEmpty ? keep.carId : gone.carId;
    if (r.ok && car.isNotEmpty) {
      logChange(
        car,
        'Part: ${gone.name} merged into ${keep.name}',
        group: 'Inventory',
      );
    }
    return r;
  }

  /// Marks a purchase as not a physical part (labour, shipping, service),
  /// or clears that. Only this field changes; totals are not affected.
  void setCostInv(String car, String cost, String inv) =>
      costsRef(car)
          .doc(cost)
          .update({'inv': inv.isEmpty ? FieldValue.delete() : inv})
          .catchError(_onError);

  /// Links [i] to a purchase ('' unlinks). Only the link fields change.
  /// A new link is checked on the server first (IV-01).
  Future<LinkSave> linkItemToCost(
    Item i,
    String car,
    String cost, {
    double? unitCost,
    String pb = '',
  }) => saveLinked(
    itemsRef.doc(i.id),
    {
      'costCar': car,
      'cost': cost,
      'unitCost': unitCost ?? FieldValue.delete(),
      'pb': pb,
    },
    kind: 'item',
    car: '',
    before: i.toMap(),
    update: true,
    what: 'Linking ${i.name}',
  );

  /// Fits [i] into build sheet position [slot] of [car]: the item becomes
  /// Fitted on that car and the position lists it, in one batch.
  /// Moves event [id] of [i] to [date] (a reversal and the event again;
  /// owner 2026-12-15).
  /// Records when [i], fitted before part history existed, was fitted:
  /// a 'fitted' event at [date] on its car and position (owner 2026-12-15).
  Future<SyncState> recordFitDate(Item i, String date) {
    final s = _commit([
      (b) => b.update(itemsRef.doc(i.id), {
        'history': FieldValue.arrayUnion(
          handEvents(i, act: 'fitted', date: date, car: i.carId, slot: i.slot),
        ),
      }),
    ], what: 'Fitted date of ${i.name}');
    return s;
  }

  Future<SyncState> redatePartEvent(Item i, String id, String date) {
    final s = _commit([
      (b) => b.update(itemsRef.doc(i.id), {
        'history': FieldValue.arrayUnion(redateEvents(i, id, date)),
      }),
    ], what: 'Changing a date of ${i.name}');
    if (i.carId.isNotEmpty) {
      logChange(
        i.carId,
        'Part: ${i.name} date changed to ${date.isEmpty ? 'not known' : date}',
        group: 'Inventory',
      );
    }
    return s;
  }

  Future<SyncState> fitItem(
    Item i,
    String car,
    BuildItem? slot, {
    Map<String, String> loc = const {},
    String? date,
  }) {
    final old = i.slot.isEmpty ? null : i.slot;
    // A position gives a part with no location its location.
    if (loc.isEmpty && i.loc.isEmpty && slot != null) {
      loc = locOfPosition(
        system: slot.system,
        unit: slot.unit,
        name: slot.name,
        position: slot.position,
      );
    }
    final s = _commit([
      (b) => b.update(itemsRef.doc(i.id), {
        'carId': car,
        'state': 'Fitted',
        'slot': slot?.id ?? '',
        // Straight onto the car: off any assembly it was on.
        if (i.on.isNotEmpty) 'on': FieldValue.delete(),
        if (loc.isNotEmpty) 'loc': loc,
        // Stage 3: by hand, dated today, appended (R5).
        'history': FieldValue.arrayUnion(
          handEvents(
            i,
            act: 'fitted',
            date: date ?? todayStr(),
            car: car,
            slot: slot?.id ?? '',
          ),
        ),
      }),
      if (old != null && old != slot?.id && i.carId.isNotEmpty)
        (b) => b.update(buildRef(i.carId).doc(old), {
          'items': FieldValue.arrayRemove([i.id]),
        }),
      if (slot != null)
        (b) => b.update(buildRef(car).doc(slot.id), {
          'items': FieldValue.arrayUnion([i.id]),
        }),
      // An engine or gearbox brings the parts fitted on it.
      ..._carryOps(i, state: 'Fitted', car: car, fittedToCar: true, date: date),
    ], what: 'Fitting ${i.name}');
    logChange(
      car,
      'Part: ${i.name} fitted${slot == null ? '' : ' as ${slot.name}'}',
      group: 'Inventory',
    );
    return s;
  }

  /// Files spare [i] under build line [pos] of [car] without fitting it:
  /// the line says "a spare driveshaft for the V8", the item stays a spare.
  Future<SyncState> linkSpare(Item i, String car, BuildItem pos) {
    final s = _commit([
      (b) => b.update(buildRef(car).doc(pos.id), {
        'items': FieldValue.arrayUnion([i.id]),
      }),
    ], what: 'Linking ${i.name}');
    logChange(car, 'Part: ${i.name} linked to ${pos.name}', group: 'Inventory');
    return s;
  }

  /// Files [i], already fitted to [car] on no line, under line [pos]. Its
  /// history and dates stay as they are.
  Future<SyncState> fileFittedOn(Item i, String car, BuildItem pos) {
    final s = _commit([
      (b) => b.update(itemsRef.doc(i.id), {'slot': pos.id}),
      (b) => b.update(buildRef(car).doc(pos.id), {
        'items': FieldValue.arrayUnion([i.id]),
      }),
    ], what: 'Filing ${i.name}');
    logChange(car, 'Part: ${i.name} filed as ${pos.name}', group: 'Inventory');
    return s;
  }

  /// Undoes a fit made by mistake: [i] is a spare again (In stock, on no
  /// line) and its fitting is cancelled in its history, not deleted.
  Future<SyncState> undoFit(Item i) {
    final f = lastFitId(i);
    final s = _commit([
      (b) => b.update(itemsRef.doc(i.id), {
        'state': 'In stock',
        'slot': '',
        if (f.isNotEmpty)
          'history': FieldValue.arrayUnion([
            partEvent(
              id: 'r${DateTime.now().microsecondsSinceEpoch}',
              act: 'reversed',
              date:
                  '${i.history.firstWhere((m) => m['id'] == f)['date'] ?? ''}',
              corrects: f,
            ),
          ]),
      }),
      if (i.slot.isNotEmpty && i.carId.isNotEmpty)
        (b) => b.update(buildRef(i.carId).doc(i.slot), {
          'items': FieldValue.arrayRemove([i.id]),
        }),
    ], what: 'Back to spares: ${i.name}');
    if (i.carId.isNotEmpty) {
      logChange(
        i.carId,
        'Part: ${i.name} back to spares (fitted by mistake)',
        group: 'Inventory',
      );
    }
    return s;
  }

  /// Makes [i] a spare linked to off-car line [pos] (owner 2026-12-17):
  /// In stock, still on the line, its fitting cancelled in its history with
  /// a note. Purchase, cost, photos and where it is kept stay.
  Future<SyncState> spareOnLine(Item i, String car, BuildItem pos) {
    final f = i.fitted ? lastFitId(i) : '';
    final s = _commit([
      (b) => b.update(itemsRef.doc(i.id), {
        'state': 'In stock',
        'slot': '',
        if (f.isNotEmpty)
          'history': FieldValue.arrayUnion([
            partEvent(
              id: 'r${DateTime.now().microsecondsSinceEpoch}',
              act: 'reversed',
              date:
                  '${i.history.firstWhere((m) => m['id'] == f)['date'] ?? ''}',
              corrects: f,
              note: 'marked fitted by mistake: a spare for ${pos.name}',
            ),
          ]),
      }),
      (b) => b.update(buildRef(car).doc(pos.id), {
        'items': FieldValue.arrayUnion([i.id]),
      }),
    ], what: 'Spare: ${i.name}');
    logChange(
      car,
      'Part: ${i.name} is a spare for ${pos.name}, not on the car',
      group: 'Inventory',
    );
    return s;
  }

  /// Line [pos] is on the car after all: Installed (owner 2026-12-17).
  Future<SyncState> lineOnCar(String car, BuildItem pos) {
    final s = _commit([
      (b) =>
          b.update(buildRef(car).doc(pos.id), {'place': 'Fitted', 'fate': ''}),
    ], what: 'Installed: ${pos.name}');
    logChange(car, '${pos.name} is on the car (Installed)', group: pos.unit);
    return s;
  }

  /// Undoes [linkSpare].
  Future<SyncState> unlinkSpare(Item i, String car, BuildItem pos) => _commit([
    (b) => b.update(buildRef(car).doc(pos.id), {
      'items': FieldValue.arrayRemove([i.id]),
    }),
  ], what: 'Unlinking ${i.name}');

  /// Takes [i] off: it gets [state] (Removed, In stock, For sale, Sold…),
  /// leaves its position, and goes back to the workshop when [toWorkshop].
  Future<SyncState> unfitItem(
    Item i, {
    String state = 'Removed',
    bool toWorkshop = false,
    bool history = true,
    String? date,
  }) {
    final s = _commit([
      (b) => b.update(itemsRef.doc(i.id), {
        'state': state,
        'slot': '',
        if (i.on.isNotEmpty) 'on': FieldValue.delete(),
        if (toWorkshop) 'carId': '',
        if (history && i.fitted)
          'history': FieldValue.arrayUnion(
            handEvents(
              i,
              act: 'removed',
              date: date ?? todayStr(),
              car: i.carId,
              state: state,
            ),
          ),
      }),
      if (i.slot.isNotEmpty && i.carId.isNotEmpty)
        (b) => b.update(buildRef(i.carId).doc(i.slot), {
          'items': FieldValue.arrayRemove([i.id]),
        }),
      // The parts on it leave with it (an engine taken out keeps its
      // alternator); a page edit carries them itself (history false).
      if (history)
        ..._carryOps(
          i,
          state: state,
          car: toWorkshop ? '' : i.carId,
          date: date,
        ),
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

  /// The writes that carry every part fitted on assembly [a] along when
  /// [a] ends in [state] on [car] ('' = the workshop): each stays fitted
  /// on it, or, when [a] is sold, scrapped or lost, goes the same way
  /// (lib/assembly.dart). Each gets a dated 'carried' event.
  List<void Function(WriteBatch)> _carryOps(
    Item a, {
    required String state,
    required String car,
    bool fittedToCar = false,
    String? date,
  }) {
    final day = date ?? todayStr();
    final note = carriedNote(
      a.name,
      state,
      carName: this.car(car)?.title ?? '',
      fittedToCar: fittedToCar,
    );
    final stamp = DateTime.now().microsecondsSinceEpoch;
    return [
      for (final (k, (x, onId)) in allPartsOn(a.id, items).indexed)
        (b) {
          final ev = carriedEvent(
            id: 'c$stamp$k',
            date: day,
            state: state,
            car: car,
            onId: onId,
            note: note,
          );
          final s = carriedState(state, car, onId);
          b.update(itemsRef.doc(x.id), {
            'state': s.state,
            'carId': s.car,
            'slot': '',
            'on': s.on,
            'history': FieldValue.arrayUnion([
              if (x.history.isEmpty) baselineOf(x, today: day),
              {...ev, 'by': 'hand'},
            ]),
          });
        },
    ];
  }

  /// Carries the parts on [a] along after its state or car was changed on
  /// its page (lib/assembly.dart). Nothing to do when none are on it.
  Future<SyncState> carryPartsOn(
    Item a, {
    required String state,
    required String car,
  }) {
    final ops = _carryOps(
      a,
      state: state,
      car: car,
      fittedToCar: state == 'Fitted' && car.isNotEmpty,
    );
    if (ops.isEmpty) return Future.value(SyncState.confirmed);
    return _commit(ops, what: 'Parts on ${a.name}');
  }

  /// Fits [part] onto [assembly] (owner 2026-12-15: the alternator onto
  /// the SBF 302 V8 in stock): Fitted, on the assembly, with its car; off
  /// any build sheet position; a dated event. Parts on [part] follow it.
  Future<SyncState> fitItemOn(Item part, Item assembly, {String? date}) {
    final why = whyNotFitOn(part, assembly, items);
    if (why.isNotEmpty) {
      _onError(SyncError('Fitting ${part.name}', why));
      return Future.value(SyncState.failed);
    }
    final car = assembly.carId;
    final s = _commit([
      (b) => b.update(itemsRef.doc(part.id), {
        'carId': car,
        'state': 'Fitted',
        'slot': '',
        'on': assembly.id,
        'history': FieldValue.arrayUnion(
          handEvents(
            part,
            act: 'fitted',
            date: date ?? todayStr(),
            car: car,
            on: assembly.id,
          ),
        ),
      }),
      if (part.slot.isNotEmpty && part.carId.isNotEmpty)
        (b) => b.update(buildRef(part.carId).doc(part.slot), {
          'items': FieldValue.arrayRemove([part.id]),
        }),
      if (car != part.carId)
        ..._carryOps(
          part,
          state: 'Fitted',
          car: car,
          fittedToCar: onCarNow(assembly, {for (final i in items) i.id: i}),
          date: date,
        ),
    ], what: 'Fitting ${part.name} on ${assembly.name}');
    for (final c in {car, part.carId}) {
      if (c.isNotEmpty) {
        logChange(
          c,
          'Part: ${part.name} fitted on ${assembly.name}',
          group: 'Inventory',
        );
      }
    }
    return s;
  }

  /// Moves spare parts [list] of a car being sold to the workshop (owner
  /// 2026-12-08: the V8 stays in the garage when the Mustang goes). Only
  /// where they are changes; their purchase stays with the car. Each part
  /// gets a dated history event.
  Future<SyncState> moveSparesToWorkshop(List<Item> list, String date) {
    final s = _commit([
      for (final i in list)
        (b) => b.update(itemsRef.doc(i.id), {
          'carId': '',
          'slot': '',
          'history': FieldValue.arrayUnion(
            handEvents(i, act: 'state', date: date, state: i.state, car: ''),
          ),
        }),
      for (final i in list)
        ..._carryOps(i, state: i.state, car: '', date: date),
    ], what: 'Moving spare parts to the workshop');
    for (final car in {for (final i in list) i.carId}) {
      if (car.isEmpty) continue;
      logChange(
        car,
        'Sold: ${list.where((i) => i.carId == car).length} spare part(s) '
        'moved to the workshop',
        group: 'Inventory',
      );
    }
    return s;
  }

  /// What happens to each spare part of car [car] when it is sold (owner
  /// 2026-12-08, asked per part): [withCar] go with the car to the new
  /// owner (state Sold); [moveCost] stay in the garage and their purchase
  /// share moves to the garage: a garage cost of kind Parts dated like the
  /// purchase, marked `from`, which the car's totals take off again. The
  /// purchase itself stays in the car's ledger as it was paid. Parts
  /// without a known purchase share only move. One batch, logged without
  /// amounts.
  Future<SyncState> sellSpares(
    Car car, {
    List<Item> withCar = const [],
    List<Item> stay = const [],
    List<Item> moveCost = const [],
    required String date,
  }) {
    final writes = <void Function(WriteBatch)>[];
    for (final i in withCar) {
      writes.add(
        (b) => b.update(itemsRef.doc(i.id), {
          'state': 'Sold',
          'slot': '',
          'history': FieldValue.arrayUnion(
            handEvents(i, act: 'state', date: date, state: 'Sold', car: car.id),
          ),
        }),
      );
      writes.addAll(_carryOps(i, state: 'Sold', car: car.id, date: date));
    }
    final purchases = {for (final c in costsOf(car.id)) c.id: c};
    var moved = 0;
    for (final i in [...stay, ...moveCost]) {
      final buy = purchases[i.cost];
      final share = i.unitCost;
      final toGarage =
          moveCost.contains(i) &&
          i.costCar == car.id &&
          buy != null &&
          share != null &&
          share > 0;
      final gid = toGarage ? gcostsRef.doc().id : '';
      if (toGarage) {
        moved++;
        writes.add(
          (b) => b.set(gcostsRef.doc(gid), {
            'item': '${i.name} (from ${car.title})',
            'kind': 'Parts',
            'tutar': share,
            'pb': i.pb.isEmpty ? buy.pb : i.pb,
            'tarih': buy.tarih,
            'until': '',
            'note': 'Moved from ${car.title} when it was sold ($date).',
            'from': {'car': car.id, 'cost': buy.id, 'item': i.id, 'date': date},
          }),
        );
      }
      writes.add(
        (b) => b.update(itemsRef.doc(i.id), {
          'carId': '',
          'slot': '',
          if (toGarage) ...{
            'costCar': garageLedger,
            'cost': gid,
            'xfer': {'car': car.id, 'cost': buy.id, 'date': date},
          },
          'history': FieldValue.arrayUnion(
            handEvents(i, act: 'state', date: date, state: i.state, car: ''),
          ),
        }),
      );
      writes.addAll(_carryOps(i, state: i.state, car: '', date: date));
    }
    final st = _commit(writes, what: 'Spare parts of ${car.title}');
    logChange(
      car.id,
      'Sold: ${withCar.length} spare part(s) went with the car, '
      '${stay.length + moveCost.length} stayed in the garage'
      '${moved > 0 ? ' ($moved with their cost moved to the garage)' : ''}',
      group: 'Inventory',
    );
    return st;
  }

  /// Copies spare parts of the old list into the inventory with the same
  /// ids (ADR-1). The old records are not changed. Logged, with what each
  /// copy looked like, so an undo can tell later changes (audit ARC-07).
  /// A part already in the inventory is never overwritten (audit ARC-13).
  Future<(SyncState, List<String>)> copySpareParts(List<SparePart> list) {
    final today = todayStr();
    final data = {for (final p in list) p.id: clean(spareToItem(p, today))};
    return _copyRun(
      kind: 'spare-copy',
      col: itemsRef,
      prefix: 'inventory/',
      data: data,
      what: 'Copying spare parts',
    );
  }

  /// Creates the records in [data] in [col] (same ids) unless one already
  /// exists, in transactions of 200 that each re-read their ids first
  /// (audit ARC-13), so a stale preview or a second run never overwrites.
  /// The run is logged first, with a snapshot of each record, and each
  /// transaction records its number in the log (audit ARC-08). Returns the
  /// state and the ids left out because they already existed.
  Future<(SyncState, List<String>)> _copyRun({
    required String kind,
    required CollectionReference<Map<String, dynamic>> col,
    required String prefix,
    required Map<String, Map<String, dynamic>> data,
    required String what,
    Map<String, dynamic> extra = const {},
    int skipped = 0,
  }) async {
    const size = 200;
    final ids = data.keys.toList();
    final chunks = (ids.length + size - 1) ~/ size;
    final log = migrationsRef.doc();
    final logged = await _commit([
      (b) => b.set(log, {
        'kind': kind,
        'at': DateTime.now().toIso8601String(),
        'status': 'running',
        ...extra,
        'paths': [for (final id in ids) '$prefix$id'],
        'skipped': skipped,
        'batches': chunks,
        'snap': data,
      }),
    ], what: 'Migration log');
    if (logged == SyncState.failed) return (logged, const <String>[]);
    final clashes = <String>[];
    Object? firstErr;
    final futures = <Future<bool>>[];
    for (var i = 0; i < chunks; i++) {
      final part = ids.skip(i * size).take(size).toList();
      final n = i;
      futures.add(
        db
            .runTransaction((t) async {
              await onCopyChunk?.call(n);
              final have = <String>[];
              for (final id in part) {
                if ((await t.get(col.doc(id))).exists) have.add(id);
              }
              for (final id in part) {
                if (!have.contains(id)) t.set(col.doc(id), data[id]!);
              }
              t.update(log, {
                'ok': FieldValue.arrayUnion([n]),
                if (have.isNotEmpty) 'clashes': FieldValue.arrayUnion(have),
              });
              return have;
            })
            .then(
              (have) {
                clashes.addAll(have);
                return true;
              },
              onError: (Object e) {
                firstErr ??= e;
                log
                    .update({
                      'failed': FieldValue.arrayUnion([n]),
                    })
                    .catchError(_onError);
                return false;
              },
            ),
      );
    }
    final (state, _) = await settle(
      Future.wait(futures).then((r) {
        if (r.contains(false)) throw firstErr ?? StateError('not copied');
      }),
      wait: syncWait,
      onLateError: (e) => _onError(SyncError(what, e)),
    );
    if (state == SyncState.failed) _onError(SyncError(what, firstErr!));
    return (state, clashes);
  }

  /// Takes back a spare-part copy (audit ARC-07): deletes only the copies
  /// that are as the copy made them and that nothing links to. The others
  /// stay and are returned with the reason. The old spare parts were never
  /// changed.
  Future<(SyncState, List<String>)> undoSpareCopy(MigrationLog m) async {
    final day = m.at.length >= 10 ? m.at.substring(0, 10) : todayStr();
    final del = <String>[];
    final kept = <String>[];
    for (final p in m.paths) {
      if (!p.startsWith('inventory/') && !p.startsWith('items/')) continue;
      final id = p.split('/').last;
      final it = item(id);
      if (it == null) continue; // already gone
      final old = parts.where((x) => x.id == id).firstOrNull;
      final snap =
          m.snap[id] ?? (old == null ? null : clean(spareToItem(old, day)));
      final why = <String>[
        if (snap == null || !_sameMap(Item(id, snap).toMap(), it.toMap()))
          'changed since the copy',
        if (_itemLinked(id)) 'linked from a car record',
      ];
      if (why.isEmpty) {
        del.add(id);
      } else {
        kept.add('${it.name}: ${why.join(', ')}');
      }
    }
    final state = await _commit([
      for (final id in del) (b) => b.delete(itemsRef.doc(id)),
    ], what: 'Undo spare part copy');
    if (state != SyncState.failed) {
      migrationsRef
          .doc(m.id)
          .update({
            'status': kept.isEmpty
                ? 'undone'
                : 'partly undone (${kept.length} kept)',
            if (kept.isNotEmpty) 'kept': kept,
          })
          .catchError(_onError);
    }
    return (state, kept);
  }

  /// A build sheet line, a photo or a library item points at item [id].
  bool _itemLinked(String id) =>
      build.values.any((l) => l.any((b) => b.items.contains(id))) ||
      photos.values.any((l) => l.any((x) => x.parts.contains(id))) ||
      library.any((l) => l.parts.contains(id));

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
  // ---------------- documents into the library (ADR-9, Phase 4b) ----------------

  /// Copies one car's own documents into the library (same ids, same
  /// files, every field kept). Logged first so it can be undone.
  Future<(SyncState, List<String>)> runDocCopy(DocCopyPlan p) async {
    final r = await _copyRun(
      kind: 'docs-to-library',
      col: libraryRef,
      prefix: 'library/',
      data: {
        for (final MapEntry(:key, :value) in p.toCopy.entries)
          key: clean(value),
      },
      what: 'Copying documents to the library',
      extra: {'car': p.carId},
      skipped: p.clashes.length,
    );
    final (state, clashes) = r;
    if (state != SyncState.failed) {
      logChange(
        p.carId,
        'Data check: ${p.toCopy.length - clashes.length} documents copied '
        'into the garage library (same ids and files)'
        '${clashes.isEmpty ? '' : '; ${clashes.length} left out because '
                  'the library already had that id'}',
        group: 'Documents',
      );
    }
    return r;
  }

  /// Takes back a copy run (audit ARC-07): deletes only the library
  /// copies that still point back to a car document that is still there,
  /// are linked to that one car only, are as the copy made them, and are
  /// not used as evidence. The others stay and are returned with the
  /// reason. The car documents were never touched by the copy, so the
  /// removed ones show again.
  Future<(SyncState, List<String>)> undoDocCopy(MigrationLog m) async {
    final lib = {for (final l in library) l.id: l};
    final car = '${m.data['car'] ?? ''}';
    final del = <String>[];
    final kept = <String>[];
    for (final p in m.paths) {
      if (!p.startsWith('library/')) continue;
      final l = lib[p.substring(8)];
      if (l == null) continue; // already gone
      final legacyCar = l.legacy.split('/').length == 4
          ? l.legacy.split('/')[1]
          : '';
      final oldDoc = legacyCar.isEmpty
          ? null
          : carDocsOf(legacyCar).where((d) => d.id == l.id).firstOrNull;
      final snap =
          m.snap[l.id] ??
          (oldDoc == null
              ? null
              : {
                  ...oldDoc.data,
                  'cars': [legacyCar],
                  'legacy': l.legacy,
                });
      final why = <String>[
        if (!l.legacy.startsWith('garage/')) 'not a copy',
        if (oldDoc == null)
          'the old car record is gone, so this is the only one',
        if (l.cars.length != 1 || (car.isNotEmpty && l.cars.first != car))
          'linked to another car',
        if (snap == null || !_sameMap(snap, l.data)) 'edited since the copy',
        if (_libUsedAsEvidence(l.id)) 'used as evidence',
      ];
      if (why.isEmpty) {
        del.add(l.id);
      } else {
        kept.add('${l.name}: ${why.toSet().join(', ')}');
      }
    }
    // Deleting is checked on the server, in transactions, against edits,
    // second cars, evidence and job links made on other devices (IV-05).
    // Where no snapshot can show a copy is untouched, the old car record
    // is read from the server and the copy is kept if it differs.
    final serverOld = <String, Map<String, dynamic>>{};
    final legacyCars = {
      for (final id in del)
        if (lib[id]!.legacy.split('/').length == 4)
          lib[id]!.legacy.split('/')[1],
    };
    try {
      for (final c in legacyCars) {
        for (final d in (await serverGet(docsRef(c))).docs) {
          serverOld['$c/${d.id}'] = d.data();
        }
      }
    } catch (e) {
      if (del.isNotEmpty) {
        return (
          SyncState.failed,
          [
            ...kept,
            'Nothing was undone: this needs a connection, to check the '
                'copies on the server ($e)',
          ],
        );
      }
    }
    final r = await protectedDelete(
      [
        for (final id in del)
          DelTarget(
            ref: libraryRef.doc(id),
            key: libKey(id),
            label: lib[id]!.name,
            keep: (now) {
              final legacy = '${now['legacy'] ?? ''}';
              final cs = [for (final c in (now['cars'] as List?) ?? []) '$c'];
              final lc = legacy.split('/').length == 4
                  ? legacy.split('/')[1]
                  : '';
              final old = serverOld['$lc/$id'];
              final snap =
                  m.snap[id] ??
                  (old == null
                      ? null
                      : {
                          ...old,
                          'cars': [lc],
                          'legacy': legacy,
                        });
              return [
                if (!legacy.startsWith('garage/')) 'not a copy',
                if (old == null)
                  'the old car record is gone, so this is the only one',
                if (cs.length != 1 || (car.isNotEmpty && cs.first != car))
                  'linked to another car',
                if (snap == null || !_sameMap(snap, now))
                  'edited since the copy',
              ];
            },
          ),
      ],
      of: 'undo-doc-copy',
      what: 'Undo the document copy',
    );
    kept.addAll(r.kept);
    if (r.state == SyncState.failed && r.nothingDeleted && del.isNotEmpty) {
      return (
        SyncState.failed,
        [...kept, if (r.kept.isEmpty) 'Nothing was undone: ${r.error}'],
      );
    }
    final state = r.state;
    if (state != SyncState.failed || !r.nothingDeleted) {
      migrationsRef
          .doc(m.id)
          .update({
            'status': kept.isEmpty
                ? 'undone'
                : 'partly undone (${kept.length} kept)',
            if (kept.isNotEmpty) 'kept': kept,
          })
          .catchError(_onError);
    }
    return (state, kept);
  }

  /// A Factory vs now line of any car names library item [id] as evidence.
  bool _libUsedAsEvidence(String id) =>
      cars.any((c) => c.spec.any((l) => l.evidence.contains('lib:$id')));

  /// Car document records that have a library copy pointing back at them.
  List<CarDoc> copiedCarDocs(String car) {
    final lib = {for (final l in library) l.id: l};
    return [
      for (final d in carDocsOf(car))
        if (lib[d.id]?.legacy == legacyDocPath(car, d.id)) d,
    ];
  }

  /// Second, separate step: removes the old car document records that are
  /// already copied, but only those whose fields still equal the library
  /// copy's (its car links and origin aside, audit ARC-13). Differing ones
  /// stay and are returned by name. Files are not touched (the library
  /// uses them).
  Future<(SyncState, List<String>)> removeCopiedCarDocs(String car) async {
    final lib = {for (final l in library) l.id: l};
    final old = <CarDoc>[], kept = <String>[];
    for (final d in copiedCarDocs(car)) {
      final copy = {...lib[d.id]!.data}
        ..remove('cars')
        ..remove('legacy');
      if (_sameMap(copy, d.data)) {
        old.add(d);
      } else {
        kept.add(d.title.isEmpty ? d.kind : d.title);
      }
    }
    final state = await _commit([
      for (final d in old) (b) => b.delete(docsRef(car).doc(d.id)),
    ], what: 'Removing the old document records');
    if (state != SyncState.failed && old.isNotEmpty) {
      logChange(
        car,
        'Data check: ${old.length} old document records removed (the '
        'library copies stay)'
        '${kept.isEmpty ? '' : '; ${kept.length} kept because they differ '
                  'from their library copy'}',
        group: 'Documents',
      );
    }
    return (state, kept);
  }

  /// Writes [ops] in batches of 400. Each batch is atomic; a run over 400
  /// writes is not (audit ARC-08): use [_commitLogged] for those that
  /// need a record of which batches landed.
  Future<SyncState> _commit(
    List<void Function(WriteBatch)> ops, {
    String what = 'Saving',
  }) async {
    final futures = <Future<void>>[];
    for (var i = 0; i * 400 < ops.length; i++) {
      final b = db.batch();
      for (final op in ops.skip(i * 400).take(400)) {
        op(b);
      }
      futures.add(commitBatch(b, i));
    }
    final (state, err) = await settle(
      Future.wait(futures),
      wait: syncWait,
      onLateError: (e) => _onError(SyncError(what, e)),
    );
    if (err != null) _onError(SyncError(what, err));
    return state;
  }

  /// Writes [ops] for the run logged at [log] (audit ARC-08). Every batch
  /// also adds its number to the log's `ok` list in that same batch, so the
  /// log shows on the server which batches landed, also after a restart or
  /// when the batch was sent hours later; a rejected batch adds its number
  /// to `failed`. [MigrationLog.state] reads done / pending / partial /
  /// failed from these. Runs over 400 writes are not atomic across batches.
  Future<SyncState> _commitLogged(
    DocumentReference<Map<String, dynamic>> log,
    List<void Function(WriteBatch)> ops, {
    required String what,
    void Function(bool ok)? onBatch,
  }) async {
    final futures = <Future<bool>>[];
    Object? firstErr;
    for (var i = 0; i * 400 < ops.length; i++) {
      final b = db.batch();
      for (final op in ops.skip(i * 400).take(400)) {
        op(b);
      }
      b.update(log, {
        'ok': FieldValue.arrayUnion([i]),
      });
      final n = i;
      futures.add(
        commitBatch(b, n).then(
          (_) {
            onBatch?.call(true);
            return true;
          },
          onError: (Object e) {
            onBatch?.call(false);
            firstErr ??= e;
            // The batch error itself is reported below; a failure to note
            // it in the log (e.g. the log was rejected too) must not hide
            // it, so it is not reported on its own.
            log
                .update({
                  'failed': FieldValue.arrayUnion([n]),
                })
                .then((_) {}, onError: (_) {});
            return false;
          },
        ),
      );
    }
    final (state, _) = await settle(
      Future.wait(futures).then((r) {
        if (r.contains(false)) throw firstErr ?? StateError('batch failed');
      }),
      wait: syncWait,
      onLateError: (e) => _onError(SyncError(what, e)),
    );
    if (state == SyncState.failed) _onError(SyncError(what, firstErr!));
    return state;
  }

  @override
  void dispose() {
    for (final s in [..._subs, ..._legacySubs]) {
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

  /// Deletions you chose that were skipped because something linked to
  /// the record by the time of the import (audit ARC-11).
  final int keptLinked;

  /// Rows left out at apply time, "row: reason" (audit ARC-15).
  final List<String> skipped;

  /// Records written (added or updated) (audit BB-04).
  final int written;

  /// How the run ended (audit BB-06).
  final ImportRun run;

  /// What of the car itself the server confirmed: the new car, settings
  /// taken from Excel (audit BC-03). Empty when nothing of it changed.
  final List<String> saved;
  const ImportOutcome(
    this.carId,
    this.costs,
    this.removed,
    this.rates, [
    this.state = SyncState.confirmed,
  ]) : keptLinked = 0,
       skipped = const [],
       written = 0,
       saved = const [],
       run = state == SyncState.confirmed
           ? ImportRun.confirmed
           : state == SyncState.pending
           ? ImportRun.pending
           : ImportRun.failed;
  const ImportOutcome.withKept(
    this.carId,
    this.costs,
    this.removed,
    this.rates,
    this.state, {
    required this.keptLinked,
    this.skipped = const [],
    this.written = 0,
    this.saved = const [],
    ImportRun? run,
  }) : run =
           run ??
           (state == SyncState.confirmed
               ? ImportRun.confirmed
               : state == SyncState.pending
               ? ImportRun.pending
               : ImportRun.failed);
}

/// How an import ended (audit BB-06). Only [failed] means the server said
/// no; [pending] means no answer yet, and the writes may still land.
enum ImportRun {
  /// Every part the import sent was confirmed by the server.
  confirmed,

  /// Some parts were confirmed; a later part failed or has no answer yet.
  partial,

  /// Nothing confirmed yet: the server has not answered. May still land.
  pending,

  /// The server refused, or could not be read: nothing was written.
  failed,
}

/// What an import is checked against (audit BB-04): the car's Excel-owned
/// records by kind and id, and what links to them, as on the server.
class _ImportView {
  final Map<XlKind, Map<String, Map<String, dynamic>>> records;
  final Map<String, List<String>> links;
  const _ImportView(this.records, this.links);
  factory _ImportView.empty() => const _ImportView({
    XlKind.cost: {},
    XlKind.budget: {},
    XlKind.maint: {},
    XlKind.job: {},
  }, {});
}

/// Makes a [Store] available to the widget tree.
class StoreScope extends InheritedNotifier<Store> {
  const StoreScope({super.key, required Store store, required super.child})
    : super(notifier: store);

  static Store of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<StoreScope>()!.notifier!;
}
