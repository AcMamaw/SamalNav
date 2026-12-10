import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../config/routes.dart';
import '../../theme/palette.dart';
import '../../widgets/destination_photo.dart';
import '../../models/review.dart';
import '../../models/destination_record.dart';
import '../../services/destination_service.dart';
import '../../services/samal_current_weather.dart';
import 'favorite_page.dart';

typedef _P = AppPalette;

// ── Place Data Model ─────────────────────────────────────────────────
class Place {
  final String? destinationId;
  final String? favoriteRowId;
  final String name;
  final String location;
  final double? rating;
  final bool ratingAvailable;
  final String category; // Beach, Resort, Falls, Forest, Mountain, Island, Historical, Hotel
  final List<Color> gradient;
  final String description;
  final String price;
  final String owner;
  final String imageUrl;
  final List<String> galleryUrls;
  bool isLiked;

  Place({
    this.destinationId,
    this.favoriteRowId,
    required this.name,
    required this.location,
    required this.rating,
    this.ratingAvailable = false,
    required this.category,
    required this.gradient,
    required this.description,
    required this.price,
    required this.owner,
    required this.imageUrl,
    this.galleryUrls = const [],
    this.isLiked = false,
  });

  factory Place.fromRecord(DestinationRecord rec) {
    List<Color> grad;
    switch (rec.category) {
      case 'Beach':
        grad = const [_P.skyBlue, _P.navy];
        break;
      case 'Falls':
      case 'Forest':
        grad = const [_P.blue, _P.navy];
        break;
      case 'Mountain':
        grad = const [_P.navy, _P.deepNavy];
        break;
      case 'Resort':
        grad = const [_P.skyBlue, _P.blue];
        break;
      case 'Island':
        grad = const [_P.skyBlue, _P.deepNavy];
        break;
      case 'Historical':
        grad = const [_P.navy, _P.deepNavy];
        break;
      case 'Hotel':
        grad = const [_P.skyBlue, _P.deepNavy];
        break;
      default:
        grad = const [_P.blue, _P.deepNavy];
    }

    return Place(
      destinationId: rec.source == DestinationRecordSource.database ? rec.id : null,
      name: rec.name,
      location: rec.location,
      rating: rec.availableRating,
      ratingAvailable: rec.availableRating != null,
      category: rec.category,
      gradient: grad,
      description: rec.description != null && rec.description!.isNotEmpty
          ? rec.description!
          : 'A verified destination in Samal Island with stunning views and local hospitality.',
      price: rec.formattedPrice,
      owner: rec.ownerName ?? 'Samal Tourism Board',
      imageUrl: rec.primaryImageUrl,
      galleryUrls: rec.galleryUrls,
      isLiked: false,
    );
  }
}

// ── All Samal Island Destinations ────────────────────────────────────
List<Place> _allPlaces() => [
  // ── Beach ──
  Place(
    name: 'Isla Reta Beach',
    location: 'Talikud Island, Samal',
    rating: 4.8,
    category: 'Beach',
    gradient: const [_P.blue, _P.deepNavy],
    description:
        'Crystal-clear waters and powdery white sand surrounded by lush coconut trees.',
    price: '₱150 entrance',
    owner: 'Isla Reta Resort Management',
    imageUrl: 'https://upload.wikimedia.org/wikipedia/commons/8/8d/Samal_Island.JPG',
    galleryUrls: [
      'https://images.unsplash.com/photo-1559494007-9f5847c49d94?auto=format&fit=crop&w=400&q=80',
      'https://images.unsplash.com/photo-1520454974749-611b7248ffdb?auto=format&fit=crop&w=400&q=80',
      'https://images.unsplash.com/photo-1510414842594-a61c69b5ae57?auto=format&fit=crop&w=400&q=80',
    ],
  ),
  Place(
    name: 'Kaputian Beach',
    location: 'South Samal',
    rating: 4.9,
    category: 'Beach',
    gradient: const [_P.skyBlue, _P.navy],
    description:
        'A long stretch of fine white sand with calm, shallow waters perfect for families.',
    price: '₱100 entrance',
    owner: 'Local Government Unit (LGU)',
    imageUrl: 'https://upload.wikimedia.org/wikipedia/commons/9/91/Kaputian_Beach_001.jpg',
  ),
  Place(
    name: 'Canibad Beach',
    location: 'Babak District',
    rating: 4.6,
    category: 'Beach',
    gradient: const [_P.skyBlue, _P.blue],
    description:
        'Hidden cove with turquoise water, great for cliff diving and snorkeling.',
    price: '₱80 entrance',
    owner: 'Canibad Tourism Coop',
    imageUrl: 'https://upload.wikimedia.org/wikipedia/commons/f/fe/Travel_to_Samal_Island_Philippines.jpg',
    galleryUrls: [
      'https://images.unsplash.com/photo-1519046904884-53103b34b206?auto=format&fit=crop&w=400&q=80',
      'https://images.unsplash.com/photo-1468413253725-0d5181091126?auto=format&fit=crop&w=400&q=80',
      'https://images.unsplash.com/photo-1484821582734-6c6c9a0e1bda?auto=format&fit=crop&w=400&q=80',
    ],
  ),
  Place(
    name: 'Paradise Island',
    location: 'Penaplata, Samal',
    rating: 4.7,
    category: 'Beach',
    gradient: const [_P.skyBlue, _P.navy],
    description:
        'Resort island with water sports, swimming pools, and beachfront cottages.',
    price: '₱250 day pass',
    owner: 'Paradise Island Park & Beach Resort',
    imageUrl: 'https://upload.wikimedia.org/wikipedia/commons/5/52/Paradise_Island_Beach.jpg',
  ),

  // ── Forest ──
  Place(
    name: 'Hagimit Falls',
    location: 'Cawag, Samal',
    rating: 4.7,
    category: 'Forest',
    gradient: const [_P.blue, _P.navy],
    description:
        'Multi-tiered waterfall hidden in a lush tropical forest with natural rock pools.',
    price: '₱50 entrance',
    owner: 'Samal Ecotourism Board',
    imageUrl: 'https://upload.wikimedia.org/wikipedia/commons/a/a2/Hagimit_Falls_001.jpg',
  ),
  Place(
    name: 'Maxima Aquafun',
    location: 'Babak District',
    rating: 4.5,
    category: 'Forest',
    gradient: const [_P.skyBlue, _P.blue],
    description:
        'Nature park with zip lines, hanging bridges, and forest trails.',
    price: '₱350 all-access',
    owner: 'Maxima Resort Group',
    imageUrl: 'https://images.unsplash.com/photo-1538964173425-93884d739596?auto=format&fit=crop&w=600&q=80',
    galleryUrls: [
      'https://images.unsplash.com/photo-1448375240586-882707db888b?auto=format&fit=crop&w=400&q=80',
      'https://images.unsplash.com/photo-1502082553048-f009c37129b9?auto=format&fit=crop&w=400&q=80',
      'https://images.unsplash.com/photo-1476514525535-07fb3b4ae5f1?auto=format&fit=crop&w=400&q=80',
    ],
  ),
  Place(
    name: 'Ligid Cave',
    location: 'San Antonio, Samal',
    rating: 4.3,
    category: 'Forest',
    gradient: const [_P.skyBlue, _P.deepNavy],
    description:
        'Mysterious cave system inside a dense forest. Bring a guide and flashlight.',
    price: '₱100 guided tour',
    owner: 'San Antonio Local Guides',
    imageUrl: 'https://images.unsplash.com/photo-1507163546605-a84d8ff1a3bb?auto=format&fit=crop&w=600&q=80',
  ),

  // ── Mountain ──
  Place(
    name: 'Mt. Puting Bato',
    location: 'Peñaplata, Samal',
    rating: 4.6,
    category: 'Mountain',
    gradient: const [_P.navy, _P.deepNavy],
    description:
        'A scenic hilltop with panoramic views of the Davao Gulf at sunrise.',
    price: 'Free (guide tip)',
    owner: 'Peñaplata Tourism Council',
    imageUrl: 'https://images.unsplash.com/photo-1454496522488-7a8e488e8606?auto=format&fit=crop&w=600&q=80',
  ),
  Place(
    name: 'Bali-Bali View Deck',
    location: 'Babak District',
    rating: 4.4,
    category: 'Mountain',
    gradient: const [_P.blue, _P.navy],
    description:
        'Mountain view deck overlooking the sea, perfect for sunset watching.',
    price: '₱30 entrance',
    owner: 'Bali-Bali Enterprises',
    imageUrl: 'https://images.unsplash.com/photo-1501785888041-af3ef285b470?auto=format&fit=crop&w=600&q=80',
  ),

  // ── Island ──
  Place(
    name: 'Talikud Island',
    location: 'South of Samal',
    rating: 4.9,
    category: 'Island',
    gradient: const [_P.skyBlue, _P.deepNavy],
    description:
        'Secluded island paradise with pristine coral reefs and untouched beaches.',
    price: '₱200 boat ride',
    owner: 'Talikud LGU & Maritime',
    imageUrl: 'https://ik.imagekit.io/tvlk/xpe-asset/AyJ40ZAo1DOyPyKLZ9c3RGQHTP2oT4ZXW+QmPVVkFQiXFSv42UaHGzSmaSzQ8DO5QIbWPZuF+VkYVRk6gh-Vg4ECbfuQRQ4pHjWJ5Rmbtkk=/2000297407829/Talicud-Island-Hopping---1-Day-Tour-c36915d0-9bbf-4f74-8810-a97e53ed0b93.jpeg?tr=q-60,c-at_max,w-740,h-500&_src=imagekit',
  ),
  Place(
    name: 'Vanishing Island',
    location: 'Samal Strait',
    rating: 4.8,
    category: 'Island',
    gradient: const [_P.skyBlue, _P.navy],
    description:
        'A sandbar that appears only during low tide — a truly magical experience.',
    price: '₱300 boat tour',
    owner: 'Samal Boat Operators Assoc.',
    imageUrl: 'https://blogger.googleusercontent.com/img/b/R29vZ2xl/AVvXsEjMjE1W_4BUks0wWQTiH3rdutZk_Kir-NJBwtcDZs5zaVW54KlsP7szQrHOcV1A9mXP8goWdHor7Txe19bmpZj7UwIUMjznw05LHJjoYcupY8Ni5n2ZrpzuQrIfaLiRIcecWOcuDZfZEtU/s1600/vanishing2.jpg',
  ),
  Place(
    name: 'Coral Garden',
    location: 'Talikud Island',
    rating: 4.7,
    category: 'Island',
    gradient: const [_P.skyBlue, _P.blue],
    description:
        'Underwater paradise with vibrant coral formations and tropical fish.',
    price: '₱500 snorkel tour',
    owner: 'Talikud Marine Sanctuary',
    imageUrl: 'https://images.unsplash.com/photo-1546026423-cc4642628d2b?auto=format&fit=crop&w=600&q=80',
  ),
];

