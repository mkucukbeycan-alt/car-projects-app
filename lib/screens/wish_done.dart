// A wishlist item ticked Done (owner 2026-12-15): offers to record it as
// Work done in the same step. The date is always asked, never assumed;
// the item's photos, title and notes carry over and both link each other.
import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../hdate.dart' show histSortKey;
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';

/// What the owner chose when ticking a wishlist item Done.
sealed class WishDone {
  const WishDone();
}

/// Only tick it Done (no Work done record).
class JustDone extends WishDone {
  const JustDone();
}

/// Record it as Work done on [date] as [type].
class RecordDone extends WishDone {
  final String date;
  final CostType type;
  const RecordDone(this.date, this.type);
}

/// The type a new Work done of [car] most likely has: the one most of its
/// records have (restoration for a car with none).
CostType usualJobType(Store st, String car) {
  var m = 0, r = 0;
  for (final j in st.jobsOf(car)) {
    if (j.type == CostType.maintenance) m++;
    if (j.type == CostType.restoration) r++;
  }
  return m > r ? CostType.maintenance : CostType.restoration;
}

/// The latest date among [w]'s photos (when taken, else uploaded), or ''.
String lastPhotoDate(Store st, String car, WishItem w) {
  final ids = w.photos.toSet();
  final ds = [
    for (final p in st.photosOf(car))
      if (ids.contains(p.id) && p.when.isNotEmpty) p.when,
  ]..sort((a, b) => histSortKey(a).compareTo(histSortKey(b)));
  return ds.isEmpty ? '' : ds.last;
}

/// Asks whether ticking [w] Done also records it as Work done. Null =
/// cancelled (nothing changes).
Future<WishDone?> askWishDone(
  BuildContext context,
  Store st,
  Car car,
  WishItem w,
) async {
  var date = '';
  var type = usualJobType(st, car.id);
  final last = lastPhotoDate(st, car.id, w);
  return showDialog<WishDone>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, set) => AlertDialog(
        title: Text('Done: ${w.title}'),
        content: SizedBox(
          width: 420,
          child: ListView(
            shrinkWrap: true,
            children: [
              const Text('Record it as Work done too?'),
              const SizedBox(height: 4),
              Text(
                '${['Its title and notes go into the Work done record', if (w.photos.isNotEmpty) w.photos.length == 1 ? 'with its photo' : 'with its ${w.photos.length} photos', if (w.lines.isNotEmpty) w.lines.length == 1 ? '${w.photos.isEmpty ? 'with' : 'and'} its cost' : '${w.photos.isEmpty ? 'with' : 'and'} its ${w.lines.length} costs'].join(' ')}. ${w.lines.isEmpty
                    ? 'Costs can be added there later.'
                    : w.lines.length == 1
                    ? 'The cost moves there, so it is linked once.'
                    : 'The costs move there, so they are linked once.'}',
                style: const TextStyle(color: PL.muted, fontSize: 12),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                key: const ValueKey('wish-done-date'),
                icon: const Icon(Icons.event),
                label: Text(
                  date.isEmpty ? 'When was it finished?' : fmtD(date),
                ),
                onPressed: () async {
                  final p = await pickHistDate(
                    d,
                    date,
                    title: 'When was it finished?',
                    auto: last.isEmpty
                        ? null
                        : (
                            'Date of its last photo (${fmtD(last)})',
                            () async => last,
                          ),
                  );
                  if (p != null) set(() => date = p);
                },
              ),
              const SizedBox(height: 8),
              SegmentedButton<CostType>(
                segments: const [
                  ButtonSegment(
                    value: CostType.maintenance,
                    label: Text('Maintenance'),
                  ),
                  ButtonSegment(
                    value: CostType.restoration,
                    label: Text('Restoration & Upgrade'),
                  ),
                ],
                selected: {type},
                showSelectedIcon: false,
                onSelectionChanged: (v) => set(() => type = v.first),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Cancel'),
          ),
          TextButton(
            key: const ValueKey('wish-done-only'),
            onPressed: () => Navigator.pop(d, const JustDone()),
            child: const Text('Only tick Done'),
          ),
          FilledButton(
            key: const ValueKey('wish-done-record'),
            onPressed: date.isEmpty
                ? null
                : () => Navigator.pop(d, RecordDone(date, type)),
            child: const Text('Record as Work done'),
          ),
        ],
      ),
    ),
  );
}

/// Ticks [w] Done from a list: asks first when it has no Work done yet.
Future<void> tickWishDone(
  BuildContext context,
  Store st,
  Car car,
  WishItem w,
) async {
  if (w.job.isNotEmpty) return st.setWishStatus(car.id, w, 'Done');
  final r = await askWishDone(context, st, car, w);
  switch (r) {
    case null:
      return;
    case JustDone():
      st.setWishStatus(car.id, w, 'Done');
    case RecordDone(:final date, :final type):
      await st.wishToWork(car.id, w, date: date, type: type, src: 'wish');
      if (context.mounted) snack(context, 'Recorded as Work done: ${w.title}');
  }
}
