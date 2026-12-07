// E. Unified subject view: everything known about one technical subject on
// one page: specifications, findings, decisions, photos, documents, what is
// on the shelf, what still has to be obtained and the work history. Costs
// are not shown; a locked link opens them in the private Finances.
import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'demo_data.dart';
import 'frame.dart';
import 'quick_add.dart';
import 'ui.dart';

class SubjectPage extends StatelessWidget {
  final DSubject subject;
  const SubjectPage({super.key, required this.subject});

  @override
  Widget build(BuildContext context) {
    final s = subject;
    final v = vehicleById(s.carId);
    final wide = MediaQuery.sizeOf(context).width >= 1100;

    final specs = Panel(
      title: 'Specifications',
      icon: Icons.tune,
      child: Column(
        children: [
          for (final (k, val) in s.specs)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 130,
                    child: Text(
                      k,
                      style: const TextStyle(fontSize: 13, color: PL.muted),
                    ),
                  ),
                  Expanded(
                    child: Text(val, style: const TextStyle(fontSize: 13.5)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
    final findings = Panel(
      title: 'Findings',
      icon: Icons.search,
      action: 'Add',
      onAction: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) =>
              QuickAddForm(kind: AddKind.finding, vehicle: v, subject: s.id),
        ),
      ),
      child: Column(
        children: [
          for (final (d, t, src) in s.findings)
            Line(
              t,
              sub: '$d · $src',
              lead: const Icon(Icons.circle, size: 8, color: brass),
            ),
        ],
      ),
    );
    final decisions = Panel(
      title: 'Decisions',
      icon: Icons.gavel_outlined,
      child: Column(
        children: [
          for (final d in s.decisions)
            Line(
              d,
              lead: Icon(
                d.startsWith('Decided')
                    ? Icons.check_circle_outline
                    : Icons.help_outline,
                size: 18,
                color: d.startsWith('Decided') ? PL.green : PL.metal,
              ),
            ),
          const SizedBox(height: 4),
          const Text(
            'Outcomes: retain · repair · replace · postpone · reject',
            style: TextStyle(fontSize: 12, color: PL.muted),
          ),
        ],
      ),
    );
    final photos = Panel(
      title: 'Photos',
      icon: Icons.photo_library_outlined,
      action: 'Add',
      onAction: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) =>
              QuickAddForm(kind: AddKind.photo, vehicle: v, subject: s.id),
        ),
      ),
      child: SizedBox(
        height: 132,
        child: ListView(
          scrollDirection: Axis.horizontal,
          children: [
            for (final p in s.photos)
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: PhotoStub(p, size: 128),
              ),
          ],
        ),
      ),
    );
    final docs = Panel(
      title: 'Documents',
      icon: Icons.folder_outlined,
      child: Column(
        children: [
          for (final d in s.docs)
            Line(
              d.title,
              sub: d.kind,
              lead: const Icon(
                Icons.description_outlined,
                size: 18,
                color: PL.muted,
              ),
            ),
        ],
      ),
    );
    final parts = Panel(
      title: 'Parts',
      icon: Icons.inventory_2_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (s.inventory.isNotEmpty) ...[
            const Text(
              'On the shelf or the car',
              style: TextStyle(fontSize: 12.5, color: PL.muted),
            ),
            for (final (n, st) in s.inventory)
              Line(
                n,
                sub: st,
                lead: const Icon(
                  Icons.inventory_2_outlined,
                  size: 18,
                  color: PL.green,
                ),
              ),
          ],
          if (s.procurement.isNotEmpty) ...[
            const SizedBox(height: 6),
            const Text(
              'Needed for the work',
              style: TextStyle(fontSize: 12.5, color: PL.muted),
            ),
            for (final p in s.procurement)
              Line(
                p.name,
                sub: [
                  if (p.quote.isNotEmpty) p.quote,
                  if (p.note.isNotEmpty) p.note,
                ].join(' · '),
                trail: SourceTag(p.source),
              ),
          ],
        ],
      ),
    );
    final history = Panel(
      title: 'Work history',
      icon: Icons.history,
      child: Column(
        children: [
          for (final (d, t) in s.history)
            Line(
              t,
              sub: d,
              lead: const Icon(Icons.build_outlined, size: 18, color: PL.muted),
            ),
        ],
      ),
    );
    final money = Material(
      color: PL.surface2,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => Navigator.of(context).pushNamed('/car/${v.id}/finances'),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: PL.border),
          ),
          child: Row(
            children: [
              const Icon(Icons.lock_outline, color: PL.muted, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Costs are private. ${s.privateCosts} linked '
                  '${s.privateCosts == 1 ? 'cost is' : 'costs are'} in Finances.',
                  style: const TextStyle(fontSize: 13.5),
                ),
              ),
              const Icon(Icons.chevron_right, color: PL.muted),
            ],
          ),
        ),
      ),
    );

    final header = Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: PL.border)),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF26282C), PL.bg],
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${v.car.name} · ${s.path}'.toUpperCase(),
                  style: const TextStyle(
                    fontSize: 11.5,
                    letterSpacing: 1.1,
                    color: PL.muted,
                  ),
                ),
                const SizedBox(height: 2),
                Text(s.title, style: PL.heading(wide ? 30 : 24)),
                const SizedBox(height: 2),
                Text(
                  s.kind,
                  style: const TextStyle(fontSize: 13, color: brass),
                ),
                const SizedBox(height: 8),
                Text(
                  s.status,
                  style: const TextStyle(fontSize: 14, height: 1.3),
                ),
                const SizedBox(height: 6),
                Text(
                  s.summary,
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: PL.muted,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final k in [
                      AddKind.finding,
                      AddKind.photo,
                      AddKind.measurement,
                      AddKind.question,
                    ])
                      ActionChip(
                        avatar: Icon(k.icon, size: 16, color: brass),
                        label: Text(k.short),
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => QuickAddForm(
                              kind: k,
                              vehicle: v,
                              subject: s.id,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );

    final body = wide
        ? SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: pageMax),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      children: [findings, decisions, photos, history],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(children: [specs, parts, docs, money]),
                  ),
                ],
              ),
            ),
          )
        : ListView(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
            children: [
              findings,
              decisions,
              specs,
              photos,
              parts,
              docs,
              history,
              money,
            ],
          );

    return Frame(
      vehicle: v,
      subject: s.id,
      body: Column(
        children: [
          header,
          Expanded(child: body),
        ],
      ),
    );
  }
}
