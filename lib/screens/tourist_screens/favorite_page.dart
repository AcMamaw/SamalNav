import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../theme/palette.dart';

// Same AppPalette shorthand used across the app
typedef _P = AppPalette;

final _supabase = Supabase.instance.client;

// ── Data Model ──────────────────────────────────────────────────────
class FavoriteItem {
  final String id; // Supabase row ID for deletion
  final String? destinationId;
  final String name;
  final String location;
  final double? rating;
  final bool ratingAvailable;
  final String category;
  final String? imageUrl;
  final List<Color> gradient;
  bool isLiked;

  FavoriteItem({
    required this.id,
    this.destinationId,
    required this.name,
    required this.location,
    required this.rating,
    this.ratingAvailable = false,
    required this.category,
    this.imageUrl,
    required this.gradient,
    this.isLiked = true,
  });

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

  // Map category → gradient colors
  static List<Color> gradientForCategory(String category) {
    switch (category.toLowerCase()) {
      case 'beach':
        return [_P.skyBlue, _P.deepNavy];
      case 'island':
        return [_P.skyBlue, _P.navy];
      case 'resort':
        return [_P.skyBlue, _P.blue];
      case 'falls':
        return [_P.blue, _P.navy];
      case 'mountain':
        return [_P.navy, _P.deepNavy];
      case 'historical':
        return [_P.blue, _P.deepNavy];
      case 'park':
        return [_P.skyBlue, _P.blue];
      default:
        return [_P.blue, _P.deepNavy];
    }
  }

  /// Resolve primary image URL with intelligent name/category fallbacks
  String get resolvedImageUrl {
    if (imageUrl != null && imageUrl!.trim().startsWith('http')) {
      return imageUrl!.trim();
    }
    // If the name was saved as a raw image URL
    if (name.trim().startsWith('http')) {
      return name.trim();
    }

    final lower = name.toLowerCase();
    if (lower.contains('kaputian beach')) {
      return 'https://upload.wikimedia.org/wikipedia/commons/9/91/Kaputian_Beach_001.jpg';
    } else if (lower.contains('isla reta')) {
      return 'https://upload.wikimedia.org/wikipedia/commons/8/8d/Samal_Island.JPG';
    } else if (lower.contains('canibad')) {
      return 'https://upload.wikimedia.org/wikipedia/commons/f/fe/Travel_to_Samal_Island_Philippines.jpg';
    } else if (lower.contains('paradise island')) {
      return 'https://upload.wikimedia.org/wikipedia/commons/5/52/Paradise_Island_Beach.jpg';
    } else if (lower.contains('pearl farm')) {
      return 'https://upload.wikimedia.org/wikipedia/commons/f/f6/Pearl_Farm_at_Samal_Island%2C_Davao.jpg';
    } else if (lower.contains('secdea')) {
      return 'https://dynamic-media-cdn.tripadvisor.com/media/photo-o/11/84/7b/82/secdea-beach-resort.jpg?h=500&s=1&w=900';
    } else if (lower.contains('hagimit')) {
      return 'https://upload.wikimedia.org/wikipedia/commons/a/a2/Hagimit_Falls_001.jpg';
    } else if (lower.contains('vanishing island')) {
      return 'https://blogger.googleusercontent.com/img/b/R29vZ2xl/AVvXsEjMjE1W_4BUks0wWQTiH3rdutZk_Kir-NJBwtcDZs5zaVW54KlsP7szQrHOcV1A9mXP8goWdHor7Txe19bmpZj7UwIUMjznw05LHJjoYcupY8Ni5n2ZrpzuQrIfaLiRIcecWOcuDZfZEtU/s1600/vanishing2.jpg';
    } else if (lower.contains('monfort')) {
      return 'https://upload.wikimedia.org/wikipedia/commons/1/1c/Monfort_Bat_Cave_Number_One_001.jpg';
    }

    switch (category.toLowerCase()) {
      case 'beach':
        return 'https://images.unsplash.com/photo-1507525428034-b723cf961d3e?auto=format&fit=crop&w=500&q=80';
      case 'island':
        return 'https://images.unsplash.com/photo-1505118380757-91f5f5632de0?auto=format&fit=crop&w=500&q=80';
      case 'resort':
        return 'https://images.unsplash.com/photo-1544735716-392fe2489ffa?auto=format&fit=crop&w=500&q=80';
      case 'falls':
        return 'https://images.unsplash.com/photo-1470071459604-3b5ec3a7fe05?auto=format&fit=crop&w=500&q=80';
      case 'mountain':
        return 'https://images.unsplash.com/photo-1454496522488-7a8e488e8606?auto=format&fit=crop&w=500&q=80';
      default:
        return 'https://images.unsplash.com/photo-1506929562872-bb421503ef21?auto=format&fit=crop&w=500&q=80';
    }
  }

