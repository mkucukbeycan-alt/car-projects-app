// Model photo from Firebase Storage. In the browser it is drawn as a plain
// <img> element, which needs no download permission (CORS) from the bucket;
// on the phone it is cached on the device.
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:material_ui/material_ui.dart';

import 'photo_viewer.dart';

class NetPhoto extends StatelessWidget {
  final String imageUrl;
  final BoxFit? fit;
  final double? width, height;
  final Widget Function(BuildContext, String)? placeholder;
  final Widget Function(BuildContext, String, Object)? errorWidget;

  /// Decode every pixel (the full-screen viewer, for zooming in). Otherwise
  /// the phone decodes a full-quality photo no wider than the screen, so
  /// pages showing several photos stay light on memory.
  final bool full;
  const NetPhoto({
    super.key,
    required this.imageUrl,
    this.fit,
    this.width,
    this.height,
    this.placeholder,
    this.errorWidget,
    this.full = false,
  });

  /// Tests draw pictures through this instead of the network.
  @visibleForTesting
  static Widget Function(String url, BoxFit? fit)? debugBuilder;

  @override
  Widget build(BuildContext context) {
    if (debugBuilder case final b?) return b(imageUrl, fit);
    // Keyed by URL (UAT thumbnail defect): when a list reuses this spot for
    // another photo, a new image element is made instead of the old one
    // being kept. In the browser the old <img> otherwise stayed on screen
    // while the record underneath was a different photo.
    final key = ValueKey(imageUrl);
    if (!kIsWeb) {
      final mq = MediaQuery.maybeOf(context);
      final screen = mq == null
          ? 2400
          : (mq.size.longestSide * mq.devicePixelRatio).round();
      return CachedNetworkImage(
        memCacheWidth: full ? null : screen,
        key: key,
        imageUrl: imageUrl,
        fit: fit,
        width: width,
        height: height,
        placeholder: placeholder,
        errorWidget: errorWidget,
      );
    }
    return Image.network(
      imageUrl,
      key: key,
      fit: fit,
      width: width,
      height: height,
      webHtmlElementStrategy: WebHtmlElementStrategy.prefer,
      loadingBuilder: placeholder == null
          ? null
          : (c, child, p) => p == null ? child : placeholder!(c, imageUrl),
      errorBuilder: errorWidget == null
          ? null
          : (c, e, _) => errorWidget!(c, imageUrl, e),
    );
  }
}

/// A photo on a black page, pinch or scroll to zoom; never cropped.
void showPhotoFull(BuildContext context, String url, String title) =>
    showPhotosFull(context, [ViewerPhoto(url, title)]);
