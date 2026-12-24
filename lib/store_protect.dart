// Protected deletion, link guard and source-key claims (v0.22.2, audit
// IV-01…IV-05). Part of store.dart so it can use the Store's internals.
part of 'store.dart';

/// What a save that adds a link did (strict offline linking, board 20:26Z).
class LinkSave {
  /// Saved: on this device (no link added; syncs later as always) or, when
  /// a link was added, confirmed by the server.
  final bool ok;

  /// A link was added and sent, but the server has not answered yet. It
  /// may still land; nothing to type again.
  final bool pending;

  /// Why it was not saved ('' when saved).
  final String message;
  final String id;
  const LinkSave(this.id, {this.ok = true, this.pending = false})
    : message = '';
  const LinkSave.refused(this.id, this.message) : ok = false, pending = false;
}

/// One record a protected deletion may delete.
class DelTarget {
  final DocumentReference<Map<String, dynamic>> ref;

  /// Its key as a link target ([refKey] or [libKey]).
  final String key;
  final String label;

  /// Why the record, as the server has it now (mark left out), must stay;
  /// empty = it may go. The caller's own rule (unchanged since the
  /// preview, not edited since the move…), applied to the server copy.
  final List<String> Function(Map<String, dynamic> now) keep;

  /// Links from these records ([sourceKey]) do not count: the deletion
  /// removes them itself ([alsoOnDelete]).
  final Set<String> ignoreFrom;

  /// Further writes in the same transaction as the deletion.
  final void Function(Transaction t)? alsoOnDelete;

  /// For Excel-owned records: kind and car, so the record's source-key
  /// claim is released in the same transaction (IV-02).
  final XlKind? xl;
  final String car;

  const DelTarget({
    required this.ref,
    required this.key,
    required this.label,
    required this.keep,
    this.ignoreFrom = const {},
    this.alsoOnDelete,
    this.xl,
    this.car = '',
  });
}

/// The result of a protected deletion, with the established outcome
/// semantics: [state] confirmed (every step answered), pending (a step got
/// no answer yet: it may still land), failed (refused or no connection).
class ProtectedOutcome {
  final String run;
  final SyncState state;
  final List<String> deleted; // labels, confirmed by the server
  final List<String> kept; // "label: why"
  /// Deletions sent but not confirmed yet.
  final int unconfirmed;

  /// Targets not reached because the run stopped.
  final int notSent;
  final String error;
  const ProtectedOutcome(
    this.run,
    this.state, {
    this.deleted = const [],
    this.kept = const [],
    this.unconfirmed = 0,
    this.notSent = 0,
    this.error = '',
  });

  /// Nothing was deleted and nothing may still be: only then may the app
  /// say "Nothing was deleted".
  bool get nothingDeleted => deleted.isEmpty && unconfirmed == 0;

  /// One line for the screen.
  String get message {
    final parts = <String>[
      if (deleted.isNotEmpty) '${deleted.length} deleted',
      if (unconfirmed > 0)
        '$unconfirmed not confirmed yet (the server has not answered; they '
            'may still be deleted)',
      if (kept.isNotEmpty) '${kept.length} kept',
      if (notSent > 0) '$notSent not reached (the run stopped)',
    ];
    if (state == SyncState.failed && nothingDeleted) {
      return 'Nothing was deleted: $error';
    }
    return [
      parts.join(', '),
      if (error.isNotEmpty) error,
    ].where((x) => x.isNotEmpty).join('. ');
  }
}

/// This device, for the marks it sets.
final String _deviceTag = DateTime.now().microsecondsSinceEpoch.toRadixString(
  36,
);

extension ProtectedStore on Store {
  int get _nowMs => DateTime.now().millisecondsSinceEpoch;

  /// Log key of a record path (Firestore field names cannot hold '/').
  static String _pk(String path) => path.replaceAll('/', '~');

  /// The record a link key names, or null for a key of another kind.
  DocumentReference<Map<String, dynamic>>? refOfKey(String key) {
    if (key.startsWith('library:')) return libraryRef.doc(key.substring(8));
    if (key.startsWith('item:')) return itemsRef.doc(key.substring(5));
    if (key.startsWith('shelf:')) return shelfRef.doc(key.substring(6));
    if (key.startsWith('gcost:')) return gcostsRef.doc(key.substring(6));
    final p = key.split(':');
    if (p.length == 3 && p[0] == 'wish') return wishRef(p[1]).doc(p[2]);
    if (p.length == 3 && p[0] == 'note') return notesRef(p[1]).doc(p[2]);
    if (p.length != 3) return null;
    final k = XlKind.values.where((x) => x.name == p[0]).firstOrNull;
    if (k == null) return null;
    return _xlRef(p[1], k).doc(p[2]);
  }

  /// Everything that links to anything, read from the server (never from
  /// this device's copy). Throws when the server cannot be read.
  Future<Map<String, List<LinkFrom>>> serverLinks() async {
    final recs = <(String, String, String, Map<String, dynamic>)>[];
    Future<void> read(
      Query<Map<String, dynamic>> q,
      String kind,
      String car,
    ) async {
      for (final d in (await serverGet(q)).docs) {
        recs.add((kind, car, d.id, d.data()));
      }
    }

    final carDocs = (await serverGet(carsRef)).docs;
    final ids = [for (final d in carDocs) d.id];
    for (final c in carDocs) {
      recs.add(('car', c.id, c.id, c.data()));
      await read(costsRef(c.id), 'cost', c.id);
      await read(wishRef(c.id), 'wish', c.id);
      await read(jobsRef(c.id), 'job', c.id);
      await read(maintRef(c.id), 'maint', c.id);
    }
    await read(itemsRef, 'item', '');
    await read(shelfRef, 'shelf', '');
    await read(libraryRef, 'library', '');
    return incomingAll(recs, carIds: ids);
  }

  // ---------------- link guard ----------------

  /// Saves [data] into [ref] (a record of [kind] in [car]). When the save
  /// adds a link to a cost, budget line, maintenance item, Work done record
  /// or library item, it runs as a transaction that reads each added target
  /// on the server and refuses when one is gone or being deleted (IV-01;
  /// strict offline linking, so it needs a connection). Any other save goes
  /// as before and works offline. With [merge], [data] holds only the
  /// fields to change.
  Future<LinkSave> saveLinked(
    DocumentReference<Map<String, dynamic>> ref,
    Map<String, dynamic> data, {
    required String kind,
    required String car,
    Map<String, dynamic>? before,
    bool merge = false,
    bool update = false,
    String what = 'Saving',
  }) async {
    final partial = merge || update;
    Map<String, dynamic> after(Map<String, dynamic>? was) => partial
        ? {
            ...?was,
            for (final e in data.entries)
              if (e.value is! FieldValue) e.key: e.value,
          }
        : data;
    void write(void Function(Map<String, dynamic>) set) => set(data);
    final carIds = [for (final c in cars) c.id];
    if (addedLinks(kind, car, before, after(before), carIds: carIds).isEmpty) {
      write(
        (d) =>
            (update
                    ? ref.update(d)
                    : merge
                    ? ref.set(d, SetOptions(merge: true))
                    : ref.set(d))
                .catchError(_onError),
      );
      return LinkSave(ref.id);
    }
    final tx = db.runTransaction((t) async {
      final cur = await t.get(ref);
      if (update && !cur.exists) return ['the record itself no longer exists'];
      final need = addedLinks(
        kind,
        car,
        cur.data(),
        after(cur.data()),
        carIds: carIds,
      );
      final problems = await guardTargets(t, need);
      if (problems.isNotEmpty) return problems;
      update
          ? t.update(ref, data)
          : merge
          ? t.set(ref, data, SetOptions(merge: true))
          : t.set(ref, data);
      return const <String>[];
    });
    return _linkResult(ref.id, tx, what);
  }

  /// Reads each target of [keys] in transaction [t]: what is gone or being
  /// deleted by a live protected deletion, as problems ('' list = fine).
  Future<List<String>> guardTargets(
    Transaction t,
    Iterable<String> keys,
  ) async {
    final problems = <String>[];
    for (final key in keys) {
      final r = refOfKey(key);
      if (r == null) continue;
      final s = await t.get(r);
      if (!s.exists) {
        problems.add('${_targetName(key)} no longer exists');
        continue;
      }
      final m = Mark.of(s.data());
      if (m != null) {
        final log = await t.get(migrationsRef.doc(m.run));
        if (m.live(
          now: _nowMs,
          runStatus: log.data()?['status'] as String?,
          ttl: protectTtl,
        )) {
          problems.add('${_targetName(key)} is being deleted');
        }
      }
    }
    return problems;
  }

