import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/destination_record.dart';
import '../../services/destination_service.dart';
import '../../services/tourist_favorites_repository.dart';
import '../../theme/palette.dart';
import '../../widgets/destination_photo.dart';

/// Legacy in-memory favorite snapshot retained for existing callers/tests.
/// Persisted favorites are represented by [TouristFavorite] and keyed by UUID.
class FavoriteItem {
  FavoriteItem({
    required this.id,
    required this.name,
    required this.location,
    required this.rating,
    this.ratingAvailable = false,
    required this.category,
    required this.gradient,
    this.isLiked = true,
  });

  final String id;
  final String name;
  final String location;
  final double? rating;
  final bool ratingAvailable;
  final String category;
  final List<Color> gradient;
  bool isLiked;

  static double? parseValidRating(Object? raw) {
    final value = switch (raw) {
      num number => number.toDouble(),
      String text => double.tryParse(text),
      _ => null,
    };
    return value != null && value.isFinite && value >= 0 && value <= 5
        ? value
        : null;
  }

  static List<Color> gradientForCategory(String category) =>
      switch (category.toLowerCase()) {
        'beach' => [AppPalette.skyBlue, AppPalette.deepNavy],
        'island' => [AppPalette.skyBlue, AppPalette.navy],
        'resort' => [AppPalette.skyBlue, AppPalette.blue],
        'falls' => [AppPalette.blue, AppPalette.navy],
        'mountain' => [AppPalette.navy, AppPalette.deepNavy],
        'historical' => [AppPalette.blue, AppPalette.deepNavy],
        'park' => [AppPalette.skyBlue, AppPalette.blue],
        _ => [AppPalette.blue, AppPalette.deepNavy],
      };
}

class FavoritePage extends StatefulWidget {
  const FavoritePage({super.key, this.repository, this.destinationLoader});

  final TouristFavoritesRepository? repository;
  final Future<List<DestinationRecord>> Function()? destinationLoader;

  @override
  State<FavoritePage> createState() => _FavoritePageState();
}

class _FavoritePageState extends State<FavoritePage> {
  late final TouristFavoritesRepository _repository;
  final _filters = const [
    'All',
    'Beach',
    'Island',
    'Resort',
    'Falls',
    'Mountain',
  ];
  String _filter = 'All';
  List<TouristFavorite> _favorites = [];
  Map<String, DestinationRecord> _records = {};
  bool _loading = true;
  bool _failed = false;
  bool _requiresSignIn = false;

  List<TouristFavorite> get _visibleFavorites => _filter == 'All'
      ? _favorites
      : _favorites.where((favorite) => favorite.category == _filter).toList();

