// The vehicle Home (redesign stage 1): the car's identity, four quick
// actions and the blocks that matter now (lib/dashboard.dart). On a wide
// screen, what to do on the left and context on the right.
import 'package:material_ui/material_ui.dart';

import '../dashboard.dart';
import '../models.dart';
import '../progress.dart' show projectText;
import '../reconcile.dart' show ReviewKind;
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'build_sheet.dart' show PhotoPage;
import 'docs.dart';
import 'dossier.dart' show IdPanel, TimelinePage;
import 'jobs.dart';
import 'maint.dart';
import 'notebook.dart';
import 'photos_tab.dart';
import 'review_strip.dart' show reviewPageOf;
import 'tidy_car_page.dart';
import 'vehicle.dart' show VSection;

/// One memo for the app: a snapshot of one car's records rebuilds only
/// that car's dashboard.
final dashboardMemo = DashboardMemo();

CarDashboard dashboardOf(Store st, Car car, DateTime today) => dashboardMemo.of(
  car: car,
  wishes: st.wishOf(car.id),
  notes: st.notesOf(car.id),
  maint: st.maintOf(car.id),
  jobs: st.jobsOf(car.id),
  docs: st.docsOf(car.id),
  docsKeys: [st.library, st.docs[car.id]],
  photos: st.photosOf(car.id),
  costs: st.costsOf(car.id),
  budgets: st.budgetOf(car.id),
  items: st.items,
  today: today,
);

class DashboardView extends StatelessWidget {
  final Car car;
  final void Function(VSection, [int]) onOpen;
  const DashboardView({super.key, required this.car, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final d = dashboardOf(st, car, DateTime.now());
    final wide = MediaQuery.sizeOf(context).width >= 1100;
    // Simple by default (owner 2026-12-08): no review or investigation
    // blocks; they come back with Settings > Show everything.
    bool shown(DashBlock b) =>
        st.showAll ||
        (b.kind != BlockKind.review && b.kind != BlockKind.investigations);
    final blocks = d.blocks.where(shown).toList();
    Widget col(List<DashBlock> bs) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final b in bs) _Block(car: car, block: b, onOpen: onOpen),
      ],
    );
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
      children: [
        IdPanel(car: car, compact: true, status: d.status),
        const SizedBox(height: 10),
        _Actions(car: car, actions: d.actions),
        const SizedBox(height: 10),
        _TidyCard(car: car),
        if (blocks.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Nothing needs attention on this car.',
              style: TextStyle(color: PL.muted),
            ),
          )
        else if (wide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: col(d.left.where(shown).toList())),
              const SizedBox(width: 12),
              Expanded(child: col(d.right.where(shown).toList())),
            ],
          )
        else
          col(blocks),
      ],
    );
  }
}

class _Actions extends StatelessWidget {
  final Car car;
  final List<QuickAction> actions;
  const _Actions({required this.car, required this.actions});

