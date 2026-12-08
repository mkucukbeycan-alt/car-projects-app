// Financial privacy (redesign §4, board 2026-12-08): ONE definition of what
// is private money information. Every consumer that shows, searches,
// exports or hands records on (search, knowledge export, presentation,
// a future AI context) asks this file instead of keeping its own list.
// Private money is shown only where the owner works with it (Finances,
// cost and budget editors) or when he asks for it explicitly.

/// Collections that are private as a whole.
const privateCollections = {'costs', 'budget', 'gcosts'};

/// Search result groups that come from private collections.
const privateSearchGroups = {'Costs', 'Budget', 'Garage running costs'};

/// Amount fields on records that are otherwise not private.
const privateFields = <String, Set<String>>{
  'car': {'faiz', 'stopaj', 'margin', 'saleTutar', 'salePb', 'xlSettings'},
  'inventory': {'unitCost', 'pb'},
  'parts': {'tutar', 'pb', 'price'},
};

/// Fields inside each job line that carry money.
const privateJobLineFields = {'tutar', 'pb', 'shares'};

bool isPrivateCollection(String col) => privateCollections.contains(col);

/// [data] of a record in collection [col] without its private money
/// fields. Links to costs stay, as ids only (they say that a cost exists,
/// not what it was).
Map<String, dynamic> withoutPrivate(String col, Map<String, dynamic> data) {
  final drop = privateFields[col] ?? const <String>{};
  final out = <String, dynamic>{
    for (final e in data.entries)
      if (!drop.contains(e.key)) e.key: e.value,
  };
  // Shelf uses: the charge to a car is money (v0.24.4).
  if (col == 'shelf' && out['uses'] is List) {
    out['uses'] = [
      for (final u in out['uses'] as List)
        if (u is Map)
          {
            for (final e in u.entries)
              if (e.key != 'charge') e.key: e.value,
          }
        else
          u,
    ];
  }
  if (col == 'jobs' && out['lines'] is List) {
    out['lines'] = [
      for (final l in out['lines'] as List)
        if (l is Map)
          {
            for (final e in l.entries)
              if (!privateJobLineFields.contains(e.key)) e.key: e.value,
          }
        else
          l,
    ];
  }
  return out;
}