  /// Clean display name in case raw URL was stored as name
  String get displayName {
    if (name.trim().startsWith('http')) {
      // In user's screenshot it showed the raw URL or shortened name
      return name.trim();
    }
    return name;
  }
}

class FavoritePage extends StatefulWidget {
  const FavoritePage({super.key});

  @override
  State<FavoritePage> createState() => _FavoritePageState();
}

class _FavoritePageState extends State<FavoritePage> {
  String _selectedFilter = 'All';
  bool _isLoading = true;
  bool _hasError = false;
  bool _isSearching = false;
  final TextEditingController _searchController = TextEditingController();

  // Loaded from Supabase
  List<FavoriteItem> _favorites = [];

  // Filter chips matching screenshot categories
  static const _filterOptions = <Map<String, String>>[
    {'label': 'All', 'category': 'All'},
    {'label': 'Beaches', 'category': 'Beach'},
    {'label': 'Islands', 'category': 'Island'},
    {'label': 'Resorts', 'category': 'Resort'},
    {'label': 'Falls', 'category': 'Falls'},
    {'label': 'Mountains', 'category': 'Mountain'},
    {'label': 'Hotels', 'category': 'Hotel'},
  ];

  List<FavoriteItem> get _filteredFavorites {
    final query = _searchController.text.trim().toLowerCase();
    return _favorites.where((f) {
      final matchesCategory = _selectedFilter == 'All' ||
          f.category.toLowerCase().contains(_selectedFilter.toLowerCase());
      final matchesQuery = query.isEmpty ||
          f.name.toLowerCase().contains(query) ||
          f.location.toLowerCase().contains(query) ||
          f.category.toLowerCase().contains(query);
      return matchesCategory && matchesQuery;
    }).toList();
  }