  @override
  Widget build(BuildContext context) {
    (IconData, String, VoidCallback) of(QuickAction a) => switch (a) {
      QuickAction.photo => (
        Icons.photo_camera_outlined,
        'Photo',
        () => quickPhoto(context, car),
      ),
      QuickAction.note => (
        Icons.edit_note,
        'Note',
        () => openPage(context, NoteEditor(car: car, kind: 'Note')),
      ),
      QuickAction.question => (
        Icons.help_outline,
        'Question',
        () => openPage(context, NoteEditor(car: car, kind: 'Question')),
      ),
      QuickAction.workDone => (
        Icons.handyman_outlined,
        'Work done',
        () => openPage(context, JobEditor(car: car)),
      ),
      QuickAction.document => (
        Icons.description_outlined,
        'Document',
        () => openPage(context, DocEditor(car: car)),
      ),
    };
    return Row(
      children: [
        for (final (i, a) in actions.indexed) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: Builder(
              builder: (context) {
                final (icon, label, go) = of(a);
                return OutlinedButton(
                  onPressed: go,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, size: 22),
                      const SizedBox(height: 4),
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

class _Block extends StatelessWidget {
  final Car car;
  final DashBlock block;
  final void Function(VSection, [int]) onOpen;
  const _Block({required this.car, required this.block, required this.onOpen});

  /// Where the block's title leads.
  VoidCallback? _more(BuildContext context) => switch (block.kind) {
    BlockKind.project ||
    BlockKind.mustDo ||
    BlockKind.better => () => onOpen(VSection.work),
    BlockKind.wishlist => () => onOpen(VSection.work, 1),
    BlockKind.maintenance => () => onOpen(VSection.maintenance),
    BlockKind.investigations => () => onOpen(VSection.investigations),
    BlockKind.papers => () => onOpen(VSection.documents),
    BlockKind.recent => () => openPage(context, TimelinePage(carId: car.id)),
    BlockKind.attention || BlockKind.review => null,
  };

  void _tap(BuildContext context, Store st, DashLine l) {
    switch (l.target) {
      case LineTarget.wish:
        final w = st.wishOf(car.id).where((w) => w.id == l.id).firstOrNull;
        if (w != null) openPage(context, WishEditor(car: car, item: w));
      case LineTarget.note:
        final n = st.notesOf(car.id).where((n) => n.id == l.id).firstOrNull;
        if (n != null) openPage(context, NoteEditor(car: car, note: n));
      case LineTarget.maint:
        final m = st.maintOf(car.id).where((m) => m.id == l.id).firstOrNull;
        if (m != null) openPage(context, MaintEditor(car: car, item: m));
      case LineTarget.job:
        final j = st.jobsOf(car.id).where((j) => j.id == l.id).firstOrNull;
        if (j != null) openPage(context, JobEditor(car: car, job: j));
      case LineTarget.photo:
        final p = st.photosOf(car.id).where((p) => p.id == l.id).firstOrNull;
        if (p != null) openPage(context, PhotoPage(car: car, photo: p));
      case LineTarget.doc:
        final d = st.docsOf(car.id).where((d) => d.id == l.id).firstOrNull;
        if (d != null) openPage(context, DocEditor(car: car, doc: d));
      case LineTarget.review:
        final k = ReviewKind.values.where((k) => k.name == l.id).firstOrNull;
        if (k != null) openPage(context, reviewPageOf(k, car));
      case LineTarget.none:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = StoreScope.of(context);
    final more = _more(context);
    final p = block.project;
    final accent = switch (block.kind) {
      BlockKind.attention => PL.red,
      BlockKind.review => PL.yellow,
      _ => PL.muted,
    };
    return Card(
      key: ValueKey('block-${block.kind.name}'),
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: more,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 2, 8, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        block.kind.title.toUpperCase(),
                        style: TextStyle(
                          color: accent,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.1,
                        ),
                      ),
                    ),
                    if (more != null)
                      const Icon(
                        Icons.chevron_right,
                        size: 18,
                        color: PL.muted,
                      ),
                  ],
                ),
              ),
            ),
            if (p != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(projectText(p), style: const TextStyle(fontSize: 13)),
                    if (!p.completed && p.total > 0) ...[
                      const SizedBox(height: 4),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(
                          value: p.frac,
                          minHeight: 5,
                          color: PL.green,
                          backgroundColor: PL.border,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            if (block.summary.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
                child: Text(
                  block.summary,
                  style: const TextStyle(fontSize: 13.5),
                ),
              ),
            for (final l in block.lines)
              ListTile(
                // UX-01: the review lines keep their keys.
                key: l.target == LineTarget.review
                    ? ValueKey('review-${l.id}')
                    : null,
                dense: true,
                visualDensity: VisualDensity.compact,
                leading: l.urgent
                    ? const Icon(Icons.error_outline, color: PL.red, size: 20)
                    : null,
                title: Text(l.title, maxLines: 2),
                subtitle: l.sub.isEmpty ? null : Text(l.sub),
                onTap: l.target == LineTarget.none
                    ? null
                    : () => _tap(context, st, l),
              ),
            if (block.more > 0)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                child: Text(
                  'and ${block.more} more',
                  style: const TextStyle(color: PL.muted, fontSize: 12),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Tidy up (owner 2026-12-18): shown only when the car's own records
/// suggest something to link, add or merge.
class _TidyCard extends StatelessWidget {
  final Car car;
  const _TidyCard({required this.car});

  @override
  Widget build(BuildContext context) {
    final n = tidyCountOf(StoreScope.of(context), car);
    if (n == 0) return const SizedBox.shrink();
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        key: const ValueKey('tidy-card'),
        leading: const Icon(Icons.cleaning_services_outlined, color: PL.yellow),
        title: const Text('Tidy up this car'),
        subtitle: Text(
          '$n suggestion${n == 1 ? '' : 's'} from your own records. '
          'Nothing changes until you tick.',
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => openPage(context, TidyCarPage(carId: car.id)),
      ),
    );
  }
}
