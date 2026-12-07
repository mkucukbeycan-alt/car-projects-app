// Model photo from Firebase Storage. In the browser it is drawn as a plain
// <img> element, which needs no download permission (CORS) from the bucket;
// on the phone it is cached on the device.
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

class NetPhoto extends StatelessWidget {
  final String imageUrl;
  final BoxFit? fit;
  final double? width, height;
  final Widget Function(BuildContext, String)? placeholder;
  final Widget Function(BuildContext, String, Object)? errorWidget;
  const NetPhoto({
    super.key,
    required this.imageUrl,
    this.fit,
    this.width,
    this.height,
    this.placeholder,
    this.errorWidget,
  });

  @override
  Widget build(BuildContext context) {
    // Keyed by URL (UAT thumbnail defect): when a list reuses this spot for
    // another photo, a new image element is made instead of the old one
    // being kept. In the browser the old <img> otherwise stayed on screen
    // while the record underneath was a different photo.
    final key = ValueKey(imageUrl);
    if (!kIsWeb) {
      return CachedNetworkImage(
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
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(backgroundColor: Colors.black, title: Text(title)),
          body: InteractiveViewer(
            maxScale: 8,
            child: Center(
              child: NetPhoto(imageUrl: url, fit: BoxFit.contain),
            ),
          ),
        ),
      ),
    );
