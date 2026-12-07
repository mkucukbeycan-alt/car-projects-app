// The first tab of a car: cover photo, identity, restoration progress, the
// catalogue at a glance, latest photos, before and after, what's due next,
// the latest jobs, and money last (owner only: nothing here is shared).
import 'package:garage_money/garage_money.dart';
import 'package:material_ui/material_ui.dart';

import '../calc.dart';
import '../format.dart';
import '../models.dart';
import '../net_photo.dart';
import '../plan.dart';
import '../progress.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'jobs.dart';
import 'build_sheet.dart' show PhotoTile, PhotoPage;
import 'car_editor.dart';
import 'car_page.dart' show CarSection;
import 'maint.dart';
import 'spec.dart';

class CarOverview extends StatefulWidget {
  final Car car;
  final CarTotals totals;
  final ValueChanged<CarSection> onOpen;
  const CarOverview({
    super.key,
    required this.car,
    required this.totals,
    required this.onOpen,
  });
  @override
  State<CarOverview> createState() => _CarOverviewState();
}

class _CarOverviewState extends State<CarOverview> {
  double? margin; // while sliding; saved when the finger lifts

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final car = widget.car;
    final t = widget.totals;
    final m = st.money;
    final cur = car.currency;
    final mg = margin ?? car.margin ?? .2;
    final priced = Car(car.id, {
      'currency': car.currency,
      'margin': mg,
      'faiz': car.faiz,
    });
    final today = todayStr();
    final dues = [
      for (final x in st.maintOf(car.id))
        dueOf(x, today, carKm: car.km, jobs: st.jobsOf(car.id)),
    ]..sort((a, b) => a.state.index.compareTo(b.state.index));
    final next = dues
        .where((d) => d.state.index <= DueState.soon.index)
        .take(4)
        .toList();
    final jobs = st.jobsOf(car.id).take(3).toList();
    final b = t.budgetLeft;
    final parts = st.buildOf(car.id).where((b) => b.isPart).toList();
    final photos = [...st.photosOf(car.id)]
      ..sort((a, b) => b.when.compareTo(a.when));
    final before = photos.where((p) => p.role == 'Before').lastOrNull;
    final after = photos.where((p) => p.role == 'After').firstOrNull;
    final prog = restorationProgress(
      car,
      st.wishOf(car.id),
      st.budgetOf(car.id),
      st.costsOf(car.id),
      m,
    );
    return ListView(
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        if (car.photo.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: NetPhoto(imageUrl: car.photo, fit: BoxFit.cover),
              ),
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: OutlinedButton.icon(
              icon: const Icon(Icons.add_photo_alternate_outlined),
              label: const Text('Add a cover photo'),
              onPressed: () => openPage(context, CarEditor(car: car)),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                [
                  if (car.year != null) '${car.year}',
                  car.make,
                  car.model,
                  car.color,
                ].where((x) => x.isNotEmpty).join(' · '),
                style: PL.heading(18),
              ),
              const SizedBox(height: 2),
              Text(
                [
                  if (car.plate.isNotEmpty) car.plate,
                  if (car.vin.isNotEmpty) 'VIN ${car.vin}',
                  if (car.km != null) '${nf(car.km)} km',
                ].join(' · '),
                style: const TextStyle(color: PL.muted, fontSize: 12),
              ),
            ],
          ),
        ),
        SpecCard(car: car),
        if (prog.total > 0) ...[
          SectionTitle(
            'Progress',
            trailing: TextButton(
              onPressed: () => widget.onOpen(CarSection.plan),
              child: const Text('To do'),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: prog.frac,
                    minHeight: 10,
                    color: PL.green,
                    backgroundColor: PL.border,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  progressText(prog),
                  style: const TextStyle(fontSize: 12, color: PL.muted),
                ),
              ],
            ),
          ),
        ],
        const SectionTitle('Catalogue'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(
            spacing: 26,
            runSpacing: 12,
            children: [
              InkWell(
                onTap: () => widget.onOpen(CarSection.parts),
                child: Stat('${parts.length}', 'Parts catalogued'),
              ),
              InkWell(
                onTap: () => widget.onOpen(CarSection.parts),
                child: Stat(
                  '${parts.where((b) => b.changed).length}',
                  'Not original',
                  color: PL.orange,
                ),
              ),
              InkWell(
                onTap: () => widget.onOpen(CarSection.photos),
                child: Stat('${photos.length}', 'Photos'),
              ),
              InkWell(
                onTap: () => widget.onOpen(CarSection.notebook),
                child: Stat(
                  '${st.notesOf(car.id).where((n) => n.open).length}',
                  'Open questions',
                  color: PL.yellow,
                ),
              ),
            ],
          ),
        ),
        if (photos.isNotEmpty) ...[
          SectionTitle(
            'Latest photos',
            trailing: TextButton(
              onPressed: () => widget.onOpen(CarSection.photos),
              child: const Text('All'),
            ),
          ),
          SizedBox(
            height: 96,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                for (final p in photos.take(12))
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: PhotoTile(
                      p,
                      size: 96,
                      onTap: () =>
                          openPage(context, PhotoPage(car: car, photo: p)),
                    ),
                  ),
              ],
            ),
          ),
        ],
        if (before != null && after != null) ...[
          const SectionTitle('Before and after'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                for (final (label, p) in [('Before', before), ('After', after)])
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(3),
                      child: InkWell(
                        onTap: () =>
                            openPage(context, PhotoPage(car: car, photo: p)),
                        child: Column(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: AspectRatio(
                                aspectRatio: 4 / 3,
                                child: NetPhoto(
                                  imageUrl: p.url,
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '$label · ${fmtD(p.when)}',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
        // ---- maintenance ----
        SectionTitle(
          'Maintenance due',
          trailing: TextButton(
            onPressed: () => widget.onOpen(CarSection.maintenance),
            child: const Text('All'),
          ),
        ),
        for (final d in next)
          ListTile(
            dense: true,
            leading: Icon(Icons.circle, size: 12, color: dueColor(d.state)),
            title: Text(d.item.item),
            subtitle: Text(dueText(d)),
            trailing: IconButton(
              tooltip: 'Log as done',
              icon: const Icon(Icons.check_circle_outline),
              onPressed: () => logDone(context, st, car, d.item),
            ),
          ),
        if (next.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              dues.isEmpty
                  ? 'No maintenance plan yet.'
                  : 'Nothing due this year or next. '
                        '${dues.where((d) => d.state == DueState.unknown).length} '
                        'job(s) never logged.',
              style: const TextStyle(color: PL.muted),
            ),
          ),

        // ---- latest jobs ----
        SectionTitle(
          'Latest jobs',
          trailing: TextButton(
            onPressed: () => widget.onOpen(CarSection.jobs),
            child: const Text('All'),
          ),
        ),
        for (final j in jobs)
          ListTile(
            dense: true,
            leading: Container(width: 4, height: 28, color: typeColor(j.type)),
            minLeadingWidth: 4,
            title: Text(j.title),
            subtitle: Text('${fmtD(j.tarih)} · ${j.lines.length} line(s)'),
            trailing: Text(cm(jobTotal(j, car, st.costsOf(car.id), m), cur)),
          ),
        if (jobs.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'No jobs logged yet.',
              style: TextStyle(color: PL.muted),
            ),
          ),
        if (car.notes.isNotEmpty) ...[
          const SectionTitle('Notes'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(car.notes),
          ),
        ],
        SectionTitle(
          'Money',
          trailing: TextButton(
            onPressed: () => widget.onOpen(CarSection.costs),
            child: const Text('Costs'),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
          child: Wrap(
            spacing: 26,
            runSpacing: 12,
            children: [
              Stat(cm(t.spent, cur), 'Spent so far'),
              Stat(
                cm(t.of(t.byType[CostType.restoration]), cur),
                'Restoration & Upgrade',
                size: 20,
                color: typeColor(CostType.restoration),
              ),
              Stat(
                cm(t.of(t.byType[CostType.maintenance]), cur),
                'Maintenance',
                size: 20,
                color: typeColor(CostType.maintenance),
              ),
              Stat(
                tl(t.all.tlWithInterest),
                'TL with ${nf(car.faiz * 100, 0)}% deposit interest',
                size: 20,
              ),
              if (b > 0)
                Stat(
                  cm(t.projected, cur),
                  'With open budget',
                  size: 20,
                  color: PL.yellow,
                ),
              if (car.km != null) Stat(nf(car.km), 'Km', size: 20),
            ],
          ),
        ),

        // ---- asking price with margin ----
        SectionTitle(
          'Asking price',
          trailing: Text(
            'only you see this',
            style: const TextStyle(color: PL.muted, fontSize: 11),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text('Margin ${nf(mg * 100, 0)}%', style: PL.heading(18)),
                  Expanded(
                    child: Slider(
                      value: mg.clamp(0, 1),
                      min: 0,
                      max: 1,
                      divisions: 100,
                      label: '${nf(mg * 100, 0)}%',
                      onChanged: (v) => setState(() => margin = v),
                      onChangeEnd: (v) {
                        st.saveCar({
                          'margin': (v * 100).round() / 100,
                        }, id: car.id);
                      },
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 26,
                runSpacing: 10,
                children: [
                  Stat(
                    cm(askingPrice(priced, t), cur),
                    b > 0
                        ? 'Spent + open budget, +${nf(mg * 100, 0)}%'
                        : 'Spent +${nf(mg * 100, 0)}%',
                    color: PL.green,
                  ),
                  for (final p in t.byProject.keys)
                    Stat(
                      cm(askingPrice(priced, t, without: p), cur),
                      'Without $p',
                      size: 20,
                      color: PL.green,
                    ),
                  Stat(
                    tl(askingPriceTl(priced, t, m)),
                    'TL basis, with deposit interest',
                    size: 20,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              const Text(
                'Same rule as your sheet: (spent + what open budget lines still '
                'need) × (1 + margin). Open budget lines use today\'s rate.',
                style: TextStyle(color: PL.muted, fontSize: 12),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
