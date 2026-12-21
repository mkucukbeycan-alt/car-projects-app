// Tidy up this car (owner 2026-12-18): the suggestions of
// lib/tidy_car.dart, in four short lists. Nothing changes until the owner
// ticks lines and presses the button under a list; the cross on a line
// means "not the same, don't suggest it again".
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../tidy_car.dart';
import '../widgets.dart';
import 'readiness_view.dart' show claimsOf;
import 'sub_levels_page.dart';
import 'wish_done.dart';
import 'wish_review.dart' show reviewPair;

/// The number of suggestions for [car], for the card on its Home.
int tidyCountOf(Store st, Car car) =>
    tidyCount(
      car: car,
      lines: st.buildOf(car.id),
      items: st.items,
      wishes: st.wishOf(car.id),
      claims: claimsOf(st),
    ) +
    folderSuggestionCount(st, car);

class TidyCarPage extends StatefulWidget {
  final String carId;
  const TidyCarPage({super.key, required this.carId});
  @override
  State<TidyCarPage> createState() => _TidyCarPageState();
}

class _TidyCarPageState extends State<TidyCarPage> {
  /// Keys the owner ticked or unticked against the default.
  final flipped = <String>{};
  bool busy = false;

  /// Unit facts: fact id -> unit line id the owner picked, or [toCard]
  /// for the car's facts card.
  final picked = <String, String>{};
  static const toCard = '@car';

  bool ticked(String key, bool byDefault) => flipped.contains(key) != byDefault;

  void flip(String key) => setState(() {
    if (!flipped.remove(key)) flipped.add(key);
  });

