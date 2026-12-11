import '../config/supabase_config.dart';

/// Resolves an HTTP(S) URL or a public Supabase Storage reference.
String? destinationPhotoUrl(String? value) {
  final path = value?.trim();
  if (path == null || path.isEmpty) return null;

  final uri = Uri.tryParse(path);
  if (uri == null) return null;
  if (uri.hasAuthority) {
    if (uri.host.isEmpty) return null;
    if (!uri.hasScheme) return uri.replace(scheme: 'https').toString();
    return uri.scheme == 'https' || uri.scheme == 'http' ? path : null;
  }
  if (uri.hasScheme) return null;

  final base = Uri.parse(SupabaseConfig.url);
  if (path.startsWith('/storage/v1/object/public/')) {
    return base.resolveUri(uri).toString();
  }
  final segments = uri.pathSegments.where((segment) => segment.isNotEmpty);
  if (segments.length < 2 ||
      segments.any((segment) => segment == '.' || segment == '..')) {
    return null;
  }
  return base
      .replace(pathSegments: ['storage', 'v1', 'object', 'public', ...segments])
      .toString();
}