  /// The [LinkSave] of a guarded transaction that returns its problems.
  Future<LinkSave> _linkResult(
    String id,
    Future<List<String>> tx,
    String what,
  ) async {
    List<String> problems = const [];
    final (s, err) = await settle(
      tx.then((p) => problems = p),
      wait: syncWait * 2,
      onLateError: (e) => _onError(SyncError(what, e)),
    );
    if (s == SyncState.failed) {
      return LinkSave.refused(
        id,
        'Not saved: adding a link needs a connection, to check on the server '
        'that the record it points at still exists ($err). Your entries are '
        'still here; save again when you are online, or remove the link to '
        'save without it.',
      );
    }
    if (s == SyncState.pending) {
      // A late refusal must not pass unseen: what was typed was not saved.
      tx.then((p) {
        if (p.isNotEmpty) {
          _notice('$what was not saved after all: ${p.join('; ')}.');
        }
      }, onError: (_) {});
      return LinkSave(id, pending: true);
    }
    if (problems.isNotEmpty) {
      return LinkSave.refused(
        id,
        'Not saved: ${problems.join('; ')}. Your entries are still here; '
        'choose another record or remove the link.',
      );
    }
    return LinkSave(id);
  }

  // ---------------- guarded saves used by the editors ----------------

  Future<LinkSave> saveCostChecked(
    String car,
    Map<String, dynamic> data, {
    String? id,
  }) {
    final ref = id == null ? costsRef(car).doc() : costsRef(car).doc(id);
    final old = costsOf(car).where((c) => c.id == id).firstOrNull;
    return saveLinked(
      ref,
      clean(carryOver(old?.data, data)),
      kind: 'cost',
      car: car,
      before: old?.data,
      what: 'Saving the cost',
    );
  }

  /// Points a cost at a budget line ('' to unlink), keeping the rest.
  Future<LinkSave> linkCostChecked(String car, String costId, String budget) =>
      saveLinked(
        costsRef(car).doc(costId),
        {'budget': budget.isEmpty ? FieldValue.delete() : budget},
        kind: 'cost',
        car: car,
        before: costsOf(car).where((c) => c.id == costId).firstOrNull?.data,
        update: true,
        what: 'Linking the cost',
      );

  /// [Store.saveWish] with the link guard; logs only once saved.
  Future<LinkSave> saveWishChecked(
    String car,
    Map<String, dynamic> data, {
    String? id,
  }) async {
    final old = wishOf(car).where((w) => w.id == id).firstOrNull;
    final ref = id == null ? wishRef(car).doc() : wishRef(car).doc(id);
    final r = await saveLinked(
      ref,
      clean(data),
      kind: 'wish',
      car: car,
      before: old?.data,
      what: 'Saving ${data['title'] ?? 'the item'}',
    );
    if (!r.ok) return r;
    final st = '${data['status'] ?? 'Open'}';
    if (old == null) {
      logChange(car, 'Wishlist: added ${data['title']}', group: 'Wishlist');
    } else if (old.status != st) {
      logChange(car, 'Wishlist: ${data['title']} → $st', group: 'Wishlist');
    }
    return r;
  }

  /// A Work done record from its editor or the maintenance Done dialog.
  Future<LinkSave> saveJobChecked(
    String car,
    Map<String, dynamic> data, {
    String? id,
  }) {
    final old = jobsOf(car).where((j) => j.id == id).firstOrNull;
    return saveLinked(
      id == null ? jobsRef(car).doc() : jobsRef(car).doc(id),
      clean(data),
      kind: 'job',
      car: car,
      before: old?.data,
      what: 'Saving ${data['title'] ?? 'Work done'}',
    );
  }

  /// A Work done record with its expenses (R3). When the save adds,
  /// removes or changes the share of any linked cost, it runs as one
  /// transaction that:
  /// - reads each changed cost from the server (it must exist and not be
  ///   being deleted); the cost document is the conflict point, so two
  ///   devices allocating the same cost at once cannot both pass;
  /// - reads every other Work done record that uses the cost (the cost's
  ///   `alloc` list, plus those this device knows) and refuses when the
  ///   shares would add up to more than the cost (one cent tolerance on the
  ///   total);
  /// - writes the job, and on each changed cost only `alloc` (which jobs
  ///   use it) and `allocRev` (the counter). Amount, currency and date of a
  ///   cost are never written.
  /// Needs a connection, like every new link (strict offline rule).
  /// Any other job save goes through [saveJobChecked].
  Future<LinkSave> saveJobAllocated(
    String car,
    Map<String, dynamic> jobData, {
    String? id,
    Map<String, Map<String, double>> takeFrom = const {},
  }) async {
    var data = jobData;
    final ref = id == null ? jobsRef(car).doc() : jobsRef(car).doc(id);
    final local = jobsOf(car).where((j) => j.id == id).firstOrNull;
    final costs = {
      for (final c in costsOf(car)) c.id: c,
      for (final c in garageCostsAsCosts(gcosts)) c.id: c,
    };
    double whole(String cid) => (costs[cid]?.tutar ?? 0).toDouble();
    // Stage 3: fitted pieces carry their purchase share on a line.
    final hasParts =
        partsOf(data).isNotEmpty || (local?.parts.isNotEmpty ?? false);
    if (hasParts) {
      data = withPartLines(
        data,
        car: car,
        jobId: ref.id,
        items: {for (final i in items) i.id: i},
        whole: whole,
        takenElsewhere: (cid) => _takenElsewhere(car, ref.id, cid, whole(cid)),
      );
    }
    final before = jobShares(local?.data, whole);
    final after = jobShares(data, whole);
    final changed = {
      for (final k in {...before.keys, ...after.keys})
        if (before[k] != after[k]) k,
    };
    // Part of a cost moved here from other Work done records: donor job id
    // -> cost id -> amount taken (never more than this job now uses).
    final takes = <String, Map<String, double>>{};
    for (final d in takeFrom.entries) {
      if (d.key == ref.id) continue;
      for (final e in d.value.entries) {
        final need = after[e.key] ?? 0;
        final v = cents(e.value < need ? e.value : need);
        if (v > 0) (takes[d.key] ??= {})[e.key] = v;
      }
    }
    if (changed.isEmpty && takes.isEmpty && !hasParts) {
      return saveJobChecked(car, data, id: id);
    }
    final partLogs = <String>[];
    final carIds = [for (final c in cars) c.id];
    final clean_ = clean(data);
    final tx = db.runTransaction((t) async {
      final cur = await t.get(ref);
      final problems = await guardTargets(
        t,
        addedLinks('job', car, cur.data(), clean_, carIds: carIds),
      );
      if (problems.isNotEmpty) return problems;
      // Against the job as stored on the server now (another device may
      // have changed it since this device read it).
      final was = jobShares(cur.data(), whole);
      final touched = {
        ...changed,
        for (final k in {...was.keys, ...after.keys})
          if (was[k] != after[k]) k,
      };
      for (final d in takes.values) {
        touched.addAll(d.keys);
      }
      final costSnaps = <String, DocumentSnapshot<Map<String, dynamic>>>{};
      for (final cid in touched) {
        costSnaps[cid] = await t.get(_costDoc(car, cid));
      }
      double amountOf(String cid) =>
          ((costSnaps[cid]?.data()?['tutar'] as num?) ?? 0).toDouble();
      // Donor jobs as they are on the server now, with their share brought
      // down by what is taken.
      final donors = <String, Map<String, dynamic>>{};
      final released = <String, Set<String>>{}; // cost id -> donor ids
      for (final d in takes.entries) {
        final ds = await t.get(jobsRef(car).doc(d.key));
        var dd = ds.data();
        final dname = '${dd?['title'] ?? 'the other Work done'}';
        if (dd == null) {
          problems.add('“$dname” no longer exists');
          continue;
        }
        for (final e in d.value.entries) {
          final amount = amountOf(e.key);
          final has = jobShare(dd, e.key, amount);
          if (!fits(has, 0, e.value)) {
            problems.add(
              '“$dname” now uses only ${has.toStringAsFixed(2)} of that '
              'cost',
            );
            continue;
          }
          final keep = leftOf(has, e.value);
          dd = withShare(dd!, e.key, amount, keep);
          if (keep <= 0) (released[e.key] ??= {}).add(d.key);
        }
        donors[d.key] = dd!;
      }
      if (problems.isNotEmpty) return problems;
      final gUsers = <String, Set<String>>{};
      for (final cid in touched) {
        final cs = costSnaps[cid]!;
        final mine = after[cid] ?? 0;
        if (!cs.exists) {
          if (mine > 0) problems.add('a linked cost no longer exists');
          continue;
        }
        if (mine <= 0) continue;
        final amount = ((cs.data()!['tutar'] as num?) ?? 0).toDouble();
        if (isGarageCostId(cid)) {
          gUsers[cid] = await _garageUsers(garageIdOf(cid), cs.data()!);
          // A garage cost: shared by every car's Work done and the shelf
          // charges (v0.24.4), all counted against it (board doc 35).
          final others = await _garageTaken(
            t,
            garageIdOf(cid),
            cs.data()!,
            exceptJob: '$car/${ref.id}',
          );
          if (!fits(amount, others, mine)) {
            problems.add(
              '“${cs.data()!['item'] ?? 'the garage cost'}” has only '
              '${leftOf(amount, others).toStringAsFixed(2)} '
              '${cs.data()!['pb'] ?? ''} left to share',
            );
          }
          continue;
        }
        final users = <String>{
          for (final x in (cs.data()!['alloc'] as List?) ?? const []) '$x',
          for (final (j, _) in usesOf(cid, amount, jobsOf(car))) j.id,
        }..remove(ref.id);
        var others = 0.0;
        for (final jid in users) {
          final dd = donors[jid];
          if (dd != null) {
            others += jobShare(dd, cid, amount);
            continue;
          }
          final js = await t.get(jobsRef(car).doc(jid));
          others += jobShare(js.data(), cid, amount);
        }
        if (!fits(amount, others, mine)) {
          final name = '${cs.data()!['item'] ?? 'a cost'}';
          final titles = [
            for (final x in jobsOf(car))
              if (users.contains(x.id) && x.title.trim().isNotEmpty)
                '“${x.title.trim()}”',
          ];
          problems.add(
            '“$name” is already shared out to '
            '${titles.isEmpty ? 'other Work done records' : titles.join(', ')} '
            '(${leftOf(amount, others).toStringAsFixed(2)} left of '
            '${amount.toStringAsFixed(2)} ${cs.data()!['pb'] ?? ''}). '
            'Take part of it in Link expenses, or unlink it there first',
          );
        }
      }
      if (problems.isNotEmpty) return problems;
      final pw = await _jobPartsTx(t, car, ref.id, cur.data(), clean_);
      if (pw.problems.isNotEmpty) return pw.problems;
      t.set(ref, clean_);
      for (final x in pw.writes) {
        x(t);
      }
      partLogs
        ..clear()
        ..addAll(pw.logs);
      for (final d in donors.entries) {
        t.set(jobsRef(car).doc(d.key), d.value);
      }
      for (final cid in touched) {
        final cs = costSnaps[cid]!;
        if (!cs.exists) continue;
        final using = (after[cid] ?? 0) > 0;
        if (isGarageCostId(cid)) {
          final key = '$car/${ref.id}';
          t.update(cs.reference, {
            'alloc': {
              ...gUsers[cid] ?? await _garageUsers(garageIdOf(cid), cs.data()!),
              if (using) key,
            }.where((x) => using || x != key).toList(),
            'allocRev': FieldValue.increment(1),
          });
          continue;
        }
        final gone = released[cid] ?? const <String>{};
        // Read in this transaction, so the full list is safe to write.
        final alloc = <String>{
          for (final x in (cs.data()!['alloc'] as List?) ?? const []) '$x',
          if (using) ref.id,
        }..removeAll({...gone, if (!using) ref.id});
        t.update(costsRef(car).doc(cid), {
          'alloc': alloc.toList(),
          'allocRev': FieldValue.increment(1),
        });
      }
      return const <String>[];
    });
    final r = await _linkResult(
      ref.id,
      tx,
      'Saving ${data['title'] ?? 'Work done'}',
    );
    if (r.ok) {
      for (final l in partLogs) {
        logChange(car, l, group: 'Inventory');
      }
    }
    return r;
  }