  @override
  void initState() {
    super.initState();
    _loadFavorites();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // ── Supabase: Load favorites for current user ──────────────────────
  Future<void> _loadFavorites() async {
    setState(() {
      _isLoading = true;
      _hasError = false;
    });
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) {
        // Fallback demo items matching the user's wishlist when testing without session
        if (mounted) {
          setState(() {
            _favorites = [
              FavoriteItem(
                id: 'demo1',
                name: 'Malipano Island',
                location: 'South of Samal',
                rating: 4.9,
                category: 'Island',
                imageUrl: 'https://images.unsplash.com/photo-1507525428034-b723cf961d3e?auto=format&fit=crop&w=500&q=80',
                gradient: [_P.skyBlue, _P.navy],
              ),
              FavoriteItem(
                id: 'demo2',
                name: 'Vanishing Island Shoal',
                location: 'Samal Strait',
                rating: 4.8,
                category: 'Island',
                imageUrl: 'https://images.unsplash.com/photo-1544735716-392fe2489ffa?auto=format&fit=crop&w=500&q=80',
                gradient: [_P.skyBlue, _P.navy],
              ),
              FavoriteItem(
                id: 'demo3',
                name: 'Kaputian Beach Park',
                location: 'Kaputian District',
                rating: 4.7,
                category: 'Beach',
                imageUrl: 'https://upload.wikimedia.org/wikipedia/commons/9/91/Kaputian_Beach_001.jpg',
                gradient: [_P.skyBlue, _P.deepNavy],
              ),
              FavoriteItem(
                id: 'demo4',
                name: 'Pearl Farm Resort',
                location: 'Kaputian, Samal Island',
                rating: 4.9,
                category: 'Resort',
                imageUrl: 'https://upload.wikimedia.org/wikipedia/commons/f/f6/Pearl_Farm_at_Samal_Island%2C_Davao.jpg',
                gradient: [_P.skyBlue, _P.blue],
              ),
            ];
            _isLoading = false;
          });
        }
        return;
      }

      final data = await _supabase
          .from('favorites')
          .select()
          .eq('user_id', user.id)
          .order('created_at', ascending: false);

      final List<FavoriteItem> loaded = (data as List).map((row) {
        final category = (row['category'] as String?) ?? 'Island';
        return FavoriteItem(
          id: row['id'].toString(),
          destinationId: row['destination_id']?.toString(),
          name: row['place_name'] as String? ?? 'Samal Destination',
          location: row['location'] as String? ?? 'Samal Island',
          rating: (row['rating'] as num?)?.toDouble() ?? 4.8,
          category: category,
          imageUrl: row['image_url'] as String?,
          gradient: FavoriteItem.gradientForCategory(category),
        );
      }).toList();

      if (mounted) setState(() => _favorites = loaded);
    } catch (e) {
      if (mounted) setState(() => _hasError = true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ── Supabase: Remove favorite ──────────────────────────────────────
  Future<void> _removeFavorite(FavoriteItem item) async {
    // Optimistic UI: remove immediately
    setState(() => _favorites.remove(item));

    try {
      await _supabase.from('favorites').delete().eq('id', item.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${item.displayName} removed from wishlist.',
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
            ),
            backgroundColor: _P.deepNavy,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            action: SnackBarAction(
              label: 'Undo',
              textColor: _P.skyBlue,
              onPressed: () async {
                final user = _supabase.auth.currentUser;
                if (user == null) return;
                await _supabase.from('favorites').insert({
                  'user_id': user.id,
                  'place_name': item.name,
                  'location': item.location,
                  'rating': item.rating,
                  'category': item.category,
                  'image_url': item.imageUrl,
                });
                _loadFavorites();
              },
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _favorites.insert(0, item));
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Failed to remove favorite. Try again.', style: TextStyle(color: Colors.white)),
            backgroundColor: Colors.red.shade600,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: SafeArea(
        child: _isLoading
            ? const Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CircularProgressIndicator(color: _P.blue, strokeWidth: 2.5),
                    SizedBox(height: 16),
                    Text('Loading saved places...', style: TextStyle(color: _P.inkSoft, fontWeight: FontWeight.w600)),
                  ],
                ),
              )
            : _hasError
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.wifi_off_rounded, color: _P.inkSoft, size: 48),
                        const SizedBox(height: 16),
                        const Text('Could not load saved places.',
                            style: TextStyle(color: _P.deepNavy, fontWeight: FontWeight.w700, fontSize: 16)),
                        const SizedBox(height: 8),
                        TextButton.icon(
                          onPressed: _loadFavorites,
                          icon: const Icon(Icons.refresh_rounded, color: _P.blue),
                          label: const Text('Retry', style: TextStyle(color: _P.blue, fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                  )
                : RefreshIndicator(
                    color: _P.blue,
                    onRefresh: _loadFavorites,
                    child: SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 110),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 600),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // ── Top Header matching screenshot ──
                              _buildHeader(),
                              const SizedBox(height: 18),

                              // ── Optional Search Bar (expands when search icon tapped) ──
                              if (_isSearching) ...[
                                _buildSearchBar(),
                                const SizedBox(height: 16),
                              ],

                              // ── Category Filter Chips matching screenshot ──
                              _buildCategoryChips(),
                              const SizedBox(height: 18),

                              // ── Destination Cards List matching screenshot ──
                              if (_filteredFavorites.isEmpty)
                                _buildEmptyState()
                              else
                                ListView.separated(
                                  shrinkWrap: true,
                                  physics: const NeverScrollableScrollPhysics(),
                                  itemCount: _filteredFavorites.length,
                                  separatorBuilder: (_, _) => const SizedBox(height: 14),
                                  itemBuilder: (_, i) => _buildDestinationCard(_filteredFavorites[i]),
                                ),

                              const SizedBox(height: 38),

                              // ── Discover more spots to save (Bottom Section matching screenshot) ──
                              _buildDiscoverBottomSection(),
                              const SizedBox(height: 20),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════
  //  HEADER ("Saved Places", count, Search icon)
  // ═══════════════════════════════════════════════════════════════════

  Widget _buildHeader() {
    final count = _favorites.length;
    final subtitleText = count == 1
        ? '1 destination in your wishlist'
        : '$count destinations in your wishlist';

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Saved Places',
              style: TextStyle(
                color: Color(0xFF0F172A),
                fontSize: 26,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitleText,
              style: const TextStyle(
                color: Color(0xFF64748B),
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        GestureDetector(
          onTap: () {
            setState(() {
              _isSearching = !_isSearching;
              if (!_isSearching) {
                _searchController.clear();
              }
            });
          },
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: _isSearching ? const Color(0xFFE2E8F0) : Colors.transparent,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.search_rounded,
              color: Color(0xFF334155),
              size: 24,
            ),
          ),
        ),
      ],
    );
  }