  @override
  void initState() {
    super.initState();
    _repository =
        widget.repository ??
        SupabaseTouristFavoritesRepository(Supabase.instance.client);
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
      _requiresSignIn = false;
    });
    try {
      if (_repository.authenticatedUserId == null) {
        if (mounted) {
          setState(() {
            _favorites = [];
            _requiresSignIn = true;
          });
        }
        return;
      }
      final values = await Future.wait([
        _repository.fetchCurrentUserFavorites(),
        (widget.destinationLoader?.call() ?? DestinationService.getAll()),
      ]);
      final favorites = values[0] as List<TouristFavorite>;
      final records = values[1] as List<DestinationRecord>;
      if (!mounted) return;
      setState(() {
        _favorites = favorites;
        _records = {
          for (final record in records)
            if (record.source == DestinationRecordSource.database)
              record.id: record,
        };
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _remove(TouristFavorite favorite) async {
    setState(() => _favorites.remove(favorite));
    try {
      await _repository.remove(favorite.destinationId);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${favorite.name} removed from Favorites.')),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() => _favorites.insert(0, favorite));
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not remove favorite. Please try again.'),
          ),
        );
      }
    }
  }

  void _showDetails(TouristFavorite favorite) {
    final record = _records[favorite.destinationId];
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => Container(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (record != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: DestinationPhoto(
                    record.imageUrl ??
                        (record.imageUrls.isEmpty
                            ? null
                            : record.imageUrls.first),
                    width: double.infinity,
                    height: 170,
                    fit: BoxFit.cover,
                  ),
                ),
              const SizedBox(height: 16),
              Text(
                favorite.name,
                style: const TextStyle(
                  color: AppPalette.deepNavy,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                favorite.location,
                style: const TextStyle(color: AppPalette.inkSoft),
              ),
              const SizedBox(height: 8),
              Text(
                favorite.category,
                style: const TextStyle(
                  color: AppPalette.blue,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              if (record?.description?.trim().isNotEmpty == true)
                Text(
                  record!.description!.trim(),
                  style: const TextStyle(
                    color: AppPalette.inkSoft,
                    height: 1.4,
                  ),
                )
              else
                const Text(
                  'Additional destination details are unavailable.',
                  style: TextStyle(color: AppPalette.inkSoft),
                ),
              if (record == null) ...[
                const SizedBox(height: 8),
                const Text(
                  'Saved destination UUID is preserved; current destination details could not be loaded.',
                  style: TextStyle(color: AppPalette.inkSoft),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final columns = width >= 1100
        ? 3
        : width >= 700
        ? 2
        : 1;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: _loading
            ? const Center(
                child: CircularProgressIndicator(color: AppPalette.blue),
              )
            : _failed
            ? _message('Could not load Favorites.', 'Retry', _load)
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 22, 20, 100),
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1120),
                      child: Center(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'My Favorites',
                                        style: TextStyle(
                                          color: AppPalette.deepNavy,
                                          fontSize: 30,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      SizedBox(height: 4),
                                      Text(
                                        'Destinations saved to your account.',
                                        style: TextStyle(
                                          color: AppPalette.inkSoft,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  '${_favorites.length} saved',
                                  style: const TextStyle(
                                    color: AppPalette.blue,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 22),
                            if (_requiresSignIn)
                              _message(
                                'Sign in to view account Favorites.',
                                null,
                                null,
                              )
                            else ...[
                              SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: _filters
                                      .map(
                                        (value) => Padding(
                                          padding: const EdgeInsets.only(
                                            right: 8,
                                          ),
                                          child: ChoiceChip(
                                            label: Text(value),
                                            selected: _filter == value,
                                            onSelected: (_) =>
                                                setState(() => _filter = value),
                                          ),
                                        ),
                                      )
                                      .toList(),
                                ),
                              ),
                              const SizedBox(height: 18),
                              if (_visibleFavorites.isEmpty)
                                _message(
                                  _favorites.isEmpty
                                      ? 'No saved destinations yet.'
                                      : 'No $_filter favorites.',
                                  null,
                                  null,
                                )
                              else
                                LayoutBuilder(
                                  builder: (context, constraints) {
                                    final cardWidth =
                                        (constraints.maxWidth -
                                            (columns - 1) * 14) /
                                        columns;
                                    return Wrap(
                                      spacing: 14,
                                      runSpacing: 14,
                                      children: _visibleFavorites
                                          .map(
                                            (favorite) => SizedBox(
                                              width: cardWidth,
                                              child: _favoriteCard(favorite),
                                            ),
                                          )
                                          .toList(),
                                    );
                                  },
                                ),
                            ],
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

  Widget _message(String text, String? action, VoidCallback? onPressed) =>
      Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.favorite_border_rounded,
                color: AppPalette.inkSoft,
                size: 42,
              ),
              const SizedBox(height: 12),
              Text(
                text,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppPalette.deepNavy,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (action != null)
                TextButton(onPressed: onPressed, child: Text(action)),
            ],
          ),
        ),
      );

  Widget _favoriteCard(TouristFavorite favorite) {
    final record = _records[favorite.destinationId];
    final imageUrl =
        record?.imageUrl ??
        (record?.imageUrls.isEmpty == true ? null : record?.imageUrls.first);
    return Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: InkWell(
        onTap: () => _showDetails(favorite),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                DestinationPhoto(
                  imageUrl,
                  width: double.infinity,
                  height: 150,
                  fit: BoxFit.cover,
                ),
                Positioned(
                  right: 8,
                  top: 8,
                  child: IconButton.filledTonal(
                    tooltip: 'Remove ${favorite.name} from Favorites',
                    onPressed: () => _remove(favorite),
                    icon: const Icon(
                      Icons.favorite_rounded,
                      color: Colors.redAccent,
                    ),
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    favorite.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppPalette.deepNavy,
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    favorite.location,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppPalette.inkSoft),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    favorite.category,
                    style: const TextStyle(
                      color: AppPalette.blue,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