  /// What other Work done records already take of ledger cost [cid], as
  /// this device knows it. A garage cost gives 0: its pieces and shelf
  /// charges stay strictly checked against each other (board doc 35).
  double _takenElsewhere(String car, String jobId, String cid, double whole) {
    if (isGarageCostId(cid)) return 0;
    var t = 0.0;
    for (final (_, v) in usesOf(cid, whole, jobsOf(car), exceptJob: jobId)) {
      t += v;
    }
    return t;
  }

  /// The document of cost [cid] of [car]: a ledger cost, or a garage cost
  /// for an '@garage:' id (Stage 3).
  DocumentReference<Map<String, dynamic>> _costDoc(String car, String cid) =>
      isGarageCostId(cid)
      ? gcostsRef.doc(garageIdOf(cid))
      : costsRef(car).doc(cid);

  /// Who uses garage cost [gid]: its `alloc` list ('car/job' and
  /// `shelf:id`) plus, read from the server, every shelf item charging
  /// it, so charges made before this list existed are included.
  Future<Set<String>> _garageUsers(String gid, Map<String, dynamic> g) async {
    final out = <String>{
      for (final x in (g['alloc'] as List?) ?? const []) '$x',
    };
    final sh = await serverGet(shelfRef.where('cost', isEqualTo: gid));
    for (final d in sh.docs) {
      final x = ShelfItem(d.id, d.data());
      if (x.garageBought && x.charged > 0) out.add('shelf:${d.id}');
    }
    return out;
  }

  /// What every user of garage cost [gid] takes, read in [t] (jobs) and
  /// from the server (shelf items), leaving out [exceptJob] ('car/job')
  /// and use [exceptUse] of shelf item [exceptShelf].
  Future<double> _garageTaken(
    Transaction t,
    String gid,
    Map<String, dynamic> g, {
    String exceptJob = '',
    String exceptShelf = '',
    String exceptUse = '',
  }) async {
    final whole = ((g['tutar'] as num?) ?? 0).toDouble();
    final key = garageCostId(gid);
    final users = await _garageUsers(gid, g);
    // Jobs this device knows of that use it, in case the list lags.
    for (final c in cars) {
      for (final j in jobsOf(c.id)) {
        if (jobShare(j.data, key, whole) > 0) users.add('${c.id}/${j.id}');
      }
    }
    var taken = 0.0;
    for (final u in users) {
      if (u.startsWith('shelf:')) {
        final sid = u.substring(6);
        final d = await t.get(shelfRef.doc(sid));
        if (!d.exists) continue;
        final x = ShelfItem(sid, d.data()!);
        if (!x.garageBought || x.cost != gid) continue;
        for (final use in x.uses) {
          if (sid == exceptShelf && use.id == exceptUse) continue;
          taken += use.charge ?? 0;
        }
        continue;
      }
      if (u == exceptJob) continue;
      final i = u.indexOf('/');
      if (i <= 0) continue;
      final d = await t.get(jobsRef(u.substring(0, i)).doc(u.substring(i + 1)));
      taken += jobShare(d.data(), key, whole);
    }
    return taken;
  }

  /// An inventory part from its page.
  Future<LinkSave> saveItemChecked(Map<String, dynamic> data, {String? id}) {
    final old = items.where((i) => i.id == id).firstOrNull;
    return saveLinked(
      id == null ? itemsRef.doc() : itemsRef.doc(id),
      clean(data),
      kind: 'item',
      car: '',
      before: old?.toMap(),
      what: 'Saving the part',
    );
  }

  /// A shelf item from its editor.
  Future<LinkSave> saveShelfChecked(Map<String, dynamic> data, {String? id}) {
    final old = shelf.where((x) => x.id == id).firstOrNull;
    return saveLinked(
      id == null ? shelfRef.doc() : shelfRef.doc(id),
      clean(data),
      kind: 'shelf',
      car: '',
      before: old?.data,
      what: 'Saving the shelf item',
    );
  }

  /// The Factory vs now lines and spec sheets of car [car] (evidence links
  /// to library documents are checked).
  /// Changes are logged only once the save is accepted.
  Future<LinkSave> saveSpecChecked(
    String car,
    Map<String, dynamic> fields,
  ) async {
    final old = this.car(car);
    final r = await saveLinked(
      carsRef.doc(car),
      fields,
      kind: 'car',
      car: car,
      before: old?.data,
      merge: true,
      what: 'Saving Factory vs now',
    );
    if (r.ok && old != null) {
      for (final t in carChanges(old, fields)) {
        logChange(car, t, group: 'Car');
      }
    }
    return r;
  }

  String _targetName(String key) {
    if (key.startsWith('library:')) return 'the library document';
    final k = key.split(':').first;
    return switch (k) {
      'cost' => 'the purchase',
      'budget' => 'the budget line',
      'maint' => 'the maintenance item',
      'job' => 'the Work done record',
      'item' => 'the part',
      'shelf' => 'the shelf item',
      'gcost' => 'the garage cost',
      'wish' => 'the planned work',
      'note' => 'the notebook entry',
      _ => 'the record',
    };
  }

  // ---------------- protected deletion ----------------

