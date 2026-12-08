// Shared pieces of the redesign prototype: panels, necessity and source
// tags, photo placeholders and the demo banner. Colours come from the
// existing palette (theme.dart PL): charcoal, graphite, workshop red, brass,
// restrained green.
import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'demo_data.dart';

const brass = PL.yellow;

/// Readable width for technical pages on a desktop.
const pageMax = 1180.0;

bool isWide(BuildContext context) => MediaQuery.sizeOf(context).width >= 900;

/// A graphite panel with a heading, used for every dashboard block.
class Panel extends StatelessWidget {
  final String title;
  final IconData icon;
  final Widget child;
  final String? action;
  final VoidCallback? onAction;
  final bool pinned;
  final Color accent;
  const Panel({
    super.key,
    required this.title,
    required this.icon,
    required this.child,
    this.action,
    this.onAction,
    this.pinned = false,
    this.accent = brass,
  });

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    decoration: BoxDecoration(
      color: PL.surface2,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: PL.border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: onAction,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(10)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 8, 6),
            child: Row(
              children: [
                Icon(icon, size: 18, color: accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title.toUpperCase(),
                    style: const TextStyle(
                      fontSize: 12.5,
                      letterSpacing: 1.1,
                      fontWeight: FontWeight.w700,
                      color: PL.metal,
                    ),
                  ),
                ),
                if (pinned)
                  const Padding(
                    padding: EdgeInsets.only(right: 4),
                    child: Icon(Icons.push_pin, size: 14, color: PL.muted),
                  ),
                if (action != null)
                  Text(
                    action!,
                    style: const TextStyle(fontSize: 12.5, color: PL.muted),
                  ),
                if (onAction != null)
                  const Icon(Icons.chevron_right, size: 18, color: PL.muted),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 2, 14, 14),
          child: child,
        ),
      ],
    ),
  );
}

/// One row inside a panel: leading mark, text, optional trailing.
class Line extends StatelessWidget {
  final Widget? lead;
  final String text;
  final String? sub;
  final Widget? trail;
  final VoidCallback? onTap;
  const Line(
    this.text, {
    super.key,
    this.lead,
    this.sub,
    this.trail,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (lead != null) ...[
            Padding(padding: const EdgeInsets.only(top: 1), child: lead),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  text,
                  style: const TextStyle(fontSize: 14.5, height: 1.25),
                ),
                if (sub != null && sub!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      sub!,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: PL.muted,
                        height: 1.25,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (trail != null) ...[const SizedBox(width: 8), trail!],
        ],
      ),
    ),
  );
}

Color needColor(Need n) => switch (n) {
  Need.must => PL.red,
  Need.better => brass,
  Need.wish => PL.muted,
  Need.investigating => PL.metal,
};

IconData needIcon(Need n) => switch (n) {
  Need.must => Icons.priority_high,
  Need.better => Icons.thumb_up_alt_outlined,
  Need.wish => Icons.star_border,
  Need.investigating => Icons.help_outline,
};

/// The necessity tag: a small outlined label, never a counter.
class NeedTag extends StatelessWidget {
  final Need need;
  final bool selected;
  const NeedTag(this.need, {super.key, this.selected = false});
  @override
  Widget build(BuildContext context) {
    final c = needColor(need);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: selected ? c.withValues(alpha: .22) : null,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: c.withValues(alpha: .8)),
      ),
      child: Text(
        need.label,
        style: TextStyle(fontSize: 11, color: c, fontWeight: FontWeight.w600),
      ),
    );
  }
}

IconData sourceIcon(Source s) => switch (s) {
  Source.inHand => Icons.check_circle,
  Source.ordered => Icons.local_shipping_outlined,
  Source.local => Icons.storefront_outlined,
  Source.overseas => Icons.flight_land_outlined,
  Source.atVisit => Icons.garage_outlined,
  Source.opportunistic => Icons.visibility_outlined,
};

Color sourceColor(Source s) => switch (s) {
  Source.inHand => PL.green,
  Source.ordered => PL.green,
  Source.overseas => brass,
  _ => PL.muted,
};

class SourceTag extends StatelessWidget {
  final Source source;
  const SourceTag(this.source, {super.key});
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(sourceIcon(source), size: 14, color: sourceColor(source)),
      const SizedBox(width: 4),
      Text(
        source.label,
        style: TextStyle(fontSize: 11.5, color: sourceColor(source)),
      ),
    ],
  );
}

/// Parts readiness as filled and empty pips, so it reads at a glance
/// without being a score.
class Pips extends StatelessWidget {
  final int have;
  final int total;
  const Pips(this.have, this.total, {super.key});
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var i = 0; i < total; i++)
        Container(
          width: 9,
          height: 9,
          margin: const EdgeInsets.only(right: 3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: i < have ? PL.green : null,
            border: Border.all(
              color: i < have ? PL.green : PL.border,
              width: 1.5,
            ),
          ),
        ),
    ],
  );
}

/// Stand-in for a real photo: demo data carries no pictures.
class PhotoStub extends StatelessWidget {
  final DPhoto photo;
  final double size;
  const PhotoStub(this.photo, {super.key, this.size = 120});
  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: size * .72,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF3B3E44), Color(0xFF26282C)],
            ),
            border: Border.all(color: PL.border),
          ),
          child: Stack(
            children: [
              const Center(
                child: Icon(
                  Icons.photo_outlined,
                  color: Color(0xFF6B6F75),
                  size: 28,
                ),
              ),
              Positioned(
                left: 5,
                bottom: 5,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(3),
                  ),
                  child: Text(
                    photo.role,
                    style: const TextStyle(fontSize: 9.5, color: PL.metal),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Text(
          photo.caption,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 11.5, height: 1.2),
        ),
        Text(
          photo.date,
          style: const TextStyle(fontSize: 10.5, color: PL.muted),
        ),
      ],
    ),
  );
}

/// Small strip saying this is a prototype with demo data.
class DemoBanner extends StatelessWidget {
  const DemoBanner({super.key});
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    color: const Color(0xFF2A2214),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
    child: const Text(
      'REDESIGN PROTOTYPE · DEMONSTRATION DATA · NOTHING IS SAVED',
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: 10, letterSpacing: 1.2, color: brass),
    ),
  );
}

IconData eventIcon(String kind) => switch (kind) {
  'photo' => Icons.photo_camera_outlined,
  'note' => Icons.edit_note,
  'work' => Icons.build_outlined,
  'purchase' => Icons.shopping_bag_outlined,
  'document' => Icons.description_outlined,
  'measurement' => Icons.straighten,
  _ => Icons.circle_outlined,
};

void demoSnack(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

/// A heading between groups inside a section page.
class GroupTitle extends StatelessWidget {
  final String text;
  final String? hint;
  final Color color;
  const GroupTitle(this.text, {super.key, this.hint, this.color = PL.metal});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 14, 2, 6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          text.toUpperCase(),
          style: TextStyle(
            fontSize: 12.5,
            letterSpacing: 1.1,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
        if (hint != null)
          Text(hint!, style: const TextStyle(fontSize: 12, color: PL.muted)),
      ],
    ),
  );
}