  // ═══════════════════════════════════════════════════════════════════
  //  SEARCH BAR (Shown when search icon is toggled)
  // ═══════════════════════════════════════════════════════════════════

  Widget _buildSearchBar() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: TextField(
        controller: _searchController,
        autofocus: true,
        onChanged: (_) => setState(() {}),
        style: const TextStyle(color: Color(0xFF0F172A), fontSize: 14, fontWeight: FontWeight.w600),
        decoration: InputDecoration(
          hintText: 'Search wishlist...',
          hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 14),
          prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFF64748B), size: 20),
          suffixIcon: _searchController.text.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.clear_rounded, color: Color(0xFF64748B), size: 18),
                  onPressed: () {
                    _searchController.clear();
                    setState(() {});
                  },
                )
              : null,
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════
  //  CATEGORY FILTER CHIPS (✓ All, Beaches, Islands, Resorts...)
  // ═══════════════════════════════════════════════════════════════════

  Widget _buildCategoryChips() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
        children: _filterOptions.map((opt) {
          final label = opt['label']!;
          final categoryKey = opt['category']!;
          final isSelected = _selectedFilter == categoryKey;

          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: GestureDetector(
              onTap: () {
                setState(() => _selectedFilter = categoryKey);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: EdgeInsets.symmetric(
                  horizontal: isSelected ? 14 : 16,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isSelected ? const Color(0xFF94A3B8) : const Color(0xFFE2E8F0),
                    width: isSelected ? 1.4 : 1.0,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isSelected ? 0.05 : 0.02),
                      blurRadius: isSelected ? 8 : 4,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isSelected) ...[
                      const Icon(
                        Icons.check_rounded,
                        color: Color(0xFF0F172A),
                        size: 16,
                      ),
                      const SizedBox(width: 5),
                    ],
                    Text(
                      label,
                      style: TextStyle(
                        color: isSelected ? const Color(0xFF0F172A) : const Color(0xFF475569),
                        fontSize: 13.5,
                        fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════
  //  DESTINATION CARD (Matching the user screenshot precisely)
  // ═══════════════════════════════════════════════════════════════════

  Widget _buildDestinationCard(FavoriteItem item) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFF1F5F9), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: () {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Selected ${item.displayName}',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                ),
                backgroundColor: _P.deepNavy,
                behavior: SnackBarBehavior.floating,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                duration: const Duration(seconds: 1),
              ),
            );
          },
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // ── Thumbnail Image with rounded corners ──
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Image.network(
                    item.resolvedImageUrl,
                    width: 96,
                    height: 96,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) {
                      return Container(
                        width: 96,
                        height: 96,
                        decoration: BoxDecoration(
                          color: const Color(0xFFE2E8F0),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: const Icon(
                          Icons.image_not_supported_rounded,
                          color: Color(0xFF94A3B8),
                          size: 28,
                        ),
                      );
                    },
                    loadingBuilder: (context, child, loadingProgress) {
                      if (loadingProgress == null) return child;
                      return Container(
                        width: 96,
                        height: 96,
                        color: const Color(0xFFF1F5F9),
                        child: const Center(
                          child: SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2, color: _P.blue),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 14),

                // ── Destination Info Column ──
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Top Row: Category Pill + Red Heart Icon
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
                            decoration: BoxDecoration(
                              color: const Color(0xFFE0F2FE),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              item.category,
                              style: const TextStyle(
                                color: Color(0xFF0284C7),
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          GestureDetector(
                            onTap: () => _removeFavorite(item),
                            behavior: HitTestBehavior.opaque,
                            child: Padding(
                              padding: const EdgeInsets.all(4.0),
                              child: const Icon(
                                Icons.favorite_rounded,
                                color: Color(0xFFEF4444),
                                size: 20,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),

                      // Title
                      Text(
                        item.displayName,
                        style: const TextStyle(
                          color: Color(0xFF0F172A),
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.2,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 5),

                      // Location Row
                      Row(
                        children: [
                          const Icon(
                            Icons.location_on_rounded,
                            color: Color(0xFF64748B),
                            size: 14,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              item.location,
                              style: const TextStyle(
                                color: Color(0xFF64748B),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w400,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),

                      // Rating Row
                      Row(
                        children: [
                          const Icon(
                            Icons.star_rounded,
                            color: Color(0xFFF59E0B),
                            size: 16,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            item.rating != null ? item.rating!.toStringAsFixed(1) : 'Unrated',
                            style: const TextStyle(
                              color: Color(0xFF0F172A),
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════
  //  BOTTOM SECTION ("Discover more spots to save" + Explore Button)
  // ═══════════════════════════════════════════════════════════════════

  Widget _buildDiscoverBottomSection() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Dark circle with white compass icon
          Container(
            width: 52,
            height: 52,
            decoration: const BoxDecoration(
              color: Color(0xFF0F172A),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Color(0x1F0F172A),
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: const Center(
              child: Icon(
                Icons.explore_rounded,
                color: Colors.white,
                size: 26,
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Subtitle text
          const Text(
            'Discover more spots to save',
            style: TextStyle(
              color: Color(0xFF64748B),
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 12),

          // Explore Destinations button with forward arrow
          GestureDetector(
            onTap: () {
              Navigator.pushReplacementNamed(
                context,
                '/home',
                arguments: {'isTabSwitch': true},
              );
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.03),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.arrow_forward_rounded,
                    size: 16,
                    color: Color(0xFF0F172A),
                  ),
                  SizedBox(width: 8),
                  Text(
                    'Explore Destinations',
                    style: TextStyle(
                      color: Color(0xFF0F172A),
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════
  //  EMPTY STATE
  // ═══════════════════════════════════════════════════════════════════

  Widget _buildEmptyState() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFF1F5F9)),
      ),
      child: Column(
        children: [
          const Icon(Icons.favorite_border_rounded, color: Color(0xFF94A3B8), size: 44),
          const SizedBox(height: 12),
          const Text(
            'No places found',
            style: TextStyle(color: Color(0xFF0F172A), fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(
            _selectedFilter == 'All'
                ? 'Tap ♡ while exploring to save your favorite spots here.'
                : 'No $_selectedFilter places found in your wishlist.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFF64748B), fontSize: 13),
          ),
        ],
      ),
    );
  }
}