  /// Deletes [targets] safely against other devices (IV-01, IV-04, IV-05):
  /// 1. a run log is written on the server first (none: nothing happens);
  /// 2. each target still as the caller expects is marked, in transactions;
  /// 3. what links to anything is read from the server, after the marks;
  /// 4. each target is deleted in a transaction only if it still carries
  ///    this run's live mark, is unchanged since it was marked, nothing
  ///    links to it and the caller's rule still holds on the server copy;
  ///    every other target is unmarked and kept, with the reason.
  /// A link written after step 2 must read its target in a transaction
  /// ([saveLinked]) and refuses a live mark; a link written before it is
  /// seen in step 3. Needs a connection: offline, nothing is deleted.
  Future<ProtectedOutcome> protectedDelete(
    List<DelTarget> targets, {
    required String of,
    required String what,
    String? resumes,
  }) async {
    final log = migrationsRef.doc();
    final run = log.id;
    if (targets.isEmpty) return ProtectedOutcome(run, SyncState.confirmed);
    final at = DateTime.now().toIso8601String();

    // 1. The log, on the server (a transaction cannot complete offline).
    final created = db.runTransaction((t) async {
      if (resumes != null) {
        final old = await t.get(migrationsRef.doc(resumes));
        if (old.data()?['status'] != 'running') {
          throw StateError('that run is no longer interrupted');
        }
        t.update(migrationsRef.doc(resumes), {
          'status': 'superseded',
          'by': run,
        });
      }
      t.set(log, {
        'kind': 'protected-delete',
        'of': of,
        'what': what,
        'at': at,
        'status': 'running',
        'paths': [for (final x in targets) x.ref.path],
        'targets': [
          for (final x in targets)
            {
              'path': x.ref.path,
              'key': x.key,
              'label': x.label,
              'xl': x.xl?.name,
              'car': x.car,
            },
        ],
        'resumes': ?resumes,
        'skipped': 0,
      });
    });
    final (s0, e0) = await settle(
      created,
      wait: syncWait * 2,
      onLateError: (e) => _onError(SyncError(what, e)),
    );
    if (s0 != SyncState.confirmed) {
      return ProtectedOutcome(
        run,
        SyncState.failed,
        notSent: targets.length,
        error: s0 == SyncState.pending
            ? 'the server did not answer, so the deletion did not start'
            : '$e0'.contains('no longer interrupted')
            ? 'that deletion is no longer interrupted (it was finished or '
                  'cancelled, here or on another device)'
            : 'this needs a connection ($e0)',
      );
    }

    // 2. Marks.
    const size = 100;
    final marked = <String, String>{}; // path -> hash
    final kept = <String>[];
    final gone = <String>[];
    for (var i = 0; i < targets.length; i += size) {
      final part = targets.skip(i).take(size).toList();
      final f = db.runTransaction((t) async {
        final l = await t.get(log);
        if (l.data()?['status'] != 'running') {
          throw StateError('the run was cancelled');
        }
        final snaps = [for (final x in part) await t.get(x.ref)];
        final others = <String, String?>{};
        for (final s in snaps) {
          final m = Mark.of(s.data());
          if (m != null && m.run != run && !others.containsKey(m.run)) {
            others[m.run] =
                (await t.get(migrationsRef.doc(m.run))).data()?['status']
                    as String?;
          }
        }
        final hashes = <String, String>{};
        final why = <String>[];
        final missing = <String>[];
        for (final (j, x) in part.indexed) {
          final s = snaps[j];
          if (!s.exists) {
            missing.add(x.label);
            continue;
          }
          final d = s.data()!;
          final m = Mark.of(d);
          if (m != null &&
              m.run != run &&
              m.live(now: _nowMs, runStatus: others[m.run], ttl: protectTtl)) {
            why.add('${x.label}: another deletion is working on it');
            continue;
          }
          final now = {...d}..remove(markField);
          final k = x.keep(now);
          if (k.isNotEmpty) {
            why.add('${x.label}: ${k.join(', ')}');
            continue;
          }
          final h = recordHash(now);
          hashes[x.ref.path] = h;
          t.update(x.ref, {markField: Mark(run, _nowMs, _deviceTag).toMap()});
        }
        if (hashes.isNotEmpty) {
          t.update(log, {
            for (final MapEntry(:key, :value) in hashes.entries)
              'marked.${_pk(key)}': value,
          });
        }
        return (hashes, why, missing);
      });
      final (s, e) = await settle(
        f.then((r) {
          marked.addAll(r.$1);
          kept.addAll(r.$2);
          gone.addAll(r.$3);
        }),
        wait: syncWait * 2,
        onLateError: (e) => _onError(SyncError(what, e)),
      );
      if (s != SyncState.confirmed) {
        _finishLog(log, 'failed');
        return ProtectedOutcome(
          run,
          SyncState.failed,
          kept: kept,
          notSent: targets.length,
          error: s == SyncState.pending
              ? 'the server did not answer while checking the records'
              : 'the records could not be checked ($e)',
        );
      }
    }
    if (marked.isEmpty) {
      _finishLog(log, kept.isEmpty ? 'done' : 'kept all');
      return ProtectedOutcome(run, SyncState.confirmed, kept: kept);
    }

    // 3. What links to anything, from the server, after the marks.
    final Map<String, List<LinkFrom>> links;
    try {
      links = await serverLinks();
    } catch (e) {
      await _unmark(log, run, [
        for (final x in targets)
          if (marked.containsKey(x.ref.path)) x.ref,
      ]);
      return ProtectedOutcome(
        run,
        SyncState.failed,
        kept: kept,
        notSent: marked.length,
        error:
            'the links to these records could not be read from the server '
            '($e)',
      );
    }

    // 4. Delete what is still safe to delete.
    final todo = [
      for (final x in targets)
        if (marked.containsKey(x.ref.path)) x,
    ];
    final deleted = <String>[];
    var unconfirmed = 0, notSent = 0;
    var state = SyncState.confirmed;
    var error = '';
    for (var i = 0; i < todo.length; i += size) {
      final part = todo.skip(i).take(size).toList();
      final n = i ~/ size;
      final f = db.runTransaction((t) async {
        final status = (await t.get(log)).data()?['status'] as String?;
        final snaps = [for (final x in part) await t.get(x.ref)];
        // Source-key claims of the Excel records (read before any write).
        final claims = <String, DocumentSnapshot<Map<String, dynamic>>>{};
        final members = <String, bool>{}; // path -> still stands for key
        for (final (j, x) in part.indexed) {
          final d = snaps[j].data();
          if (x.xl == null || d == null) continue;
          final key = recordKeyOf(x.xl!, d);
          final cref = xlKeysRef(x.car).doc(claimIdOf(x.xl!, key));
          if (claims.containsKey(cref.path)) continue;
          final c = await t.get(cref);
          claims[cref.path] = c;
          for (final id in claimMembers(c.data())) {
            final r = _xlRef(x.car, x.xl!).doc(id);
            if (members.containsKey(r.path)) continue;
            final ms = await t.get(r);
            members[r.path] =
                ms.exists && recordKeyOf(x.xl!, ms.data()!) == key;
          }
        }
        final del = <String>[], why = <String>[];
        final claimNow = {
          for (final e in claims.entries) e.key: e.value.data(),
        };
        for (final (j, x) in part.indexed) {
          final s = snaps[j];
          if (!s.exists) continue; // already gone
          final d = s.data()!;
          final m = Mark.of(d);
          final now = {...d}..remove(markField);
          String? reason;
          if (m == null || m.run != run) {
            reason = 'changed by another action meanwhile';
          } else if (!m.live(now: _nowMs, runStatus: status, ttl: protectTtl)) {
            reason = status == 'running'
                ? 'its protection expired before the deletion; use Finish in '
                      'Data checks › Past runs to check it again'
                : 'the run was cancelled';
          } else if (recordHash(now) != marked[x.ref.path]) {
            reason = 'changed since it was checked';
          } else {
            final from = [
              for (final l in links[x.key] ?? const <LinkFrom>[])
                if (!x.ignoreFrom.contains(l.source)) l.what,
            ];
            final k = x.keep(now);
            if (from.isNotEmpty) {
              reason = 'used by ${from.toSet().join(', ')}';
            } else if (k.isNotEmpty) {
              reason = k.join(', ');
            }
          }
          if (reason != null) {
            why.add('${x.label}: $reason');
            if (m != null && m.run == run) {
              t.update(x.ref, {markField: FieldValue.delete()});
            }
            continue;
          }
          t.delete(x.ref);
          x.alsoOnDelete?.call(t);
          del.add(x.label);
          if (x.xl != null) {
            final key = recordKeyOf(x.xl!, now);
            final cpath = xlKeysRef(x.car).doc(claimIdOf(x.xl!, key)).path;
            final c = claimNow[cpath];
            if (c != null && claimMembers(c).contains(x.ref.id)) {
              final valid = {
                for (final id in claimMembers(c))
                  if (members[_xlRef(x.car, x.xl!).doc(id).path] ?? false) id,
              };
              final next = claimWithout(c, x.ref.id, valid);
              claimNow[cpath] = next;
              next == null
                  ? t.delete(db.doc(cpath))
                  : t.set(db.doc(cpath), next);
            }
          }
        }
        t.update(log, {
          'ok': FieldValue.arrayUnion([n]),
        });
        return (del, why);
      });
      final (s, e) = await settle(
        f.then((r) {
          deleted.addAll(r.$1);
          kept.addAll(r.$2);
        }),
        wait: syncWait * 2,
        onLateError: (e) => _onError(SyncError(what, e)),
      );
      if (s != SyncState.confirmed) {
        state = s;
        notSent = todo.length - i - part.length;
        if (s == SyncState.pending) {
          unconfirmed = part.length;
          f.then(
            (r) => _notice(
              '$what: the server has now answered: ${r.$1.length} deleted'
              '${r.$2.isEmpty ? '' : ', ${r.$2.length} kept'}.',
            ),
            onError: (Object e) =>
                _notice('$what: the server refused the rest ($e).'),
          );
          error = 'the server has not answered yet';
        } else {
          migrationsRef
              .doc(run)
              .update({
                'failed': FieldValue.arrayUnion([n]),
              })
              .catchError(_onError);
          error = 'the server refused part of it ($e)';
        }
        break;
      }
    }
    // A mark that expired before its deletion leaves the run interrupted:
    // Data checks offers Finish (fresh protection, every check again) or
    // Cancel for what is left.
    final expired = kept.any((k) => k.contains('protection expired'));
    if (state == SyncState.confirmed && expired) {
      log.update({'kept': kept}).catchError(_onError);
    } else if (state == SyncState.confirmed) {
      _finishLog(log, kept.isEmpty ? 'done' : 'partly done', kept: kept);
    } else if (state == SyncState.failed && deleted.isNotEmpty) {
      _finishLog(log, 'partial', kept: kept);
    }
    // Still running when not confirmed: Data checks offers Finish/Cancel.
    return ProtectedOutcome(
      run,
      state,
      deleted: deleted,
      kept: kept,
      unconfirmed: unconfirmed,
      notSent: notSent,
      error: error,
    );
  }

