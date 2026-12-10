// The crop and rotate screen (owner 2026-12-10). It works on the picture
// as the screen draws it, so what is kept is exactly the box the owner
// sees. Nothing changes until "Done"; with no change the picture is
// returned untouched (its EXIF and quality intact).
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'photo_edit.dart';
import 'theme.dart';

/// Opens the editor on [bytes]; returns the edited JPEG, the same bytes
/// when nothing was changed, or null when the owner backed out.
Future<Uint8List?> editPhoto(
  BuildContext context,
  Uint8List bytes, {
  String done = 'Done',
}) => Navigator.of(context).push<Uint8List>(
  MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => PhotoEditorPage(bytes: bytes, done: done),
  ),
);

/// Crop shapes: free, or width:height of the box.
const cropShapes = <String, double?>{
  'Free': null,
  'Square': 1,
  '4:3': 4 / 3,
  '3:2': 3 / 2,
  '16:9': 16 / 9,
};

class PhotoEditorPage extends StatefulWidget {
  final Uint8List bytes;
  final String done;
  const PhotoEditorPage({super.key, required this.bytes, this.done = 'Done'});
  @override
  State<PhotoEditorPage> createState() => _PhotoEditorPageState();
}

class _PhotoEditorPageState extends State<PhotoEditorPage> {
  late final MemoryImage image = MemoryImage(widget.bytes);
  Size? size; // the picture as drawn, upright, before any turn
  int turns = 0;
  bool flip = false;
  Rect box = const Rect.fromLTWH(0, 0, 1, 1); // fractions of the view
  String shape = 'Free';
  bool tall = false; // the shape stood on its end (3:4 instead of 4:3)
  bool busy = false;
  String? error;
  ImageStream? _stream;
  ImageStreamListener? _listener;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_stream != null) return;
    _stream = image.resolve(createLocalImageConfiguration(context));
    _listener = ImageStreamListener(
      (info, _) {
        if (mounted && size == null) {
          setState(
            () => size = Size(
              info.image.width.toDouble(),
              info.image.height.toDouble(),
            ),
          );
        }
      },
      onError: (e, _) {
        if (mounted) setState(() => error = 'Could not read this picture.');
      },
    );
    _stream!.addListener(_listener!);
  }

  @override
  void dispose() {
    if (_listener != null) _stream?.removeListener(_listener!);
    super.dispose();
  }

  /// The view's size: the picture turned as asked.
  Size get view => turns.isOdd ? Size(size!.height, size!.width) : size!;

  bool get changed =>
      turns != 0 ||
      flip ||
      box.left > .001 ||
      box.top > .001 ||
      box.width < .999 ||
      box.height < .999;

  void _turn(int dir) => setState(() {
    // A turn of the mirrored view is the other turn of the picture.
    turns = (turns + (flip ? -dir : dir)) % 4;
    var (l, t, w, h) = (box.left, box.top, box.width, box.height);
    // Turn the kept box with the picture (left = three right turns).
    for (var i = 0; i < (dir > 0 ? 1 : 3); i++) {
      (l, t, w, h) = turnBox(l, t, w, h);
    }
    box = Rect.fromLTWH(l, t, w, h);
    if (cropShapes[shape] != null) box = _fit(box.center);
  });

  void _flip() => setState(() {
    flip = !flip;
    final (l, t, w, h) = flipBox(box.left, box.top, box.width, box.height);
    box = Rect.fromLTWH(l, t, w, h);
  });

  double? get _ratio {
    final r = cropShapes[shape];
    if (r == null) return null;
    return tall ? 1 / r : r;
  }

  /// The biggest box of the chosen shape, around [c] where it fits.
  Rect _fit(Offset c) {
    final r = _ratio;
    if (r == null) return box;
    final v = view;
    // In fractions: width/height = r * (view height / view width).
    final k = r * v.height / v.width;
    var w = 1.0, h = w / k;
    if (h > 1) {
      h = 1;
      w = k;
    }
    final l = (c.dx - w / 2).clamp(0.0, 1 - w);
    final t = (c.dy - h / 2).clamp(0.0, 1 - h);
    return Rect.fromLTWH(l, t, w, h);
  }

  void _pickShape(String s) => setState(() {
    if (s == shape && cropShapes[s] != null && s != 'Square') {
      tall = !tall;
    } else {
      shape = s;
      tall = view.height > view.width && cropShapes[s] != 1;
    }
    if (cropShapes[shape] == null) return;
    box = _fit(const Offset(.5, .5));
  });

  void _reset() => setState(() {
    turns = 0;
    flip = false;
    shape = 'Free';
    tall = false;
    box = const Rect.fromLTWH(0, 0, 1, 1);
  });

  Future<void> _done() async {
    if (!changed) {
      Navigator.pop(context, widget.bytes);
      return;
    }
    setState(() => busy = true);
    try {
      final out = await compute(applyPhotoEditJob, (
        widget.bytes,
        PhotoEdit(
          turns: turns,
          flip: flip,
          left: box.left,
          top: box.top,
          width: box.width,
          height: box.height,
        ),
        size!.width.round(),
        size!.height.round(),
      ));
      if (mounted) Navigator.pop(context, out);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = 'Could not change this picture: $e';
        });
      }
    }
  }

  /// One corner (or the whole box, [move]) dragged by [d] screen points
  /// on a view drawn [s] big.
  void _drag(Offset d, Size s, {bool move = false, int corner = 0}) {
    final dx = d.dx / s.width, dy = d.dy / s.height;
    const min = .06;
    setState(() {
      if (move) {
        final l = (box.left + dx).clamp(0.0, 1 - box.width);
        final t = (box.top + dy).clamp(0.0, 1 - box.height);
        box = Rect.fromLTWH(l, t, box.width, box.height);
        return;
      }
      // Corners: 0 top left, 1 top right, 2 bottom right, 3 bottom left.
      final left = corner == 0 || corner == 3;
      final top = corner == 0 || corner == 1;
      var l = box.left, t = box.top, r = box.right, b = box.bottom;
      if (left) {
        l = (l + dx).clamp(0.0, r - min);
      } else {
        r = (r + dx).clamp(l + min, 1.0);
      }
      if (top) {
        t = (t + dy).clamp(0.0, b - min);
      } else {
        b = (b + dy).clamp(t + min, 1.0);
      }
      final ratio = _ratio;
      if (ratio != null) {
        // Keep the shape: the height follows the width, from the corner
        // that stays put, and both shrink if it would run off the picture.
        final k = ratio * view.height / view.width;
        var w = r - l, h = w / k;
        final room = top ? b : 1 - t;
        if (h > room) {
          h = room;
          w = h * k;
        }
        if (left) {
          l = r - w;
        } else {
          r = l + w;
        }
        if (top) {
          t = b - h;
        } else {
          b = t + h;
        }
      }
      box = Rect.fromLTRB(l, t, r, b);
    });
  }

  Widget _picture() => Transform.flip(
    flipX: flip,
    child: RotatedBox(
      quarterTurns: turns,
      child: Image(image: image, fit: BoxFit.fill, gaplessPlayback: true),
    ),
  );

  Widget _canvas() => LayoutBuilder(
    builder: (context, c) {
      final v = view;
      final scale = math.min(
        (c.maxWidth - 48) / v.width,
        (c.maxHeight - 48) / v.height,
      );
      final s = Size(v.width * scale, v.height * scale);
      const grab = 44.0, g = grab / 2;
      // The stack is half a handle bigger all round, so a corner on the
      // picture's edge can be grabbed from outside the picture too.
      final r = Rect.fromLTWH(
        g + box.left * s.width,
        g + box.top * s.height,
        box.width * s.width,
        box.height * s.height,
      );
      Widget handle(int corner) {
        final x = corner == 0 || corner == 3 ? r.left : r.right;
        final y = corner == 0 || corner == 1 ? r.top : r.bottom;
        return Positioned(
          left: x - grab / 2,
          top: y - grab / 2,
          width: grab,
          height: grab,
          child: GestureDetector(
            key: ValueKey('crop-corner-$corner'),
            behavior: HitTestBehavior.opaque,
            onPanUpdate: (e) => _drag(e.delta, s, corner: corner),
            child: Center(
              child: Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: PL.red, width: 3),
                ),
              ),
            ),
          ),
        );
      }

      return Center(
        child: SizedBox(
          width: s.width + grab,
          height: s.height + grab,
          child: Stack(
            children: [
              Positioned(
                left: g,
                top: g,
                width: s.width,
                height: s.height,
                child: _picture(),
              ),
              Positioned(
                left: g,
                top: g,
                width: s.width,
                height: s.height,
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _Shade(r.shift(const Offset(-g, -g))),
                  ),
                ),
              ),
              Positioned.fromRect(
                rect: r,
                child: GestureDetector(
                  key: const ValueKey('crop-box'),
                  behavior: HitTestBehavior.opaque,
                  onPanUpdate: (e) => _drag(e.delta, s, move: true),
                  child: const SizedBox.expand(),
                ),
              ),
              for (var i = 0; i < 4; i++) handle(i),
            ],
          ),
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final ready = size != null && !busy;
    Widget tool(IconData i, String t, VoidCallback f) => Tooltip(
      message: t,
      child: TextButton.icon(
        onPressed: ready ? f : null,
        icon: Icon(i),
        label: Text(t),
        style: TextButton.styleFrom(foregroundColor: Colors.white),
      ),
    );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyR): () => _turn(1),
        const SingleActivator(LogicalKeyboardKey.keyR, shift: true): () =>
            _turn(-1),
        const SingleActivator(LogicalKeyboardKey.enter): () {
          if (ready) _done();
        },
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            title: const Text('Crop and rotate'),
            actions: [
              if (changed)
                TextButton(
                  onPressed: ready ? _reset : null,
                  child: const Text('Reset'),
                ),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: FilledButton(
                  key: const ValueKey('photo-edit-done'),
                  onPressed: ready ? _done : null,
                  child: Text(widget.done),
                ),
              ),
            ],
          ),
          body: Column(
            children: [
              Expanded(
                child: error != null
                    ? Center(
                        child: Text(
                          error!,
                          style: const TextStyle(color: Colors.white),
                        ),
                      )
                    : size == null || busy
                    ? const Center(child: CircularProgressIndicator())
                    : _canvas(),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final s in cropShapes.keys)
                              Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: ChoiceChip(
                                  label: Text(
                                    s == shape && tall && s.contains(':')
                                        ? s.split(':').reversed.join(':')
                                        : s,
                                  ),
                                  selected: s == shape,
                                  onSelected: ready
                                      ? (_) => _pickShape(s)
                                      : null,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        alignment: WrapAlignment.center,
                        children: [
                          tool(Icons.rotate_left, 'Left', () => _turn(-1)),
                          tool(Icons.rotate_right, 'Right', () => _turn(1)),
                          tool(Icons.flip, 'Mirror', _flip),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Darkens everything outside the kept box and draws its frame.
class _Shade extends CustomPainter {
  final Rect r;
  _Shade(this.r);
  @override
  void paint(Canvas canvas, Size size) {
    final all = Path()..addRect(Offset.zero & size);
    final hole = Path()..addRect(r);
    canvas.drawPath(
      Path.combine(PathOperation.difference, all, hole),
      Paint()..color = Colors.black.withValues(alpha: .6),
    );
    final line = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawRect(r, line);
    final thin = Paint()
      ..color = Colors.white54
      ..strokeWidth = 1;
    for (var i = 1; i < 3; i++) {
      final x = r.left + r.width * i / 3, y = r.top + r.height * i / 3;
      canvas.drawLine(Offset(x, r.top), Offset(x, r.bottom), thin);
      canvas.drawLine(Offset(r.left, y), Offset(r.right, y), thin);
    }
  }

  @override
  bool shouldRepaint(_Shade old) => old.r != r;
}
