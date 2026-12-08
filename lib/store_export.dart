// Read-only knowledge export: reads every record of every car from the
// server. Part of store.dart so it can use the Store's server reader. It
// never writes, never logs to the notebook and never changes a record.
part of 'store.dart';

extension KnowledgeExport on Store {
  /// All records of car [car] and the garage-wide records that belong to
  /// it, read from the server (never this device's copy). Throws when the
  /// server cannot be read, so a partial export is never offered as whole.
  Future<List<ExportRecord>> readCarKnowledge(String car) async {
    final out = <ExportRecord>[];
    Future<void> read(
      Query<Map<String, dynamic>> q,
      String col, {
      bool Function(Map<String, dynamic>)? keep,
    }) async {
      for (final d in (await serverGet(q)).docs) {
        if (keep == null || keep(d.data())) {
          out.add(ExportRecord(col, d.id, d.data()));
        }
      }
    }

    for (final d in (await serverGet(carsRef)).docs) {
      if (d.id == car) out.add(ExportRecord('car', d.id, d.data()));
    }
    await read(buildRef(car), 'build');
    await read(photosRef(car), 'photos');
    await read(docsRef(car), 'docs');
    await read(notesRef(car), 'notes');
    await read(wishRef(car), 'wish');
    await read(maintRef(car), 'maint');
    await read(jobsRef(car), 'jobs');
    await read(costsRef(car), 'costs');
    await read(budgetRef(car), 'budget');
    await read(xlKeysRef(car), 'xlkeys');
    bool mine(Map<String, dynamic> d, String f) => '${d[f] ?? ''}' == car;
    await read(
      itemsRef,
      'inventory',
      keep: (d) => mine(d, 'carId') || mine(d, 'costCar'),
    );
    await read(shelfRef, 'shelf', keep: (d) => mine(d, 'costCar'));
    await read(partsRef, 'parts', keep: (d) => mine(d, 'carId'));
    await read(
      libraryRef,
      'library',
      keep: (d) {
        final cs = (d['cars'] as List?) ?? const [];
        final was = [
          for (final x in (d['formerCars'] as List?) ?? const [])
            if (x is Map) '${x['id']}',
        ];
        return cs.isEmpty || cs.contains(car) || was.contains(car);
      },
    );
    return out;
  }
}