  void _finishLog(
    DocumentReference<Map<String, dynamic>> log,
    String status, {
    List<String> kept = const [],
  }) => log
      .update({'status': status, if (kept.isNotEmpty) 'kept': kept})
      .catchError(_onError);

  /// Takes this run's marks off [refs] (best effort; a mark left behind
  /// expires on its own).
  Future<void> _unmark(
    DocumentReference<Map<String, dynamic>> log,
    String run,
    List<DocumentReference<Map<String, dynamic>>> refs,
  ) async {
    try {
      await db
          .runTransaction((t) async {
            final snaps = [for (final r in refs) await t.get(r)];
            t.update(log, {'status': 'cancelled'});
            for (final (i, r) in refs.indexed) {
              if (Mark.of(snaps[i].data())?.run == run) {
                t.update(r, {markField: FieldValue.delete()});
              }
            }
          })
          .timeout(syncWait * 2);
    } catch (_) {
      log.update({'status': 'cancelled'}).catchError(_onError);
    }
  }

  /// Protected deletions that did not finish (Data checks › Past runs).
  bool isInterrupted(MigrationLog m) =>
      m.kind == 'protected-delete' && m.status == 'running';

  /// Cancels interrupted run [m]: nothing more is deleted, its marks go.
  Future<SyncState> cancelProtected(MigrationLog m) async {
    final refs = [
      for (final t in (m.data['targets'] as List?) ?? const [])
        if (t is Map) db.doc('${t['path']}'),
    ];
    final f = db.runTransaction((t) async {
      final snaps = [for (final r in refs) await t.get(r)];
      t.update(migrationsRef.doc(m.id), {'status': 'cancelled'});
      for (final (i, r) in refs.indexed) {
        if (Mark.of(snaps[i].data())?.run == m.id) {
          t.update(r, {markField: FieldValue.delete()});
        }
      }
    });
    final (s, _) = await settle(
      f,
      wait: syncWait * 2,
      onLateError: (e) => _onError(SyncError('Cancelling the deletion', e)),
    );
    return s;
  }

  /// Finishes interrupted run [m] as a new run: fresh marks and every check
  /// again. Only records the first run had checked and marked, and still
  /// unchanged since then, can be deleted.
  Future<ProtectedOutcome> finishProtected(MigrationLog m) {
    final was = <String, String>{
      if (m.data['marked'] is Map)
        for (final MapEntry(:key, :value) in (m.data['marked'] as Map).entries)
          '$key'.replaceAll('~', '/'): '$value',
    };
    final targets = <DelTarget>[];
    for (final t in (m.data['targets'] as List?) ?? const []) {
      if (t is! Map) continue;
      final path = '${t['path']}';
      final h = was[path];
      if (h == null) continue; // the first run did not clear it to go
      final xl = XlKind.values
          .where((k) => k.name == '${t['xl'] ?? ''}')
          .firstOrNull;
      targets.add(
        DelTarget(
          ref: db.doc(path),
          key: '${t['key']}',
          label: '${t['label']}',
          xl: xl,
          car: '${t['car'] ?? ''}',
          keep: (now) =>
              recordHash(now) == h ? const [] : ['changed since the first try'],
        ),
      );
    }
    return protectedDelete(
      targets,
      of: '${m.data['of'] ?? ''}',
      what: '${m.data['what'] ?? 'Finishing a deletion'}',
      resumes: m.id,
    );
  }
}

/// Shelf items in use (v0.24.4): uses, used up, moving between the shelf
/// and the parts inventory. Charges are checked in a transaction against
/// the garage cost and every shelf item's charges on the server.
extension ShelfInUse on Store {
  /// Adds or replaces use [use] (by id) of shelf item [item]; [remove]
  /// takes it out. A charge needs a one-off garage purchase and may not
  /// take more than is left of it.
  Future<LinkSave> saveShelfUse(
    String item,
    Map<String, dynamic> use, {
    bool remove = false,
  }) {
    final ref = shelfRef.doc(item);
    final uid = '${use['id'] ?? ''}'.isEmpty
        ? '${DateTime.now().microsecondsSinceEpoch}'
        : '${use['id']}';
    final u = ShelfUse({...use, 'id': uid}).toMap();
    final charge = (u['charge'] as num?)?.toDouble() ?? 0;
    final tx = db.runTransaction((t) async {
      final cur = await t.get(ref);
      final d = cur.data();
      if (d == null) return ['the shelf item no longer exists'];
      final x = ShelfItem(item, d);
      Set<String>? gUsers;
      DocumentReference<Map<String, dynamic>>? gRef;
      if (charge > 0 && !remove) {
        if (!x.garageBought) {
          return [
            'only a shelf item bought as a garage cost can be charged to a '
                'car',
          ];
        }
        final g = await t.get(gcostsRef.doc(x.cost));
        final gd = g.data();
        if (gd == null) return ['its garage cost no longer exists'];
        if (gd['monthly'] == true) {
          return ['a monthly garage cost cannot be charged to a car'];
        }
        final whole = ((gd['tutar'] as num?) ?? 0).toDouble();
        // Every shelf charge and Work done share on this garage cost, as on
        // the server now (one conflict point, board doc 35).
        final taken = await _garageTaken(
          t,
          x.cost,
          gd,
          exceptShelf: item,
          exceptUse: uid,
        );
        if (!fits(whole, taken, charge)) {
          return [
            'only ${leftOf(whole, taken).toStringAsFixed(2)} '
                '${gd['pb'] ?? ''} of the purchase is left to charge',
          ];
        }
        gUsers = await _garageUsers(x.cost, gd);
        gRef = g.reference;
      }
      final uses = [
        for (final o in x.uses)
          if (o.id != uid) o.toMap(),
        if (!remove) u,
      ];
      t.update(ref, {'uses': uses});
      if (gRef != null) {
        t.update(gRef, {
          'alloc': {...gUsers!, 'shelf:$item'}.toList(),
          'allocRev': FieldValue.increment(1),
        });
      }
      return const <String>[];
    });
    return _linkResult(item, tx, 'Saving the use of ${use['note'] ?? ''}');
  }

  /// Marks shelf item [item] used up on [date] ('' = back on the shelf).
  void setShelfUsedUp(String item, String date) => shelfRef
      .doc(item)
      .update({'usedUp': date.isEmpty ? FieldValue.delete() : date})
      .catchError(_onError);

  /// Why inventory part [i] cannot become a shelf item ('' = it can).
  String whyNotToShelf(Item i) {
    if (i.fitted || i.slot.isNotEmpty) return 'it is fitted to a car';
    for (final c in cars) {
      if (buildOf(c.id).any((b) => b.items.contains(i.id))) {
        return 'a build sheet record points at it';
      }
      if (photosOf(c.id).any((p) => p.parts.contains(i.id))) {
        return 'a photo shows it as a part';
      }
    }
    return '';
  }