  Future<void> run(Future<void> Function() f) async {
    setState(() => busy = true);
    try {
      await f();
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _box(String key, bool byDefault, Widget title, Widget? sub) =>
      CheckboxListTile(
        key: ValueKey(key),
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        value: ticked(key, byDefault),
        onChanged: busy ? null : (_) => flip(key),
        title: title,
        subtitle: sub,
        secondary: IconButton(
          tooltip: 'Not the same. Don\'t suggest again',
          icon: const Icon(Icons.close, size: 18),
          onPressed: busy
              ? null
              : () => run(
                  () => StoreScope.of(context).dismissTidy(widget.carId, key),
                ),
        ),
      );

  Widget _help(String t) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Text(t, style: const TextStyle(color: PL.muted, fontSize: 12)),
  );

  Widget _apply(String label, int n, VoidCallback go) => Align(
    alignment: Alignment.centerLeft,
    child: Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 12),
      child: FilledButton.icon(
        onPressed: busy || n == 0 ? null : go,
        icon: const Icon(Icons.check, size: 18),
        label: Text('$label ($n)'),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final car = st.car(widget.carId);
    if (car == null) return const DeletedCarPage();
    final lines = st.buildOf(car.id);
    final wishes = st.wishOf(car.id);
    final facts = factSuggestions(car, lines);
    final unitFacts = unitFactSuggestions(car, lines);
    final spares = spareSuggestions(car, lines, st.items);
    final needs = needSuggestions(car, wishes, st.items, claimsOf(st));
    final doubles = wishDoubles(wishes);
    final done = doneNotRecorded(car, wishes);
    final folders = folderSuggestionCount(st, car);
    final none =
        folders == 0 &&
        facts.isEmpty &&
        unitFacts.isEmpty &&
        spares.isEmpty &&
        needs.isEmpty &&
        doubles.isEmpty &&
        done.isEmpty;

    final factsOn = [
      for (final f in facts)
        if (ticked(f.key, false)) f,
    ];
    String? target(UnitFact u) => picked[u.fact.id] ?? u.sure?.id;
    final unitOn = [
      for (final u in unitFacts)
        if (ticked(u.key, u.sure != null) && target(u) != null) u,
    ];
    final sparesOn = [
      for (final p in spares)
        if (ticked(p.key, p.sameNumber)) p,
    ];
    final needsOn = [
      for (final m in needs)
        if (ticked(m.key, m.exact)) m,
    ];

    return Scaffold(
      appBar: AppBar(title: Text('Tidy up · ${car.title}')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          _help(
            'Suggestions found in your own records. Nothing changes until you '
            'tick lines and press the button under a list. The cross means '
            '"not the same": it is not suggested again.',
          ),
          if (none)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Nothing to tidy on this car.',
                style: TextStyle(color: PL.muted),
              ),
            ),

          // Lines used as folders on the parts map (owner 2026-12-18).
          if (folders > 0)
            Card(
              margin: const EdgeInsets.symmetric(vertical: 8),
              child: ListTile(
                key: const Key('tidy-sub-levels'),
                leading: const Icon(
                  Icons.create_new_folder_outlined,
                  color: PL.yellow,
                ),
                title: Text(
                  '$folders line${folders == 1 ? '' : 's'} on the parts map '
                  'look like folders',
                ),
                subtitle: const Text(
                  'Tick which become sub-levels: no status, not counted as '
                  'a part',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => openPage(context, SubLevelsPage(car: car)),
              ),
            ),

          // 2. Spare doubles
          if (spares.isNotEmpty) ...[
            SectionTitle('Same spare in two lists (${spares.length})'),
            _help(
              'A line off the car with no part on it, next to a part in '
              'stock on no line. Linking files the part under the line; it '
              'stays a spare. Same part numbers are ticked for you.',
            ),
            for (final p in spares)
              _box(
                p.key,
                p.sameNumber,
                Text(
                  [
                    p.line.name,
                    if (p.line.number.isNotEmpty) p.line.number,
                  ].join(' · '),
                ),
                Text(
                  'In stock: ${baseName(p.items.first.name)}'
                  '${p.items.length > 1 ? ' ×${p.items.length}' : ''}'
                  ' · ${p.sameNumber ? 'same part number' : 'similar name'}',
                ),
              ),
            _apply(
              'Link',
              sparesOn.length,
              () => run(() async {
                for (final p in sparesOn) {
                  for (final i in p.items) {
                    await st.linkSpare(i, car.id, p.line);
                  }
                }
                flipped.clear();
                if (context.mounted) {
                  snack(context, 'Linked ${sparesOn.length} spares');
                }
              }),
            ),
          ],

          // 3. Parts for planned work
          if (needs.isNotEmpty) ...[
            SectionTitle('Parts for planned work (${needs.length})'),
            _help(
              'Part numbers typed in a planned item that you have in stock. '
              'Adding them lets the item show what is ready. A number that '
              'differs in its last digits is not ticked: check which one is '
              'right first.',
            ),
            for (final m in needs)
              _box(
                m.key,
                m.exact,
                Text(m.wish.title),
                Text(
                  m.exact
                      ? 'In stock: ${baseName(m.items.first.name)}'
                            '${m.items.length > 1 ? ' ×${m.items.length}' : ''}'
                      : 'Typed ${m.number.toUpperCase()}, in stock '
                            '${m.differs}: '
                            '${baseName(m.items.first.name)}. '
                            'Check which number is right.',
                  style: m.exact ? null : const TextStyle(color: PL.yellow),
                ),
              ),
            _apply(
              'Add as parts needed',
              needsOn.length,
              () => run(() async {
                final by = <String, List<NeedMatch>>{};
                for (final m in needsOn) {
                  (by[m.wish.id] ??= []).add(m);
                }
                for (final ms in by.values) {
                  final w = ms.first.wish;
                  final taken = <String>{};
                  final add = <Map<String, dynamic>>[];
                  for (final m in ms) {
                    final n = needFor(w, m, taken);
                    taken.add('${n['k']}');
                    add.add(n);
                  }
                  await st.addWishNeeds(car.id, w, add);
                }
                flipped.clear();
                if (context.mounted) {
                  snack(
                    context,
                    'Added ${needsOn.length} parts to planned work',
                  );
                }
              }),
            ),
          ],

          // 5. Wishlist
          if (doubles.isNotEmpty) ...[
            SectionTitle('Wishlist: same work twice? (${doubles.length})'),
            _help(
              'Items with nearly the same title. Review lets you combine '
              'them, make one a task of the other, or keep both as different '
              'work.',
            ),
            for (final d in doubles)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('${d.a.title}  /  ${d.b.title}'),
                subtitle: Text('${d.a.status} · ${d.b.status}'),
                trailing: TextButton(
                  onPressed: busy
                      ? null
                      : () => reviewPair(context, car, d.a, d.b),
                  child: const Text('Review'),
                ),
              ),
            const SizedBox(height: 12),
          ],
          if (done.isNotEmpty) ...[
            SectionTitle('Done, but not in Work done (${done.length})'),
            _help(
              'Wishlist items ticked Done with no Work done record. Record '
              'one to move it to Work done (you give the date), or leave it.',
            ),
            for (final w in done)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(w.title),
                trailing: Wrap(
                  spacing: 4,
                  children: [
                    TextButton(
                      onPressed: busy
                          ? null
                          : () => run(
                              () => st.dismissTidy(car.id, 'done:${w.id}'),
                            ),
                      child: const Text('Leave'),
                    ),
                    FilledButton.tonal(
                      onPressed: busy
                          ? null
                          : () => run(() async {
                              final r = await askWishDone(context, st, car, w);
                              if (r is RecordDone) {
                                await st.wishToWork(
                                  car.id,
                                  w,
                                  date: r.date,
                                  type: r.type,
                                  src: 'wish',
                                  fitParts: r.fitParts,
                                );
                              } else if (r is JustDone) {
                                await st.dismissTidy(car.id, 'done:${w.id}');
                              }
                            }),
                      child: const Text('Record…'),
                    ),
                  ],
                ),
              ),
          ],
          // 1. Car facts for AI
          if (facts.isNotEmpty) ...[
            SectionTitle('Car facts for AI (${facts.length})'),
            _help(
              'Facts kept on the parts list. Tick the ones every AI chat '
              'should know: they go first in every AI text, whatever the chat '
              'is about. You can edit the card afterwards under Knowledge.',
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: busy
                    ? null
                    : () => setState(() {
                        final all = factsOn.length < facts.length;
                        for (final f in facts) {
                          if (ticked(f.key, false) != all) {
                            if (!flipped.remove(f.key)) flipped.add(f.key);
                          }
                        }
                      }),
                child: Text(
                  factsOn.length < facts.length ? 'Tick all' : 'Untick all',
                ),
              ),
            ),
            for (final f in facts) _box(f.key, false, Text(f.text), null),
            _apply('Add to Car facts for AI', factsOn.length, () {
              final before = car.aiFacts;
              st.saveCar({
                'aiFacts': withFacts(before, factsOn.map((f) => f.text)),
              }, id: car.id);
              setState(flipped.clear);
              snack(
                context,
                'Added ${factsOn.length} lines to Car facts for AI',
              );
            }),
          ],
          // 1b. Facts about one unit (owner 2026-12-18)
          if (unitFacts.isNotEmpty) ...[
            SectionTitle(
              'Facts about one engine, gearbox or axle (${unitFacts.length})',
            ),
            _help(
              'These belong to one unit, not the whole car. Moving puts the '
              'fact in that unit\'s note and removes the fact line; the AI '
              'text then tells it with the unit. Pick the unit where the app '
              'is not sure, or send it to Car facts for AI instead.',
            ),
            for (final u in unitFacts)
              _box(
                u.key,
                u.sure != null,
                Text(u.text),
                Row(
                  children: [
                    const Text('Goes into: '),
                    Flexible(
                      child: DropdownButton<String>(
                        key: ValueKey('to-${u.fact.id}'),
                        isExpanded: true,
                        value: target(u),
                        hint: const Text('Pick the unit'),
                        items: [
                          for (final c in u.choices)
                            DropdownMenuItem(
                              value: c.id,
                              child: Text(
                                c.name,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          const DropdownMenuItem(
                            value: toCard,
                            child: Text('Car facts for AI (whole car)'),
                          ),
                        ],
                        onChanged: busy
                            ? null
                            : (v) => setState(() {
                                if (v == null) return;
                                picked[u.fact.id] = v;
                                if (!ticked(u.key, u.sure != null)) {
                                  if (!flipped.remove(u.key)) {
                                    flipped.add(u.key);
                                  }
                                }
                              }),
                      ),
                    ),
                  ],
                ),
              ),
            _apply(
              'Move',
              unitOn.length,
              () => run(() async {
                final byUnit = <String, List<BuildItem>>{};
                final toCar = <UnitFact>[];
                for (final u in unitOn) {
                  final t = target(u)!;
                  if (t == toCard) {
                    toCar.add(u);
                  } else {
                    (byUnit[t] ??= []).add(u.fact);
                  }
                }
                for (final MapEntry(:key, :value) in byUnit.entries) {
                  final unit = lines.firstWhere((l) => l.id == key);
                  await st.moveFactsToUnit(car.id, unit, value);
                }
                if (toCar.isNotEmpty) {
                  st.saveCar({
                    'aiFacts': withFacts(car.aiFacts, toCar.map((u) => u.text)),
                  }, id: car.id);
                  for (final u in toCar) {
                    await st.dismissTidy(car.id, u.key);
                  }
                }
                flipped.clear();
                picked.clear();
                if (context.mounted) {
                  snack(context, 'Moved ${unitOn.length} facts');
                }
              }),
            ),
          ],
        ],
      ),
    );
  }
}