// ── Notification Data ────────────────────────────────────────────────
class _Notif {
  final String title;
  final String body;
  final String time;
  final IconData icon;

  const _Notif(this.title, this.body, this.time, this.icon);
}

const _notifications = [
  _Notif(
    'Welcome to SamalNav!',
    'Start exploring the best spots on Samal Island.',
    'Just now',
    Icons.waving_hand_rounded,
  ),
  _Notif(
    'New: Island Hopping Package',
    '3-day island hopping is now available for ₱4,500/person.',
    '2h ago',
    Icons.card_travel_rounded,
  ),
  _Notif(
    'Weekend Deal',
    'Get 20% off Isla Reta entrance this Saturday!',
    '5h ago',
    Icons.local_offer_rounded,
  ),
  _Notif(
    'Tide Alert',
    'Vanishing Island will appear tomorrow 6AM – 10AM.',
    '1d ago',
    Icons.water_rounded,
  ),
];

// ═════════════════════════════════════════════════════════════════════
//  HOME PAGE
// ═════════════════════════════════════════════════════════════════════
class _HomeHover extends StatefulWidget {
  const _HomeHover({required this.child, this.radius = 20});

  final Widget child;
  final double radius;

  @override
  State<_HomeHover> createState() => _HomeHoverState();
}