  /// Inventory part [i] becomes a shelf item with the same id, keeping its
  /// purchase link (the purchase is marked 'shelf'). One batch.
  Future<String> moveItemToShelf(Item i, {String kind = 'Consumable'}) async {
    final why = whyNotToShelf(i);
    if (why.isNotEmpty) return why;
    if (i.cost.isNotEmpty &&
        shelf.any((x) => x.costCar == i.costCar && x.cost == i.cost)) {
      return 'its purchase is already on the shelf; delete this part instead';
    }
    final b = db.batch()
      ..set(shelfRef.doc(i.id), {
        'name': i.name,
        'brand': i.brand,
        'kind': kind,
        'place': i.location,
        'note': [
          if (i.partNo.isNotEmpty) 'Part number ${i.partNo}',
          i.note,
        ].where((t) => t.isNotEmpty).join('\n'),
        'costCar': i.cost.isEmpty ? '' : i.costCar,
        'cost': i.cost,
        'movedFrom': 'parts',
      })
      ..delete(itemsRef.doc(i.id));
    b.commit().catchError(_onError);
    if (i.cost.isNotEmpty) setCostInv(i.costCar, i.cost, 'shelf');
    if (i.costCar.isNotEmpty) {
      logChange(i.costCar, 'Moved to the shelf: ${i.name}', group: 'Parts');
    }
    return '';
  }

  /// Why shelf item [x] cannot become an inventory part ('' = it can).
  String whyNotToParts(ShelfItem x) {
    if (x.garageBought) {
      return 'it was bought as a garage cost; parts link to a car\'s '
          'purchases. Unlink the purchase first';
    }
    if (x.uses.isNotEmpty) return 'it has uses recorded';
    return '';
  }

  /// Shelf item [x] becomes an inventory part (In stock, the workshop)
  /// with the same id, keeping its purchase link. One batch.
  Future<String> moveShelfToParts(ShelfItem x) async {
    final why = whyNotToParts(x);
    if (why.isNotEmpty) return why;
    // A part of the same purchase already exists: moving would record the
    // one thing twice (owner 2026-12-15, headlight removal tool).
    if (x.cost.isNotEmpty &&
        items.any((i) => i.costCar == x.costCar && i.cost == x.cost)) {
      return 'its purchase is already a part; delete this shelf item instead';
    }
    final b = db.batch()
      ..set(itemsRef.doc(x.id), {
        'name': x.name,
        'brand': x.brand,
        'carId': '',
        'state': 'In stock',
        'location': x.place,
        'costCar': x.cost.isEmpty ? '' : x.costCar,
        'cost': x.cost,
        'note': x.note,
        'src': x.cost.isEmpty ? '' : 'purchase',
        'createdAt': todayStr(),
      })
      ..delete(shelfRef.doc(x.id));
    b.commit().catchError(_onError);
    if (x.cost.isNotEmpty) setCostInv(x.costCar, x.cost, '');
    if (x.costCar.isNotEmpty) {
      logChange(
        x.costCar,
        'Moved from the shelf to parts: ${x.name}',
        group: 'Parts',
      );
    }
    return '';
  }
}

/// The writes a Work done save makes to parts (Stage 3, R4/R5), worked
/// out inside its transaction after every read.
class _PartWrites {
  final problems = <String>[];
  final writes = <void Function(Transaction t)>[];
  final logs = <String>[];
}

