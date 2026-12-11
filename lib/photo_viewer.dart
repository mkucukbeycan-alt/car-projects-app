// Full-screen photos to swipe through (owner 2026-12-10): left and right
// on the phone, the arrow buttons or the arrow keys on a computer. Pinch,
// scroll or double tap to zoom; while zoomed in, a swipe moves the picture
// instead of changing it.
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'net_photo.dart';

/// One picture in the viewer.
class ViewerPhoto {
  final String url;
  final String title;
  final String subtitle;
  const ViewerPhoto(this.url, this.title, {this.subtitle = ''});
}

/// Opens [photos] full screen at [index].
Future<void> showPhotosFull(
  BuildContext context,
  List<ViewerPhoto> photos, {
  int index = 0,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => PhotoViewerPage(photos: (_) => photos, index: index),
  ),
);

class PhotoViewerPage extends StatefulWidget {
  /// The pictures, read again at each build so a changed or deleted photo
  /// shows at once.
  final List<ViewerPhoto> Function(BuildContext) photos;
  final int index;

  /// Buttons for the picture on show (edit, details...).
  final List<Widget> Function(BuildContext, int)? actions;
  const PhotoViewerPage({
    super.key,
    required this.photos,
    this.index = 0,
    this.actions,
  });
  @override
  State<PhotoViewerPage> createState() => _PhotoViewerPageState();
}

class _PhotoViewerPageState extends State<PhotoViewerPage> {
  late int index = widget.index;
  late final PageController pages = PageController(initialPage: widget.index);
  bool zoomed = false;

  @override
  void dispose() {
    pages.dispose();
    super.dispose();
  }

  void _go(int to, int count) {
    if (to < 0 || to >= count || to == index) return;
    pages.animateToPage(
      to,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = widget.photos(context);
    if (list.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.maybePop(context);
      });
      return const Scaffold(backgroundColor: Colors.black);
    }
    if (index >= list.length) {
      index = list.length - 1;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (pages.hasClients) pages.jumpToPage(index);
      });
    }
    final p = list[index];
    final wide = MediaQuery.sizeOf(context).width >= 600;
    Widget arrow(bool next) => Positioned(
      left: next ? null : 8,
      right: next ? 8 : null,
      top: 0,
      bottom: 0,
      child: Center(
        child: IconButton.filledTonal(
          key: ValueKey(next ? 'photo-next' : 'photo-prev'),
          tooltip: next ? 'Next photo (→)' : 'Previous photo (←)',
          iconSize: 32,
          style: IconButton.styleFrom(
            backgroundColor: Colors.black54,
            foregroundColor: Colors.white,
          ),
          onPressed: () => _go(index + (next ? 1 : -1), list.length),
          icon: Icon(next ? Icons.chevron_right : Icons.chevron_left),
        ),
      ),
    );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
            _go(index + 1, list.length),
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
            _go(index - 1, list.length),
        const SingleActivator(LogicalKeyboardKey.home): () =>
            _go(0, list.length),
        const SingleActivator(LogicalKeyboardKey.end): () =>
            _go(list.length - 1, list.length),
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.maybePop(context),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                if (list.length > 1 || p.subtitle.isNotEmpty)
                  Text(
                    [
                      if (list.length > 1) '${index + 1} of ${list.length}',
                      if (p.subtitle.isNotEmpty) p.subtitle,
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: Colors.white70),
                  ),
              ],
            ),
            actions: widget.actions?.call(context, index),
          ),
          body: Stack(
            children: [
              ScrollConfiguration(
                // A mouse can drag between pictures too.
                behavior: ScrollConfiguration.of(context).copyWith(
                  dragDevices: {
                    PointerDeviceKind.touch,
                    PointerDeviceKind.mouse,
                    PointerDeviceKind.trackpad,
                    PointerDeviceKind.stylus,
                  },
                ),
                child: PageView.builder(
                  controller: pages,
                  physics: zoomed
                      ? const NeverScrollableScrollPhysics()
                      : const PageScrollPhysics(),
                  itemCount: list.length,
                  onPageChanged: (i) => setState(() {
                    index = i;
                    zoomed = false;
                  }),
                  itemBuilder: (context, i) => _Zoomable(
                    key: ValueKey('${list[i].url}#$i'),
                    url: list[i].url,
                    onZoom: (z) {
                      if (i == index && z != zoomed) {
                        setState(() => zoomed = z);
                      }
                    },
                  ),
                ),
              ),
              if (wide && list.length > 1 && index > 0) arrow(false),
              if (wide && list.length > 1 && index < list.length - 1)
                arrow(true),
            ],
          ),
        ),
      ),
    );
  }
}

/// One picture that zooms; tells when it is zoomed in.
class _Zoomable extends StatefulWidget {
  final String url;
  final ValueChanged<bool> onZoom;
  const _Zoomable({super.key, required this.url, required this.onZoom});
  @override
  State<_Zoomable> createState() => _ZoomableState();
}

class _ZoomableState extends State<_Zoomable> {
  final t = TransformationController();
  Offset tap = Offset.zero;

  @override
  void dispose() {
    t.dispose();
    super.dispose();
  }

  bool get _in => t.value.getMaxScaleOnAxis() > 1.01;

  void _toggle() {
    if (_in) {
      t.value = Matrix4.identity();
    } else {
      const s = 2.5;
      t.value = Matrix4.identity()
        ..translateByDouble(-tap.dx * (s - 1), -tap.dy * (s - 1), 0, 1)
        ..scaleByDouble(s, s, 1, 1);
    }
    setState(() {});
    widget.onZoom(_in);
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    onDoubleTapDown: (d) => tap = d.localPosition,
    onDoubleTap: _toggle,
    child: InteractiveViewer(
      transformationController: t,
      maxScale: 8,
      // Not zoomed in, a one-finger drag belongs to the page swipe.
      panEnabled: _in,
      onInteractionEnd: (_) {
        setState(() {});
        widget.onZoom(_in);
      },
      child: Center(
        child: NetPhoto(
          imageUrl: widget.url,
          full: true,
          fit: BoxFit.contain,
          placeholder: (_, _) =>
              const Center(child: CircularProgressIndicator()),
        ),
      ),
    ),
  );
}
