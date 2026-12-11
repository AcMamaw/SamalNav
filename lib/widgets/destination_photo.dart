import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../theme/palette.dart';
import '../utils/destination_photo_url.dart';

/// A reusable network-photo presentation widget.
///
/// This widget resolves URL syntax only. It does not qualify a destination,
/// verify image ownership, or establish that an image belongs to a record.
class DestinationPhoto extends StatelessWidget {
  const DestinationPhoto(
    this.url, {
    super.key,
    this.width,
    this.height,
    this.fit,
    this.errorBuilder,
  });

  final String? url;
  final double? width;
  final double? height;
  final BoxFit? fit;
  final ImageErrorWidgetBuilder? errorBuilder;

  static ImageProvider<Object> provider(String url) {
    final uri = Uri.tryParse(url);
    if (uri != null && uri.host == 'images.unsplash.com') {
      final parameters = uri.queryParameters;
      final requestedWidth = int.tryParse(parameters['w'] ?? '');
      if (requestedWidth == null || requestedWidth > 960) {
        url = uri
            .replace(
              queryParameters: {
                ...parameters,
                'w': '960',
                'q': parameters['q'] ?? '75',
              },
            )
            .toString();
      }
    }
    final image = NetworkImage(url);
    if (kIsWeb) return image;
    return ResizeImage(
      image,
      width: 960,
      height: 960,
      policy: ResizeImagePolicy.fit,
    );
  }

  @override
  Widget build(BuildContext context) {
    final resolvedUrl = destinationPhotoUrl(url);
    final placeholderColor = Theme.of(
      context,
    ).colorScheme.surfaceContainerHighest;
    if (resolvedUrl == null) {
      return SizedBox(
        width: width,
        height: height,
        child: const ColoredBox(color: AppPalette.iceBlue),
      );
    }
    return Image(
      image: provider(resolvedUrl),
      width: width,
      height: height,
      fit: fit,
      errorBuilder: errorBuilder,
      frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
        if (wasSynchronouslyLoaded || frame != null) return child;
        return ColoredBox(color: placeholderColor, child: child);
      },
    );
  }
}