class _HomeHoverState extends State<_HomeHover> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final animate = !MediaQuery.disableAnimationsOf(context);
    final raised = animate && _hovering;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: AnimatedContainer(
        duration: animate ? const Duration(milliseconds: 200) : Duration.zero,
        curve: _hovering ? Curves.easeInCubic : Curves.easeOutCubic,
        transform: Matrix4.translationValues(0, raised ? -3 : 0, 0),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(widget.radius),
          boxShadow: [
            BoxShadow(
              color: raised ? const Color(0x2313315C) : Colors.transparent,
              blurRadius: raised ? 20 : 0,
              offset: Offset(0, raised ? 7 : 0),
            ),
          ],
        ),
        child: widget.child,
      ),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';
  String _selectedCategory = 'All';
  late List<Place> _places;
  SupabaseClient? _favoritesClient;
  String? _favoritesUserId;
  List<FavoriteItem> _savedFavorites = [];
  final Set<String> _guestFavorites = {};
  final Set<String> _pendingFavorites = {};
  bool _loadingFavorites = false;
  bool _favoritesUnavailable = false;
  late Timer _clockTimer;
  final _now = ValueNotifier(DateTime.now().toUtc().add(const Duration(hours: 8)));
  late Future<SamalCurrentWeather?> _weather;

  final _categories = [
    {'name': 'All', 'icon': Icons.explore_rounded},
    {'name': 'Beach', 'icon': Icons.beach_access_rounded},
    {'name': 'Resort', 'icon': Icons.villa_rounded},
    {'name': 'Falls', 'icon': Icons.water_drop_rounded},
    {'name': 'Mountain', 'icon': Icons.landscape_rounded},
    {'name': 'Island', 'icon': Icons.water_rounded},
    {'name': 'Historical', 'icon': Icons.account_balance_rounded},
    {'name': 'Hotel', 'icon': Icons.hotel_rounded},
    {'name': 'Forest', 'icon': Icons.park_rounded},
  ];

  @override
  void initState() {
    super.initState();
    _places = _allPlaces();
    _loadPlaces();
    _loadFavorites();
    _weather = SamalCurrentWeather.getCurrent();
    _searchCtrl.addListener(() {
      setState(() => _searchQuery = _searchCtrl.text.trim().toLowerCase());
    });
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      final current = DateTime.now().toUtc().add(const Duration(hours: 8));
      if (current.difference(_now.value).abs() >= const Duration(minutes: 1) ||
          current.minute != _now.value.minute) {
        _now.value = current;
        if (current.minute % 15 == 0) {
          setState(() => _weather = SamalCurrentWeather.getCurrent());
        }
      }
    });
  }

  Future<void> _loadPlaces() async {
    try {
      final records = await DestinationService.getAll();
      debugPrint('HomePage: Loaded ${records.length} destinations from service');
      if (records.isNotEmpty) {
        for (final r in records.take(3)) {
          debugPrint('  → ${r.name} | category=${r.category} | status=${r.status}');
        }
      }
      if (mounted && records.isNotEmpty) {
        setState(() {
          _places = records.map((r) => Place.fromRecord(r)).toList();
        });
      }
    } catch (e) {
      debugPrint('Error loading places in HomePage: $e');
    }
  }

  @override
  void dispose() {
    _clockTimer.cancel();
    _now.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  List<Place> get _filteredByCategory {
    if (_selectedCategory == 'All') return _places;
    return _places.where((p) => p.category.toLowerCase() == _selectedCategory.toLowerCase()).toList();
  }

  Future<void> _loadFavorites() async {
    final SupabaseClient client;
    try {
      client = Supabase.instance.client;
    } on AssertionError {
      return;
    }
    final userId = client.auth.currentUser?.id;
    if (userId == null) return;
    setState(() {
      _favoritesClient = client;
      _favoritesUserId = userId;
      _loadingFavorites = true;
      _favoritesUnavailable = false;
    });
    try {
      final rows = await client
          .from('favorites')
          .select()
          .eq('user_id', userId)
          .order('created_at', ascending: false);
      if (!mounted || client.auth.currentUser?.id != userId) return;
      setState(() => _savedFavorites = rows.map(FavoriteItem.fromRow).toList());
    } catch (_) {
      if (mounted) setState(() => _favoritesUnavailable = true);
    } finally {
      if (mounted) setState(() => _loadingFavorites = false);
    }
  }

  bool _matchesFavorite(Place place, FavoriteItem item) {
    if (place.favoriteRowId == item.id) return true;
    final destinationId = place.destinationId;
    if (destinationId != null && item.destinationId != null) {
      return destinationId == item.destinationId;
    }
    return place.name.trim().toLowerCase() == item.name.trim().toLowerCase();
  }

  String _favoriteKey(Place place) => place.name.trim().toLowerCase();

  bool _isFavorite(Place place) => _favoritesUserId == null
      ? _guestFavorites.contains(_favoriteKey(place))
      : _savedFavorites.any((item) => _matchesFavorite(place, item));

  List<Place> get _favoritePlaces {
    if (_favoritesUserId == null) return _places.where(_isFavorite).toList();
    final seen = <String>{};
    return [
      for (final item in _savedFavorites)
        if (seen.add(item.destinationId ?? item.name.trim().toLowerCase()))
          _places.where((place) => _matchesFavorite(place, item)).firstOrNull ??
              Place(
                destinationId: item.destinationId,
                favoriteRowId: item.id,
                name: item.displayName,
                location: item.location,
                rating: item.rating,
                category: item.category,
                gradient: item.gradient,
                description: 'Saved destination in Samal.',
                price: 'Price unavailable',
                owner: 'Samal Tourism Board',
                imageUrl: item.resolvedImageUrl,
              ),
    ];
  }

  List<Place> get _popularPlaces {
    final sorted = List<Place>.from(_places)
      ..sort((a, b) => (b.rating ?? 0.0).compareTo(a.rating ?? 0.0));
    return sorted.take(5).toList();
  }

  List<Place> get _searchResults {
    if (_searchQuery.isEmpty) return [];
    return _places
        .where(
          (p) =>
              p.name.toLowerCase().contains(_searchQuery) ||
              p.location.toLowerCase().contains(_searchQuery) ||
              p.category.toLowerCase().contains(_searchQuery),
        )
        .toList();
  }

  Future<bool> _toggleFavorite(Place place) async {
    final key = _favoriteKey(place);
    final liked = _isFavorite(place);
    final client = _favoritesClient;
    final userId = _favoritesUserId;
    if (_loadingFavorites || _pendingFavorites.contains(key)) return liked;

    if (client == null || userId == null) {
      setState(() {
        if (liked) {
          _guestFavorites.remove(key);
        } else {
          _guestFavorites.add(key);
        }
      });
      return !liked;
    }
    if (client.auth.currentUser?.id != userId || _favoritesUnavailable) {
      return liked;
    }

    setState(() => _pendingFavorites.add(key));
    try {
      if (liked) {
        final ids = _savedFavorites
            .where((item) => _matchesFavorite(place, item))
            .map((item) => item.id)
            .toList();
        await client.from('favorites').delete().eq('user_id', userId).inFilter('id', ids);
        if (mounted) {
          setState(() => _savedFavorites.removeWhere((item) => ids.contains(item.id)));
        }
      } else {
        final values = {
          'user_id': userId,
          'destination_id': place.destinationId,
          'place_name': place.name,
          'location': place.location,
          'category': place.category,
          'rating': place.rating,
        };
        final row = place.destinationId == null
            ? await client.from('favorites').insert(values).select().single()
            : await client
                  .from('favorites')
                  .upsert(values, onConflict: 'user_id,destination_id')
                  .select()
                  .single();
        if (mounted) setState(() => _savedFavorites.insert(0, FavoriteItem.fromRow(row)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not update your favorites. Try again.')),
        );
      }
      return liked;
    } finally {
      if (mounted) setState(() => _pendingFavorites.remove(key));
    }
    if (!mounted) return !liked;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          !liked
              ? 'Added ${place.name} to favorites'
              : 'Removed ${place.name} from favorites',
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
        ),
        backgroundColor: _P.deepNavy,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        duration: const Duration(seconds: 2),
      ),
    );
    return !liked;
  }

  void _showNotifications() {
    Navigator.push(context, MaterialPageRoute(builder: (context) => const NotificationsPage()));
  }

  void _showPlaceDetail(Place place) {
    place.isLiked = _isFavorite(place);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PlaceDetailsPage(place: place, onToggleFavorite: _toggleFavorite),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isSearching = _searchQuery.isNotEmpty;
    final results = isSearching ? _searchResults : _filteredByCategory;
    final favorites = _favoritePlaces;

    return ColoredBox(
      color: const Color(0xFFF6F8FB),
      child: SafeArea(
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 104),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          color: _P.iceBlue,
                          shape: BoxShape.circle,
                        ),
                        child: Padding(
                          padding: EdgeInsets.all(11),
                          child: Icon(Icons.explore_rounded, color: _P.navy),
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Text(
                          'Samal Nav',
                          style: TextStyle(
                            color: _P.deepNavy,
                            fontSize: 21,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      _HomeHover(
                        radius: 24,
                        child: IconButton.filledTonal(
                          tooltip: 'Notifications',
                          style: IconButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: _P.navy,
                        ),
                        onPressed: _showNotifications,
                        icon: const Icon(Icons.notifications_none_rounded),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  if (!isSearching) ...[
                    _HomeHover(radius: 28, child: _buildExploreBanner()),
                    const SizedBox(height: 16),
                  ],
                  _HomeHover(
                    radius: 18,
                    child: TextField(
                      controller: _searchCtrl,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) => FocusScope.of(context).unfocus(),
                      style: const TextStyle(color: _P.deepNavy),
                      decoration: InputDecoration(
                        hintText: 'Search destinations',
                        hintStyle: const TextStyle(color: _P.inkSoft),
                        prefixIcon: const Icon(Icons.search_rounded, color: _P.navy),
                        suffixIcon: _searchCtrl.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Clear search',
                                onPressed: _searchCtrl.clear,
                                color: _P.inkSoft,
                                icon: const Icon(Icons.close_rounded),
                              ),
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(18),
                          borderSide: BorderSide.none,
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(18),
                          borderSide: const BorderSide(color: _P.blue, width: 2),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  if (!isSearching) ...[
                    _HomeHover(child: _buildSamalConditions()),
                    const SizedBox(height: 20),
                    _buildCategoryFilters(),
                    const SizedBox(height: 22),
                  ],
                  _homeHeading(
                    isSearching ? 'Search results' : 'Recommended places',
                  ),
                  const SizedBox(height: 12),
                  if (results.isEmpty)
                    _homeEmptyState(
                      isSearching
                          ? 'No places match “${_searchCtrl.text.trim()}”.'
                          : 'No places in this category yet.',
                      Icons.search_off_rounded,
                    )
                  else
                    _buildPlaceShelf(results),
                  if (!isSearching) ...[
                    const SizedBox(height: 26),
                    _homeHeading('Favorite places'),
                    const SizedBox(height: 12),
                    if (_loadingFavorites)
                      _homeEmptyState('Loading favorites…', Icons.favorite_border_rounded)
                    else if (_favoritesUnavailable)
                      OutlinedButton(onPressed: _loadFavorites, child: const Text('Retry loading favorites'))
                    else if (favorites.isEmpty)
                      _homeEmptyState(
                        'Tap the heart on a place to save it here.',
                        Icons.favorite_border_rounded,
                      )
                    else
                      SizedBox(
                        height: 120,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.only(top: 5),
                          itemCount: favorites.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 12),
                          itemBuilder: (_, index) => _HomeHover(
                            child: _buildFavChip(favorites[index]),
                          ),
                        ),
                      ),
                    const SizedBox(height: 26),
                    _homeHeading('Popular in Samal'),
                    const SizedBox(height: 12),
                    _buildPlaceShelf(_popularPlaces),
                    const SizedBox(height: 26),
                    _buildCircuitPlanning(),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildExploreBanner() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: Stack(
        children: [
          Positioned.fill(
            child: Image.asset(
              'assets/images/entry-coast.jpg',
              fit: BoxFit.cover,
              alignment: Alignment.centerRight,
              excludeFromSemantics: true,
              errorBuilder: (_, _, _) => const ColoredBox(color: _P.navy),
            ),
          ),
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomLeft,
                  end: Alignment.topRight,
                  colors: [Color(0xFF0A1F44), Color(0xD50A1F44), Color(0x2513315C)],
                  stops: [0, 0.52, 1],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Explore Samal',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 35,
                    fontWeight: FontWeight.w800,
                    height: 1.08,
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Find beaches, waterfalls, and places to visit.',
                  style: TextStyle(color: Colors.white, fontSize: 14),
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFDCF7DB),
                    foregroundColor: _P.deepNavy,
                    minimumSize: const Size(0, 50),
                    padding: const EdgeInsets.symmetric(horizontal: 21),
                    textStyle: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  onPressed: () => Navigator.of(context).pushReplacementNamed(
                    AppRoutes.plan,
                    arguments: {'isTabSwitch': true},
                  ),
                  icon: const Icon(Icons.explore_rounded, size: 22),
                  label: const Text('Let’s plan a trip'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSamalConditions() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: const Color(0xFFDCE5F2)),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ValueListenableBuilder<DateTime>(
              valueListenable: _now,
              builder: (context, time, _) {
                final localizations = MaterialLocalizations.of(context);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Samal local time',
                      style: TextStyle(color: _P.inkSoft, fontSize: 12),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      localizations.formatTimeOfDay(
                        TimeOfDay(hour: time.hour, minute: time.minute),
                        alwaysUse24HourFormat:
                            MediaQuery.alwaysUse24HourFormatOf(context),
                      ),
                      style: const TextStyle(
                        color: _P.deepNavy,
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      localizations.formatMediumDate(time),
                      style: const TextStyle(color: _P.inkSoft, fontSize: 12),
                    ),
                  ],
                );
              },
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FutureBuilder<SamalCurrentWeather?>(
              future: _weather,
              builder: (context, snapshot) {
                final weather = snapshot.data;
                final icon = switch (weather) {
                  SamalCurrentWeather(code: 0 || 1, isDay: true) =>
                    Icons.wb_sunny_rounded,
                  SamalCurrentWeather(code: 0 || 1) => Icons.nights_stay_rounded,
                  SamalCurrentWeather(code: >= 51 && < 95) => Icons.water_drop_rounded,
                  SamalCurrentWeather(code: >= 95) => Icons.thunderstorm_rounded,
                  _ => Icons.cloud_outlined,
                };
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (weather != null)
                      Wrap(
                        alignment: WrapAlignment.end,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 5,
                        children: [
                          Icon(icon, color: _P.blue, size: 20),
                          Text(
                            '${weather.temperatureC.round()}°C',
                            style: const TextStyle(
                              color: _P.deepNavy,
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    Text(
                      weather?.description ??
                          (snapshot.connectionState == ConnectionState.done
                              ? 'Weather unavailable'
                              : 'Loading weather…'),
                      textAlign: TextAlign.end,
                      style: const TextStyle(color: _P.inkSoft, fontSize: 12),
                    ),
                    const Text(
                      'Open-Meteo',
                      style: TextStyle(color: _P.inkSoft, fontSize: 11),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryFilters() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.only(top: 4, bottom: 3),
      child: Row(
        children: [
          for (final category in _categories)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: _HomeHover(
                radius: 24,
                child: ChoiceChip(
                  label: Text(category['name'] as String),
                  avatar: Icon(category['icon'] as IconData, size: 17),
                  selected: _selectedCategory == category['name'],
                  onSelected: (_) {
                    setState(() => _selectedCategory = category['name'] as String);
                  },
                  showCheckmark: false,
                  backgroundColor: Colors.white,
                  selectedColor: _P.iceBlue,
                  labelStyle: const TextStyle(
                    color: _P.deepNavy,
                    fontWeight: FontWeight.w600,
                  ),
                  iconTheme: const IconThemeData(color: _P.navy),
                  side: const BorderSide(color: Color(0xFFDCE5F2)),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildPlaceShelf(List<Place> places) {
    return SizedBox(
      height: 250,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.only(top: 5, bottom: 8),
        itemCount: places.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (_, index) => _HomeHover(
          radius: 24,
          child: _buildBigCard(places[index]),
        ),
      ),
    );
  }

  Widget _homeHeading(String title) {
    return Semantics(
      header: true,
      child: Text(
        title,
        style: const TextStyle(
          color: _P.deepNavy,
          fontSize: 21,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  Widget _homeEmptyState(String message, IconData icon) {
    return _HomeHover(
      radius: 18,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: const Color(0xFFDCE5F2)),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            Icon(icon, color: _P.navy, size: 21),
            const SizedBox(width: 10),
            Expanded(
              child: Text(message, style: const TextStyle(color: _P.inkSoft)),
            ),
          ],
        ),
      ),
    );
  }

  // Big vertical card (for category browsing)
  Widget _buildBigCard(Place place) {
    final liked = _isFavorite(place);
    final reviews = globalReviews[place.name] ?? [];
    final reviewCount = reviews.length;
    final avgRating = getAverageRating(place.name, place.rating);

    return GestureDetector(
      onTap: () => _showPlaceDetail(place),
      child: Container(
        width: 224,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: _P.deepNavy.withValues(alpha: 0.08),
              blurRadius: 16,
              spreadRadius: -2,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top half: Picture
              Expanded(
                child: SizedBox(
                  width: double.infinity,
                  child: place.imageUrl.isNotEmpty
                      ? DestinationPhoto(
                          place.imageUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) => Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: place.gradient,
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                            ),
                          ),
                        )
                      : Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: place.gradient,
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                          ),
                        ),
                ),
              ),

              // Bottom half: White container
              Container(
                color: Colors.white,
                padding: const EdgeInsets.fromLTRB(12, 10, 10, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // Left side: Name, Rating & Location
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Name
                          Text(
                            place.name,
                            style: const TextStyle(
                              color: _P.deepNavy,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.2,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 3),
                          // Rating star under name with count of people who rated
                          Row(
                            children: [
                              const Icon(
                                Icons.star_rounded,
                                color: Color(0xFFFFA726),
                                size: 15,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                avgRating != null ? avgRating.toStringAsFixed(1) : 'N/A',
                                style: const TextStyle(
                                  color: _P.deepNavy,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '($reviewCount)',
                                style: const TextStyle(
                                  color: _P.inkSoft,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          // Exact location
                          Row(
                            children: [
                              const Icon(
                                Icons.location_on_rounded,
                                color: _P.blue,
                                size: 13,
                              ),
                              const SizedBox(width: 3),
                              Expanded(
                                child: Text(
                                  place.location,
                                  style: const TextStyle(
                                    color: _P.inkSoft,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w500,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton.filledTonal(
                      tooltip: liked
                          ? 'Remove ${place.name} from favorites'
                          : 'Save ${place.name} to favorites',
                      onPressed: _loadingFavorites ||
                              _favoritesUnavailable ||
                              _pendingFavorites.contains(_favoriteKey(place))
                          ? null
                          : () => _toggleFavorite(place),
                      isSelected: liked,
                      style: IconButton.styleFrom(
                        backgroundColor: liked
                            ? const Color(0xFFFFECEC)
                            : const Color(0xFFF3F5F9),
                        foregroundColor: liked
                            ? Colors.redAccent
                            : _P.inkSoft,
                      ),
                      icon: const Icon(Icons.favorite_border_rounded, size: 19),
                      selectedIcon: const Icon(Icons.favorite_rounded, size: 19),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Small horizontal favorite chip
  Widget _buildFavChip(Place place) {
    return GestureDetector(
      onTap: () => _showPlaceDetail(place),
      child: Container(
        width: 200,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          image: DecorationImage(
            image: DestinationPhoto.provider(place.imageUrl),
            onError: (_, _) {},
            fit: BoxFit.cover,
            colorFilter: ColorFilter.mode(
              Colors.black.withValues(alpha: 0.25),
              BlendMode.srcOver,
            ),
          ),
          gradient: LinearGradient(
            colors: place.gradient,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(22),
          boxShadow: [
            BoxShadow(
              color: place.gradient[1].withValues(alpha: 0.25),
              blurRadius: 14,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    place.name,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                GestureDetector(
                  onTap: () => _toggleFavorite(place),
                  child: const Icon(
                    Icons.favorite_rounded,
                    color: Colors.redAccent,
                    size: 18,
                  ),
                ),
              ],
            ),
            Row(
              children: [
                const Icon(
                  Icons.location_on_rounded,
                  color: Colors.white60,
                  size: 12,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    place.location,
                    style: const TextStyle(color: Colors.white60, fontSize: 11),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(
                  Icons.star_rounded,
                  color: Color(0xFFFFA726),
                  size: 12,
                ),
                const SizedBox(width: 2),
                Text(
                  getAverageRating(place.name, place.rating)?.toStringAsFixed(1) ?? 'N/A',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════
  //  CIRCUIT PLANNING
  // ═══════════════════════════════════════════════════════════════════

  Widget _buildCircuitPlanning() {
    const circuits = [
      (
        name: 'Sun and Beach Leisure',
        icon: Icons.beach_access_rounded,
        background: Color(0xFFFFE9BC),
        foreground: Color(0xFF805125),
      ),
      (
        name: 'Central Adventure',
        icon: Icons.terrain_rounded,
        background: Color(0xFFD7E5FF),
        foreground: Color(0xFF294A98),
      ),
      (
        name: 'North Eco Park',
        icon: Icons.park_rounded,
        background: Color(0xFFCFEBD8),
        foreground: Color(0xFF245C46),
      ),
      (
        name: 'South Gardens',
        icon: Icons.local_florist_rounded,
        background: Color(0xFFF7DAE9),
        foreground: Color(0xFF853D5D),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _homeHeading('Circuit Planning'),
        const SizedBox(height: 5),
        const Text(
          'Tourism circuits published by Samal Turismo',
          style: TextStyle(color: _P.inkSoft, fontSize: 13),
        ),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, constraints) {
            const gap = 12.0;
            final columns = switch (constraints.maxWidth) {
              >= 860 => 4,
              >= 350 => 2,
              _ => 1,
            };
            final cardWidth =
                (constraints.maxWidth - gap * (columns - 1)) / columns;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final circuit in circuits)
                  _HomeHover(
                    radius: 22,
                    child: Container(
                      width: cardWidth,
                      constraints: const BoxConstraints(minHeight: 126),
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Colors.white, circuit.background],
                        ),
                        border: Border.all(
                          color: circuit.foreground.withValues(alpha: 0.16),
                        ),
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Stack(
                        children: [
                          Positioned(
                            right: -10,
                            bottom: -16,
                            child: Icon(
                              circuit.icon,
                              color: circuit.foreground.withValues(alpha: 0.10),
                              size: 92,
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.85),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.all(9),
                                    child: Icon(
                                      circuit.icon,
                                      color: circuit.foreground,
                                      size: 21,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 13),
                                Text(
                                  circuit.name,
                                  style: TextStyle(
                                    color: circuit.foreground,
                                    fontSize: 17,
                                    height: 1.16,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 6),
        Align(
          alignment: Alignment.center,
          child: _HomeHover(
            radius: 24,
            child: TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: _P.blue),
              onPressed: _openOfficialCircuits,
              icon: const Icon(Icons.open_in_new_rounded, size: 17),
              label: const Text('View official tourism listing'),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _openOfficialCircuits() async {
    final uri = Uri.https('turismo.samalcity.gov.ph', '/');
    if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Open Samal Turismo at $uri')),
    );
  }


  // ignore: unused_element
  IconData _getCategoryIcon(String category) {
    switch (category) {
      case 'Beach':
        return Icons.beach_access_rounded;
      case 'Forest':
        return Icons.park_rounded;
      case 'Mountain':
        return Icons.landscape_rounded;
      case 'Island':
        return Icons.water_rounded;
      default:
        return Icons.place_rounded;
    }
  }

  // ── Rating Summary (Google Play Store Style) ──
  // ignore: unused_element
  Widget _buildRatingSummary(String placeName, double? defaultRating) {
    final reviews = globalReviews[placeName] ?? [];
    final avgRating = getAverageRating(placeName, defaultRating);
    final totalReviews = reviews.length;

    // Count per star
    final Map<int, int> starCounts = {5: 0, 4: 0, 3: 0, 2: 0, 1: 0};
    for (var r in reviews) {
      final s = r.rating.round().clamp(1, 5);
      starCounts[s] = (starCounts[s] ?? 0) + 1;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Ratings and reviews',
              style: TextStyle(
                color: _P.deepNavy,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            IconButton(
              onPressed: () => _showWriteReviewSheet(placeName),
              icon: const Icon(
                Icons.chevron_right_rounded,
                color: _P.blue,
                size: 28,
              ),
              style: IconButton.styleFrom(
                backgroundColor: _P.iceBlue,
                padding: EdgeInsets.zero,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (reviews.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Center(
              child: Text(
                'No reviews yet. Be the first to review!',
                style: TextStyle(color: _P.inkSoft, fontStyle: FontStyle.italic),
              ),
            ),
          )
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Big average number
              Column(
                children: [
                  Text(
                    avgRating != null ? avgRating.toStringAsFixed(1) : 'N/A',
                    style: const TextStyle(
                      color: _P.deepNavy,
                      fontSize: 42,
                      fontWeight: FontWeight.w800,
                      height: 1,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: List.generate(5, (i) {
                      final filled = (avgRating ?? 0.0) - i;
                      return Icon(
                        filled >= 0.75
                            ? Icons.star_rounded
                            : filled >= 0.25
                                ? Icons.star_half_rounded
                                : Icons.star_border_rounded,
                        color: _P.blue,
                        size: 16,
                      );
                    }),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$totalReviews reviews',
                    style: TextStyle(
                      color: Colors.grey.shade600,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 20),
              // Star breakdown bars
              Expanded(
                child: Column(
                  children: List.generate(5, (i) {
                    final star = 5 - i;
                    final count = starCounts[star] ?? 0;
                    final pct = totalReviews > 0 ? count / totalReviews : 0.0;
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 12,
                            child: Text(
                              '$star',
                              style: TextStyle(
                                color: Colors.grey.shade600,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: pct,
                                minHeight: 10,
                                backgroundColor: Colors.grey.shade200,
                                valueColor: const AlwaysStoppedAnimation<Color>(
                                  _P.blue,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ),
              ),
            ],
          ),
      ],
    );
  }

  // ── Rate This Spot Section ──
  // ignore: unused_element
  Widget _buildRateThisSpot(String placeName) {
    final reviews = globalReviews[placeName] ?? [];
    final myReviews = reviews.where((r) => r.authorName == 'You').toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.grey.shade50,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.grey.shade200),
          ),
          child: Column(
            children: [
              const Text(
                'Rate this spot',
                style: TextStyle(
                  color: _P.deepNavy,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Tell others what you think',
                style: TextStyle(
                  color: Colors.grey.shade500,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(5, (i) {
                  return GestureDetector(
                    onTap: () => _showWriteReviewSheet(placeName, initialRating: i + 1),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Icon(
                        Icons.star_border_rounded,
                        color: Colors.grey.shade400,
                        size: 36,
                      ),
                    ),
                  );
                }),
              ),
            ],
          ),
        ),
        if (myReviews.isNotEmpty) ...[
          const SizedBox(height: 16),
          const Text(
            'Your review history',
            style: TextStyle(
              color: _P.deepNavy,
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: myReviews.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (ctx, idx) {
              final r = myReviews[idx];
              final diff = DateTime.now().difference(r.date);
              String dateStr = '${r.date.day}/${r.date.month}/${r.date.year}';
              if (diff.inDays == 0) dateStr = 'Today';
              if (diff.inDays == 1) dateStr = 'Yesterday';
              if (diff.inDays > 1 && diff.inDays < 30) dateStr = '${diff.inDays} days ago';

              return Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _P.iceBlue.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: List.generate(5, (i) {
                            return Icon(
                              i < r.rating.round()
                                  ? Icons.star_rounded
                                  : Icons.star_border_rounded,
                              color: _P.blue,
                              size: 14,
                            );
                          }),
                        ),
                        Text(
                          dateStr,
                          style: TextStyle(
                            color: Colors.grey.shade600,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      r.comment,
                      style: const TextStyle(
                        color: _P.deepNavy,
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ],
    );
  }

  // ── Reviews List (Individual review cards with helpful buttons) ──
  // ignore: unused_element
  Widget _buildReviewsSection(String placeName) {
    final reviews = globalReviews[placeName] ?? [];
    if (reviews.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: reviews.length,
          separatorBuilder: (_, _) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Divider(color: Colors.grey.shade200, height: 1),
          ),
          itemBuilder: (context, index) {
            final r = reviews[index];
            // Format date
            final diff = DateTime.now().difference(r.date);
            String dateStr;
            if (diff.inDays == 0) {
              dateStr = 'Today';
            } else if (diff.inDays == 1) {
              dateStr = 'Yesterday';
            } else if (diff.inDays < 30) {
              dateStr = '${diff.inDays} days ago';
            } else if (diff.inDays < 365) {
              final months = (diff.inDays / 30).floor();
              dateStr = '$months month${months > 1 ? 's' : ''} ago';
            } else {
              dateStr = '${r.date.day}/${r.date.month}/${r.date.year}';
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Author row with avatar
                Row(
                  children: [
                    CircleAvatar(
                      radius: 16,
                      backgroundColor: _P.blue.withValues(alpha: 0.15),
                      child: Text(
                        r.authorName[0].toUpperCase(),
                        style: const TextStyle(
                          color: _P.blue,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      r.authorName,
                      style: const TextStyle(
                        color: _P.deepNavy,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                // Stars + Date
                Row(
                  children: [
                    ...List.generate(5, (i) {
                      return Icon(
                        i < r.rating.round()
                            ? Icons.star_rounded
                            : Icons.star_border_rounded,
                        color: _P.blue,
                        size: 14,
                      );
                    }),
                    const SizedBox(width: 8),
                    Text(
                      dateStr,
                      style: TextStyle(
                        color: Colors.grey.shade500,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                // Comment
                Text(
                  r.comment,
                  style: const TextStyle(
                    color: _P.inkSoft,
                    fontSize: 13.5,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 10),
                // Helpful section
                Row(
                  children: [
                    Text(
                      'Was this review helpful?',
                      style: TextStyle(
                        color: Colors.grey.shade500,
                        fontSize: 12,
                      ),
                    ),
                    const Spacer(),
                    _helpfulButton(
                      label: 'Yes',
                      count: r.helpfulYes,
                      icon: Icons.thumb_up_alt_outlined,
                      onTap: () {
                        setState(() => r.helpfulYes++);
                      },
                    ),
                    const SizedBox(width: 8),
                    _helpfulButton(
                      label: 'No',
                      count: r.helpfulNo,
                      icon: Icons.thumb_down_alt_outlined,
                      onTap: () {
                        setState(() => r.helpfulNo++);
                      },
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _helpfulButton({
    required String label,
    required int count,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          border: Border.all(color: Colors.grey.shade300),
          borderRadius: BorderRadius.circular(50),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: Colors.grey.shade600),
            const SizedBox(width: 4),
            Text(
              '$count',
              style: TextStyle(
                color: Colors.grey.shade600,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showWriteReviewSheet(String placeName, {int initialRating = 5}) {
    int selectedRating = initialRating;
    final textController = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom,
              ),
              child: Container(
                padding: const EdgeInsets.all(24),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(28),
                    topRight: Radius.circular(28),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Write a Review',
                      style: TextStyle(
                        color: _P.deepNavy,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      'Rating',
                      style: TextStyle(
                        color: _P.inkSoft,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: List.generate(5, (index) {
                        return IconButton(
                          onPressed: () =>
                              setSheetState(() => selectedRating = index + 1),
                          icon: Icon(
                            index < selectedRating
                                ? Icons.star_rounded
                                : Icons.star_border_rounded,
                            color: index < selectedRating
                                ? _P.blue
                                : Colors.grey.shade300,
                            size: 32,
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      'Comment',
                      style: TextStyle(
                        color: _P.inkSoft,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: textController,
                      style: const TextStyle(color: Colors.black),
                      maxLines: 3,
                      decoration: InputDecoration(
                        hintText: 'Share your experience...',
                        hintStyle: const TextStyle(color: _P.inkSoft),
                        filled: true,
                        fillColor: Colors.grey.shade50,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _P.blue,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        onPressed: () {
                          if (textController.text.trim().isEmpty) return;

                          final newReview = Review(
                            authorName: 'You',
                            rating: selectedRating.toDouble(),
                            comment: textController.text.trim(),
                            date: DateTime.now(),
                          );

                          setState(() {
                            if (globalReviews.containsKey(placeName)) {
                              globalReviews[placeName]!.insert(0, newReview);
                            } else {
                              globalReviews[placeName] = [newReview];
                            }
                          });

                          Navigator.pop(ctx); // close review sheet
                          Navigator.pop(
                            context,
                          ); // close details sheet so user can reopen and see it fresh
                          _showPlaceDetail(
                            _places.firstWhere(
                              (p) => p.name == placeName,
                              orElse: () => _places.first,
                            ),
                          );
                        },
                        child: const Text(
                          'Submit Review',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

}

// ═════════════════════════════════════════════════════════════════════
//  NOTIFICATIONS PAGE
// ═════════════════════════════════════════════════════════════════════
class NotificationsPage extends StatelessWidget {
  const NotificationsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade50,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Notifications',
          style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 20, 20, 10),
            child: Text(
              'Recent Updates',
              style: TextStyle(
                color: Colors.grey,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              itemCount: _notifications.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                if (index == 2) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 10),
                        child: Text(
                          'Earlier',
                          style: TextStyle(
                            color: Colors.grey,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      ),
                      _buildNotificationCard(_notifications[index], index),
                    ],
                  );
                }
                return _buildNotificationCard(_notifications[index], index);
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: const [
                Icon(Icons.done_all, color: Colors.blue, size: 20),
                SizedBox(width: 8),
                Text(
                  'Mark all as read',
                  style: TextStyle(
                    color: Colors.blue,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNotificationCard(_Notif n, int index) {
    List<Color> colors = [Colors.green, Colors.blue, Colors.cyan, Colors.orange, Colors.purple];
    Color bgColor = colors[index % colors.length];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.blue, width: 1),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: bgColor,
              shape: BoxShape.circle,
            ),
            child: Icon(n.icon, color: Colors.white),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        n.title,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: Colors.black87,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      n.time,
                      style: const TextStyle(
                        color: Colors.grey,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  n.body,
                  style: const TextStyle(
                    color: Colors.grey,
                    fontSize: 14,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════
//  PLACE DETAILS PAGE
// ═════════════════════════════════════════════════════════════════════
class PlaceDetailsPage extends StatefulWidget {
  final Place place;
  const PlaceDetailsPage({
    super.key,
    required this.place,
    this.onToggleFavorite,
  });

  final Future<bool> Function(Place)? onToggleFavorite;

  @override
  State<PlaceDetailsPage> createState() => _PlaceDetailsPageState();
}

class _PlaceDetailsPageState extends State<PlaceDetailsPage> {
  @override
  Widget build(BuildContext context) {
    final place = widget.place;
    
    return Scaffold(
      backgroundColor: Colors.grey.shade50,
      body: Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 100),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Hero Image (Stack)
                Stack(
                  children: [
                    DestinationPhoto(
                      place.imageUrl,
                      width: double.infinity,
                      height: 350,
                      fit: BoxFit.cover,
                    ),
                    Positioned(
                      bottom: 0,
                      left: 0,
                      right: 0,
                      height: 150,
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                            colors: [
                              Colors.black.withValues(alpha: 0.8),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 40,
                      left: 16,
                      child: GestureDetector(
                        onTap: () => Navigator.pop(context),
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.arrow_back, color: Colors.black),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 40,
                      right: 16,
                      child: GestureDetector(
                        onTap: () async {
                          final toggle = widget.onToggleFavorite;
                          final liked = toggle == null
                              ? !place.isLiked
                              : await toggle(place);
                          if (mounted) setState(() => place.isLiked = liked);
                        },
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            place.isLiked ? Icons.favorite : Icons.favorite_border,
                            color: Colors.red,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      bottom: 20,
                      left: 20,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            place.name,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 28,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              const Icon(Icons.location_on, color: Colors.white70, size: 16),
                              const SizedBox(width: 4),
                              Text(
                                place.location,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 16,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                
                // Summary Cards
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _buildSummaryCard('Rating', place.rating != null ? '⭐ ${place.rating!.toStringAsFixed(1)}' : 'Unrated'),
                      _buildSummaryCard('Category', place.category, isBlue: true),
                      _buildSummaryCard('Fee', place.price.replaceAll(' entrance', '')),
                    ],
                  ),
                ),
                
                // About this spot
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'About this spot',
                        style: TextStyle(
                          color: Colors.black,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        place.description,
                        style: const TextStyle(
                          color: Colors.grey,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                
                // Gallery
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20),
                  child: Text(
                    'Gallery',
                    style: TextStyle(
                      color: Colors.black,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 100,
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    scrollDirection: Axis.horizontal,
                    itemCount: place.galleryUrls.isNotEmpty ? place.galleryUrls.length : 3,
                    separatorBuilder: (_, _) => const SizedBox(width: 12),
                    itemBuilder: (context, index) {
                      String url = place.galleryUrls.isNotEmpty 
                          ? place.galleryUrls[index] 
                          : place.imageUrl;
                      return GestureDetector(
                        onTap: () {
                          final allUrls = place.galleryUrls.isNotEmpty
                              ? place.galleryUrls
                              : [place.imageUrl];
                          showDialog(
                            context: context,
                            builder: (_) => Dialog(
                              backgroundColor: Colors.black,
                              insetPadding: const EdgeInsets.all(12),
                              child: Stack(
                                alignment: Alignment.topRight,
                                children: [
                                  InteractiveViewer(
                                    minScale: 0.5,
                                    maxScale: 4,
                                    child: Center(
                                      child: DestinationPhoto(
                                        allUrls[index],
                                        fit: BoxFit.contain,
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    top: 8,
                                    right: 8,
                                    child: GestureDetector(
                                      onTap: () => Navigator.pop(context),
                                      child: Container(
                                        padding: const EdgeInsets.all(6),
                                        decoration: BoxDecoration(
                                          color: Colors.black.withValues(alpha: 0.6),
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(Icons.close, color: Colors.white, size: 22),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: DestinationPhoto(
                            url,
                            width: 100,
                            height: 100,
                            fit: BoxFit.cover,
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 20),
                
                // Expandable Sections
                Theme(
                  data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                  child: Column(
                    children: [
                      const ExpansionTile(
                        initiallyExpanded: true,
                        title: Text('Estimated Expenses', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.black)),
                        children: [
                          Padding(
                            padding: EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Text('Entrance: ₱150\nCottage: ₱500 - ₱1,500\nEnvironmental Fee: ₱50', style: TextStyle(color: Colors.grey)),
                            ),
                          ),
                        ],
                      ),
                      const ExpansionTile(
                        initiallyExpanded: true,
                        title: Text('Activities', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.black)),
                        children: [
                          Padding(
                            padding: EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Text('Snorkeling, Island Hopping, Kayaking', style: TextStyle(color: Colors.grey)),
                            ),
                          ),
                        ],
                      ),
                      ExpansionTile(
                        initiallyExpanded: true,
                        title: const Text('Owner Info', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.black)),
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Text('Managed by ${place.owner}', style: const TextStyle(color: Colors.grey)),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                
                // Reviews Section
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Reviews', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black)),
                          GestureDetector(
                            onTap: _showWriteReviewSheet,
                            child: const Text('Write Review ->', style: TextStyle(color: Colors.blue, fontWeight: FontWeight.bold)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          const Text('4.8', style: TextStyle(fontSize: 48, fontWeight: FontWeight.bold, color: Colors.black)),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              children: [
                                _buildRatingBar(1.0),
                                const SizedBox(height: 4),
                                _buildRatingBar(0.8),
                                const SizedBox(height: 4),
                                _buildRatingBar(0.4),
                              ],
                            ),
                          )
                        ],
                      ),
                      const SizedBox(height: 20),
                      _buildDummyReview('John Doe', '2 days ago', 'Amazing place! Highly recommend it.'),
                      const SizedBox(height: 12),
                      _buildDummyReview('Jane Smith', '1 week ago', 'The view was spectacular and very relaxing.'),
                    ],
                  ),
                ),
              ],
            ),
          ),
          
          // Bottom Navigation Bar
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              decoration: BoxDecoration(
                color: Colors.white,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.1),
                    blurRadius: 20,
                    offset: const Offset(0, -5),
                  )
                ],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: const [
                      Text('Starting from', style: TextStyle(color: Colors.grey, fontSize: 12)),
                      Text('₱150.00', style: TextStyle(color: Colors.blue, fontSize: 24, fontWeight: FontWeight.bold)),
                    ],
                  ),
                  ElevatedButton.icon(
                    onPressed: () {
                       Navigator.pop(context);
                       Navigator.of(context).pushReplacementNamed(
                         '/plan',
                         arguments: {'destination': place.name},
                       );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blue,
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    icon: const Icon(Icons.route, color: Colors.white),
                    label: const Text('Add to Plan', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                  )
                ],
              ),
            ),
          )
        ],
      ),
    );
  }
  
  Widget _buildSummaryCard(String label, String value, {bool isBlue = false}) {
    return Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 4),
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          children: [
            Text(
              label,
              style: const TextStyle(color: Colors.grey, fontSize: 12),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: TextStyle(
                color: isBlue ? Colors.blue : Colors.black,
                fontWeight: FontWeight.bold,
                fontSize: 14,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRatingBar(double fill) {
    return Container(
      height: 8,
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.grey.shade200,
        borderRadius: BorderRadius.circular(4),
      ),
      child: FractionallySizedBox(
        alignment: Alignment.centerLeft,
        widthFactor: fill,
        child: Container(
          decoration: BoxDecoration(
            color: Colors.amber,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
      ),
    );
  }

  void _showWriteReviewSheet() {
    int rating = 5;
    final controller = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 24,
                right: 24,
                top: 24,
                bottom: MediaQuery.of(context).viewInsets.bottom + 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Write a Review',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: Colors.black,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, color: Colors.black),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Text('Rate your experience', style: TextStyle(color: Colors.black)),
                  const SizedBox(height: 8),
                  Row(
                    children: List.generate(5, (index) {
                      return IconButton(
                        icon: Icon(
                          index < rating ? Icons.star_rounded : Icons.star_border_rounded,
                          color: Colors.amber,
                          size: 32,
                        ),
                        onPressed: () {
                          setSheetState(() => rating = index + 1);
                        },
                      );
                    }),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: controller,
                    maxLines: 4,
                    style: const TextStyle(color: Colors.black),
                    decoration: InputDecoration(
                      hintText: 'Share details of your own experience at this place',
                      hintStyle: TextStyle(color: Colors.grey.shade400),
                      filled: true,
                      fillColor: Colors.grey.shade100,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      onPressed: () {
                        // TODO: Save to DB in future
                        Navigator.pop(context);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Review submitted!')),
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _P.blue,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        'Submit Review',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildDummyReview(String name, String time, String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const CircleAvatar(
          backgroundColor: Colors.blue,
          child: Icon(Icons.person, color: Colors.white),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(name, style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.black)),
                  Text(time, style: const TextStyle(color: Colors.grey, fontSize: 12)),
                ],
              ),
              const SizedBox(height: 4),
              Text(text, style: const TextStyle(color: Colors.black87)),
              const SizedBox(height: 8),
              Row(
                children: const [
                  Icon(Icons.thumb_up_alt_outlined, size: 16, color: Colors.grey),
                  SizedBox(width: 4),
                  Text('12 helpful', style: TextStyle(color: Colors.grey, fontSize: 12)),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}


