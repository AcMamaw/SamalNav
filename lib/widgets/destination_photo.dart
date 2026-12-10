import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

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
      final width = int.tryParse(parameters['w'] ?? '');
      if (width == null || width > 960) {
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
    // Share the same decoded image across cards and detail views.
    return ResizeImage(
      image,
      width: 960,
      height: 960,
      policy: ResizeImagePolicy.fit,
    );
  }

  @override
  Widget build(BuildContext context) {
    final url = this.url;
    final placeholderColor = Theme.of(
      context,
    ).colorScheme.surfaceContainerHighest;
    if (url == null || url.isEmpty) {
      return SizedBox(
        width: width,
        height: height,
        child: ColoredBox(color: placeholderColor),
      );
    }
    return Image(
      image: provider(url),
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
