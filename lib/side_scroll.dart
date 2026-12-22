// Rows that run off the side of the screen (photos, chips, the year grid)
// with a mouse (owner 2026-12-22): left and right arrows, and click and
// drag. Set once on the app, so every sideways row gets it. Touch is
// untouched, and the arrows show only while a mouse is connected.
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show RendererBinding;
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import 'theme.dart';

class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  // Flutter asks for this around every scrolling area, except page views
  // and one-line text fields, which turn scroll bars off.
  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    final c = details.controller;
    if (axisDirectionToAxis(details.direction) == Axis.vertical || c == null) {
      return super.buildScrollbar(context, child, details);
    }
    return _SideScroll(controller: c, child: child);
  }
}

class _SideScroll extends StatefulWidget {
  final ScrollController controller;
  final Widget child;
  const _SideScroll({required this.controller, required this.child});
  @override
  State<_SideScroll> createState() => _SideScrollState();
}

class _SideScrollState extends State<_SideScroll> {
  bool left = false, right = false; // more to see on that side
  Drag? drag;

  ScrollPosition? get _pos => widget.controller.positions.length == 1
      ? widget.controller.position
      : null;

  bool _seen(ScrollMetrics m) {
    final l = m.extentBefore > 1, r = m.extentAfter > 1;
    if (l == left && r == right) return false;
    void apply() {
      if (mounted) {
        setState(() {
          left = l;
          right = r;
        });
      }
    }

    // A row can move while the page is being laid out.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) => apply());
    } else {
      apply();
    }
    return false;
  }

  void _step(int dir) {
    final p = _pos;
    if (p == null) return;
    p.animateTo(
      (p.pixels + dir * p.viewportDimension * .8).clamp(
        p.minScrollExtent,
        p.maxScrollExtent,
      ),
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final mouse = RendererBinding.instance.mouseTracker;
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (n) => n.depth == 0 && _seen(n.metrics),
      child: NotificationListener<ScrollUpdateNotification>(
        onNotification: (n) => n.depth == 0 && _seen(n.metrics),
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            RawGestureDetector(
              gestures: {
                if (left || right)
                  _MouseDrag: GestureRecognizerFactoryWithHandlers<_MouseDrag>(
                    _MouseDrag.new,
                    (g) => g
                      ..onStart = (d) {
                        drag = _pos?.drag(d, () => drag = null);
                      }
                      ..onUpdate = ((d) => drag?.update(d))
                      ..onEnd = ((d) => drag?.end(d))
                      ..onCancel = (() => drag?.cancel()),
                  ),
              },
              child: widget.child,
            ),
            Positioned.fill(
              child: ListenableBuilder(
                listenable: mouse,
                builder: (context, _) => !mouse.mouseIsConnected
                    ? const SizedBox.shrink()
                    : Stack(
                        children: [if (left) _arrow(-1), if (right) _arrow(1)],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _arrow(int dir) => LayoutBuilder(
    builder: (context, box) => Align(
      // On something tall (the year grid) the middle can be off the screen.
      alignment: Alignment(dir.toDouble(), box.maxHeight > 300 ? -1 : 0),
      child: Semantics(
        button: true,
        label: dir < 0 ? 'Scroll left' : 'Scroll right',
        child: Material(
          key: ValueKey(dir < 0 ? 'side-left' : 'side-right'),
          color: PL.surface,
          elevation: 4,
          shape: const CircleBorder(side: BorderSide(color: PL.muted)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            canRequestFocus: false,
            onTap: () => _step(dir),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(
                dir < 0 ? Icons.chevron_left : Icons.chevron_right,
                size: 24,
                color: PL.text,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Sideways drag with a mouse only. Flutter starts a mouse drag after one
/// pixel, which would swallow clicks on chips and photos when the hand
/// moves a little, so this waits for a clear pull.
class _MouseDrag extends HorizontalDragGestureRecognizer {
  _MouseDrag() : super(supportedDevices: {PointerDeviceKind.mouse});

  @override
  bool hasSufficientGlobalDistanceToAccept(
    PointerDeviceKind pointerDeviceKind,
    double? deviceTouchSlop,
  ) => globalDistanceMoved.abs() > 8;
}