extension JobParts on Store {
  /// Reads in [t] what the part entries of a Work done touch, and works
  /// out the writes: history events (appended, never edited), the
  /// resulting item state from the latest DATED event, `alloc` (which
  /// Work done carries the piece's share), build sheet membership, and,
  /// for a removed part with no record, a new inventory item (no purchase,
  /// no price) or, when thrown away, the build record's place and fate.
  /// [newJob] is changed in place: created item ids and the build
  /// record's earlier place are stored on its entries, for reversal.
  Future<_PartWrites> _jobPartsTx(
    Transaction t,
    String car,
    String jobId,
    Map<String, dynamic>? oldJob,
    Map<String, dynamic> newJob,
  ) async {
    final w = _PartWrites();
    final before = partsOf(oldJob);
    var after = partsOf(newJob);
    if (before.isEmpty && after.isEmpty) return w;
    // An entry reopened in an editor that had not yet seen the record
    // made for a removed part keeps that record.
    final oldByE = {for (final p in before) p.e: p};
    after = [
      for (final p in after)
        if (p.item.isEmpty &&
            oldByE[p.e] != null &&
            oldByE[p.e]!.fitted == p.fitted &&
            oldByE[p.e]!.slot == p.slot)
          JobPart({
            ...p.toMap(),
            'item': oldByE[p.e]!.item,
            if (p.was.isEmpty && oldByE[p.e]!.was.isNotEmpty)
              'was': oldByE[p.e]!.was,
          })
        else
          p,
    ];
    final date = '${newJob['tarih'] ?? ''}';
    final title = '${newJob['title'] ?? oldJob?['title'] ?? 'Work done'}';
    final diff = partsDiff(
      before,
      after,
      dateBefore: '${oldJob?['tarih'] ?? ''}',
      dateAfter: date,
    );
    final stamp = DateTime.now().microsecondsSinceEpoch;
    var n = 0;
    String evId(String e) => '$jobId:$e:$stamp${n++}';

    // Parts carried along with an assembly by an entry being reversed
    // (lib/assembly.dart): every other item with an event of that entry.
    final carriedBy = <String, List<String>>{
      for (final p in diff.reverse)
        p.e: [
          for (final i in items)
            if (i.id != p.item &&
                i.history.any((x) => x['job'] == jobId && x['e'] == p.e))
              i.id,
        ],
    };
    // Reads: every item named, and every build record touched.
    final itemData = <String, Map<String, dynamic>?>{};
    for (final id in {
      for (final p in [...diff.reverse, ...diff.apply, ...after])
        if (p.item.isNotEmpty) p.item,
      for (final l in carriedBy.values) ...l,
    }) {
      itemData[id] = (await t.get(itemsRef.doc(id))).data();
    }
    final buildData = <String, Map<String, dynamic>?>{};
    Future<Map<String, dynamic>?> build(String c, String slot) async {
      final k = '$c/$slot';
      if (!buildData.containsKey(k)) {
        buildData[k] = (await t.get(buildRef(c).doc(slot))).data();
      }
      return buildData[k];
    }

    final add = <String, List<Map<String, dynamic>>>{};
    final created = <String, Map<String, dynamic>>{};
    final buildSet = <String, Map<String, dynamic>>{}; // 'car/slot' -> fields

    // The parts on assembly [root] (an engine, a gearbox) go with it:
    // fitted to the car with it, or off the car with it, unless the entry
    // names another fate for a part ([own], removal only). Owner
    // 2026-12-15.
    final byId = {for (final i in items) i.id: i};
    Future<void> carry(
      String root,
      JobPart p, {
      required String state,
      required String toCar,
      required bool fittedToCar,
      Map<String, String> own = const {},
    }) async {
      final name = '${itemData[root]?['name'] ?? byId[root]?.name ?? ''}';
      final outcome = <String, (String, String)>{root: (state, toCar)};
      for (final (x, onId) in allPartsOn(root, items)) {
        if (!itemData.containsKey(x.id)) {
          itemData[x.id] = (await t.get(itemsRef.doc(x.id))).data();
        }
        if (itemData[x.id] == null) continue;
        final fate = onId == root ? own[x.id] : null;
        if (fate != null) {
          final st = stateOfFate(fate);
          outcome[x.id] = (st, st == 'Removed' ? car : '');
          (add[x.id] ??= []).add(
            partEvent(
              id: evId(p.e),
              act: 'removed',
              date: date,
              car: car,
              job: jobId,
              e: p.e,
              state: st,
            ),
          );
          continue;
        }
        final (pst, pcar) = outcome[onId] ?? (state, toCar);
        outcome[x.id] = (pst, pcar);
        (add[x.id] ??= []).add(
          carriedEvent(
            id: evId(p.e),
            date: date,
            state: pst,
            car: pcar,
            onId: onId,
            note: carriedNote(
              name,
              pst,
              carName: this.car(pcar)?.title ?? '',
              fittedToCar: fittedToCar,
            ),
            job: jobId,
            e: p.e,
          ),
        );
      }
    }

    // Parts this Work done records as fitted where they already were, or
    // whose such record it undoes: their history changes, their place
    // never does.
    final inPlace = <String>{};

    // 1. Reversals of entries changed or taken out.
    for (final p in diff.reverse) {
      for (final id in [if (p.item.isNotEmpty) p.item, ...?carriedBy[p.e]]) {
        final d = itemData[id];
        if (d != null) {
          final h = Item(id, d).history;
          final cancelled = {
            for (final x in h)
              if (x['act'] == 'reversed') '${x['corrects']}',
          };
          for (final x in h) {
            if (x['job'] == jobId &&
                x['e'] == p.e &&
                x['act'] != 'reversed' &&
                !cancelled.contains('${x['id']}')) {
              if (x['note'] == inPlaceNote) inPlace.add(id);
              (add[id] ??= []).add(
                partEvent(
                  id: evId(p.e),
                  act: 'reversed',
                  date: '${x['date'] ?? ''}',
                  job: jobId,
                  e: p.e,
                  corrects: '${x['id']}',
                ),
              );
            }
          }
        }
      }
      if (!p.fitted && p.was.isNotEmpty && p.slot.isNotEmpty) {
        if (await build(car, p.slot) != null) {
          buildSet['$car/${p.slot}'] = {
            'place': p.was['place'] ?? FieldValue.delete(),
            'fate': p.was['fate'] ?? FieldValue.delete(),
            'removedOn': p.was['removedOn'] ?? FieldValue.delete(),
          };
        }
      }
    }

    // 2. New or changed entries.
    final fittedSlots = {
      for (final p in after)
        if (p.fitted && p.slot.isNotEmpty) p.slot,
    };
    final removedHere = {
      for (final p in after)
        if (!p.fitted && p.item.isNotEmpty) p.item,
    };
    final applied = <String, JobPart>{};
    for (final p in diff.apply) {
      if (p.fitted && p.item.isEmpty && p.note.trim().isNotEmpty) {
        // A new part typed by name (no purchase, no price): made here,
        // fitted by this Work done.
        final id = itemsRef.doc().id;
        created[id] = {
          'name': p.note.trim(),
          'partNo': '',
          'brand': '',
          'carId': '',
          'state': 'In stock',
          'location': '',
          'slot': '',
          'costCar': '',
          'cost': '',
          'pb': '',
          'note': '',
          'src': 'fitted',
          if (p.loc.isNotEmpty) 'loc': p.loc,
          'createdAt': date,
          'history': const <Map<String, dynamic>>[],
        };
        itemData[id] = created[id];
        (add[id] ??= []).add(
          partEvent(
            id: evId(p.e),
            act: 'fitted',
            date: date,
            car: car,
            slot: p.slot,
            job: jobId,
            e: p.e,
          ),
        );
        applied[p.e] = JobPart({...p.toMap(), 'item': id});
        continue;
      }
      if (p.fitted) {
        final d = itemData[p.item];
        if (p.item.isEmpty || d == null) {
          w.problems.add('a part picked as fitted no longer exists');
          continue;
        }
        final i = Item(p.item, d);
        // Never two open fits: a part fitted elsewhere now must come off
        // first, unless this fit is dated before its latest event (then
        // it is history only).
        final h = [...i.history, ...?add[p.item]];
        final cur = currentState(h).state;
        final latest = effectiveEvents(h).lastOrNull?.date ?? i.createdAt;
        final where = cur ?? PartState(i.state, i.carId, i.slot, i.on);
        final later =
            periodStart(date).compareTo(periodStart(latest)) >= 0 ||
            latest.isEmpty;
        // Already fitted here (owner 2026-12-24): this Work done records
        // the fitting where the part is now; its place does not change.
        // Its stored state is what the app shows, so that decides; the
        // state, car, line and engine are left exactly as they are.
        if (i.state == 'Fitted' &&
            i.carId == car &&
            (p.slot.isEmpty || p.slot == i.slot)) {
          (add[p.item] ??= []).add(
            partEvent(
              id: evId(p.e),
              act: 'fitted',
              date: date,
              car: car,
              slot: i.slot,
              on: i.on,
              job: jobId,
              e: p.e,
              note: inPlaceNote,
            ),
          );
          inPlace.add(p.item);
          applied[p.e] = i.slot == p.slot
              ? p
              : JobPart({...p.toMap(), 'slot': i.slot});
          continue;
        }
        if (later &&
            where.state == 'Fitted' &&
            (where.car != car || where.slot != p.slot)) {
          w.problems.add(
            '${i.name} is fitted ${where.car == car ? 'in another position' : 'on another car'} '
            'now; record taking it off first',
          );
          continue;
        }
        if (later && (where.state == 'Sold' || where.state == 'Scrapped')) {
          w.problems.add('${i.name} is ${where.state.toLowerCase()}');
          continue;
        }
        if (later && where.state == 'Fitted' && where.on.isNotEmpty) {
          w.problems.add(
            '${i.name} is fitted on '
            '${byId[where.on]?.name ?? 'another part'} now; take it off '
            'that first',
          );
          continue;
        }
        (add[p.item] ??= []).add(
          partEvent(
            id: evId(p.e),
            act: 'fitted',
            date: date,
            car: car,
            slot: p.slot,
            job: jobId,
            e: p.e,
          ),
        );
        // Fitted only when this is its latest event (not back-dated).
        if (later) {
          await carry(
            p.item,
            p,
            state: 'Fitted',
            toCar: car,
            fittedToCar: true,
          );
        }
        applied[p.e] = p;
        continue;
      }
      // Removed.
      final state = stateOfFate(p.fate);
      var item = p.item;
      Map<String, dynamic> was = const {};
      final rec = p.slot.isEmpty ? null : await build(car, p.slot);
      if (item.isEmpty && p.fate != 'discarded') {
        // A part with no record (e.g. a factory part): a new inventory
        // item, with no purchase and no price (board doc 33).
        item = itemsRef.doc().id;
        final name = '${rec?['name'] ?? p.note}'.trim();
        created[item] = {
          'name': name.isEmpty ? 'Removed part' : name,
          'partNo': '${rec?['number'] ?? ''}',
          'brand': '${rec?['brand'] ?? ''}',
          'carId': '',
          'state': 'Fitted',
          'location': '',
          'slot': '',
          'costCar': '',
          'cost': '',
          'pb': '',
          // Typed by name (no build sheet position): the name is the note.
          'note': rec == null ? '' : p.note,
          'src': 'removed',
          if (p.loc.isNotEmpty) 'loc': p.loc,
          'createdAt': date,
          'history': [
            // It was on the car before, from a day not known.
            partEvent(
              id: '$jobId:${p.e}:on',
              act: 'fitted',
              date: '',
              car: car,
              slot: p.slot,
            ),
          ],
        };
        itemData[item] = created[item];
      } else if (item.isNotEmpty && itemData[item] == null) {
        w.problems.add('a part picked as removed no longer exists');
        continue;
      }
      if (item.isNotEmpty) {
        (add[item] ??= []).add(
          partEvent(
            id: evId(p.e),
            act: 'removed',
            date: date,
            car: car,
            slot: p.slot,
            job: jobId,
            e: p.e,
            state: state,
          ),
        );
        if (!created.containsKey(item)) {
          await carry(
            item,
            p,
            state: state,
            toCar: state == 'Removed' ? car : '',
            fittedToCar: false,
            own: p.parts,
          );
        }
      }
      // The position is empty now unless this Work done fits something
      // there: its build record goes off the car, the old values kept.
      // A position holds several parts (strut: mount kit, bump stop,
      // damper…): taking one off leaves it on the car while any other
      // part is still fitted there (UAT V-29).
      final othersThere = <String>[];
      for (final x in (rec?['items'] as List?) ?? const []) {
        final id = '$x';
        if (id == item || removedHere.contains(id)) continue;
        if (!itemData.containsKey(id)) {
          itemData[id] = (await t.get(itemsRef.doc(id))).data();
        }
        if (itemData[id]?['state'] == 'Fitted') othersThere.add(id);
      }
      if (rec != null && !fittedSlots.contains(p.slot) && othersThere.isEmpty) {
        was = {
          'place': rec['place'],
          'fate': rec['fate'],
          'removedOn': rec['removedOn'],
        }..removeWhere((_, v) => v == null);
        buildSet['$car/${p.slot}'] = {
          'place': 'Off the car',
          'fate': buildFateOf(p.fate),
          if (isDay(date)) 'removedOn': date,
        };
      }
      applied[p.e] = JobPart({
        ...p.toMap(),
        'item': item,
        if (was.isNotEmpty) 'was': was,
      });
    }
    if (w.problems.isNotEmpty) return w;

    // The entries as stored, with created ids and earlier places.
    newJob['parts'] = [for (final p in after) (applied[p.e] ?? p).toMap()];

    // 3. Item updates: history, state, alloc, build membership.
    final lines = [
      for (final l in (newJob['lines'] as List?) ?? const [])
        if (l is Map) l,
    ];
    final carrying = {
      for (final p in [for (final p in after) applied[p.e] ?? p])
        if (p.fitted &&
            p.item.isNotEmpty &&
            lines.any((l) => '${l['part'] ?? ''}' == p.e))
          p.item,
    };
    final membership = <String, Map<String, bool>>{}; // car/slot -> add?
    for (final id in {...add.keys, ...carrying, ...created.keys}) {
      final d = itemData[id];
      if (d == null) continue;
      final i = Item(id, d);
      final upd = appendEvents(i, add[id] ?? const [], today: todayStr());
      final out = <String, dynamic>{...upd.update};
      if (add[id] == null) out.remove('history');
      if (inPlace.contains(id)) {
        for (final k in const ['state', 'carId', 'slot', 'on']) {
          out.remove(k);
        }
      }
      // A location picked while fitting a part that had none.
      if (i.loc.isEmpty && !created.containsKey(id)) {
        final l = [
          for (final p in after)
            if (p.item == id && p.loc.isNotEmpty) p.loc,
        ];
        if (l.isNotEmpty) out['loc'] = l.first;
      }
      // The Work done that carries the piece's share (first fit only).
      if (carrying.contains(id)) {
        if (i.alloc.isNotEmpty && i.alloc != jobId) {
          w.problems.add(
            '${i.name}: its purchase share is already carried by another '
            'Work done record. Open this record again',
          );
          continue;
        }
        out['alloc'] = jobId;
      } else if (i.alloc == jobId) {
        out['alloc'] = FieldValue.delete();
      }
      final wasFit = created.containsKey(id)
          ? null
          : (i.state == 'Fitted' && i.slot.isNotEmpty
                ? (i.carId, i.slot)
                : null);
      final nowState = '${out['state'] ?? i.state}';
      final nowSlot = '${out['slot'] ?? i.slot}';
      final nowCar = '${out['carId'] ?? i.carId}';
      final nowFit = nowState == 'Fitted' && nowSlot.isNotEmpty
          ? (nowCar, nowSlot)
          : null;
      if (wasFit != nowFit) {
        if (wasFit != null) {
          (membership['${wasFit.$1}/${wasFit.$2}'] ??= {})[id] = false;
        }
        if (nowFit != null) {
          (membership['${nowFit.$1}/${nowFit.$2}'] ??= {})[id] = true;
        }
      }
      if (upd.uncertain) {
        w.logs.add(
          'Part: ${i.name}: order of events uncertain, state left as it was',
        );
      }
      if (created.containsKey(id)) {
        final data = {...created[id]!, ...out};
        w.writes.add((t) => t.set(itemsRef.doc(id), data));
        w.logs.add(
          created[id]!['src'] == 'fitted'
              ? 'Part: ${i.name} (new, no purchase) fitted in $title'
              : 'Part: ${i.name} taken off, kept as a record ($nowState)',
        );
      } else {
        w.writes.add((t) => t.update(itemsRef.doc(id), out));
        for (final e in add[id] ?? const <Map<String, dynamic>>[]) {
          w.logs.add(
            'Part: ${i.name} ${switch (e['act']) {
              'fitted' => 'fitted',
              'removed' => 'taken off (${e['state']})',
              'carried' => '${e['note']}',
              _ => 'event undone',
            }} in $title',
          );
        }
      }
    }
    if (w.problems.isNotEmpty) return w;
    for (final m in membership.entries) {
      final k = m.key.indexOf('/');
      final c = m.key.substring(0, k), slot = m.key.substring(k + 1);
      if (await build(c, slot) == null) continue;
      final plus = [
        for (final e in m.value.entries)
          if (e.value) e.key,
      ];
      final minus = [
        for (final e in m.value.entries)
          if (!e.value) e.key,
      ];
      w.writes.add((t) {
        if (minus.isNotEmpty) {
          t.update(buildRef(c).doc(slot), {
            'items': FieldValue.arrayRemove(minus),
          });
        }
        if (plus.isNotEmpty) {
          t.update(buildRef(c).doc(slot), {
            'items': FieldValue.arrayUnion(plus),
          });
        }
      });
    }
    for (final b in buildSet.entries) {
      final k = b.key.indexOf('/');
      final c = b.key.substring(0, k), slot = b.key.substring(k + 1);
      w.writes.add((t) => t.update(buildRef(c).doc(slot), b.value));
    }
    return w;
  }

  /// Deletes inventory part [i] through the strict link check (Stage 3,
  /// doc 31): refused while a part needed, a Work done record, a build
  /// sheet position or a photo points at it, or while it is fitted. Needs
  /// a connection. Returns why it was kept ('' list = deleted).
  Future<List<String>> deleteItemChecked(Item i) async {
    final why = <String>[
      if (partsOn(i.id, items).isNotEmpty)
        '${partsOn(i.id, items).length} part(s) are fitted on it; take '
            'them off first',
      for (final c in cars) ...[
        if (buildOf(c.id).any((b) => b.items.contains(i.id)))
          'a build sheet position of ${c.name} holds it',
        if (photosOf(c.id).any((p) => p.parts.contains(i.id)))
          'a photo of ${c.name} shows it',
      ],
    ];
    if (why.isNotEmpty) return why;
    final r = await protectedDelete(
      [
        DelTarget(
          ref: itemsRef.doc(i.id),
          key: itemKey(i.id),
          label: i.name,
          keep: (now) => [
            if ('${now['slot'] ?? ''}'.isNotEmpty || now['state'] == 'Fitted')
              'it is fitted to a car',
          ],
        ),
      ],
      of: 'item-delete',
      what: 'Delete ${i.name}',
    );
    if (r.deleted.isNotEmpty) {
      if (i.carId.isNotEmpty) {
        logChange(i.carId, 'Part deleted: ${i.name}', group: 'Inventory');
      }
      return const [];
    }
    if (r.kept.isNotEmpty) return r.kept;
    if (r.unconfirmed > 0) return const [];
    return [
      'nothing deleted: this needs a connection${r.error.isEmpty ? '' : ' (${r.error})'}',
    ];
  }

  /// Merges [away] into [into], the job the owner picked (v0.29.5).
  /// Money lines of [away] move to [into] first, with their cost shares
  /// handed over in one checked transaction ([saveJobAllocated] with
  /// takeFrom), then wording, records and links follow ([mergeJobsInto]).
  /// A job that fitted or took off parts can only be the one kept. Returns
  /// '' when merged, otherwise why not.
  Future<String> mergeJobsChosen(String car, List<Job> away, Job into) async {
    final others = [
      for (final j in away)
        if (j.id != into.id) j,
    ];
    final withParts = [
      for (final j in others)
        if (j.parts.isNotEmpty) j.title,
    ];
    if (withParts.isNotEmpty) {
      return '${withParts.join(', ')} fitted or took off parts, so it can '
          'only be the job kept';
    }
    var target = into;
    final heavy = [
      for (final j in others)
        if (j.lines.isNotEmpty) j,
    ];
    if (heavy.isNotEmpty) {
      final costs = {
        for (final c in costsOf(car)) c.id: c,
        for (final c in garageCostsAsCosts(gcosts)) c.id: c,
      };
      double whole(String cid) => (costs[cid]?.tutar ?? 0).toDouble();
      final lines = [
        ...((into.data['lines'] as List?) ?? const []),
        for (final j in heavy) ...((j.data['lines'] as List?) ?? const []),
      ];
      final data = {...into.data, 'lines': lines};
      final r = await saveJobAllocated(
        car,
        data,
        id: into.id,
        takeFrom: {
          for (final j in heavy)
            if (jobShares(j.data, whole) case final m when m.isNotEmpty)
              j.id: m,
        },
      );
      if (!r.ok) return r.message.isEmpty ? 'not saved' : r.message;
      target = Job(into.id, data);
    }
    final s = await mergeJobsInto(
      car,
      others,
      target,
      why: 'merged by hand',
      linesMoved: true,
    );
    return s == SyncState.failed ? 'not saved' : '';
  }

  /// Deletes Work done [jobId] of [car]: its part events are reversed and
  /// the shares it carried released, in one transaction (history is never
  /// deleted). Needs a connection when it has parts.
  Future<LinkSave> deleteJobChecked(String car, String jobId) async {
    final ref = jobsRef(car).doc(jobId);
    final local = jobsOf(car).where((j) => j.id == jobId).firstOrNull;
    if (local == null || local.parts.isEmpty) {
      deleteDoc(jobsRef(car), jobId);
      return LinkSave(jobId);
    }
    final logs = <String>[];
    final tx = db.runTransaction((t) async {
      final cur = await t.get(ref);
      final d = cur.data();
      if (d == null) return const <String>[];
      final w = await _jobPartsTx(t, car, jobId, d, {
        'tarih': d['tarih'],
        'title': d['title'],
        'parts': const [],
        'lines': const [],
      });
      if (w.problems.isNotEmpty) return w.problems;
      for (final x in w.writes) {
        x(t);
      }
      t.delete(ref);
      logs.addAll(w.logs);
      return const <String>[];
    });
    final r = await _linkResult(jobId, tx, 'Deleting ${local.title}');
    if (r.ok) {
      for (final l in logs) {
        logChange(car, l, group: 'Inventory');
      }
    }
    return r;
  }
}
