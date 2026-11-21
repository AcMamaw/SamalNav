import 'package:flutter/material.dart';

class DestinationRecord {
  final String id;
  final String name;
  final String location;
  final double lat;
  final double lng;
  final String category;
  final double rating;
  final String status;
  final bool isVerified;
  final String? description;
  final double entranceFee;
  final int averageStayMinutes;
  final String? imageUrl;
  final List<String> imageUrls;
  final String? ownerName;
  final Map<String, String>? operatingHours;
  final List<String> _explicitGalleryUrls;

  const DestinationRecord({
    required this.id,
    required this.name,
    required this.location,
    required this.lat,
    required this.lng,
    required this.category,
    required this.rating,
    required this.status,
    required this.isVerified,
    this.description,
    this.entranceFee = 0,
    this.averageStayMinutes = 60,
    this.imageUrl,
    this.imageUrls = const [],
    List<String>? explicitGalleryUrls,
    this.ownerName,
    this.operatingHours,
  }) : _explicitGalleryUrls = explicitGalleryUrls ?? const [];

  bool get isActive => status == 'active';
  bool get isMaintenance => status == 'maintenance';

  /// Visit hours for the MOGA planner (converts minutes → hours)
  double get visitHours => averageStayMinutes / 60.0;

  /// Formatted entrance fee string (e.g. "₱150 entrance" or "Free")
  String get formattedPrice {
    if (entranceFee <= 0) return 'Free';
    return '₱${entranceFee.toStringAsFixed(0)} entrance';
  }

  /// Primary image URL with fallback
  String get primaryImageUrl {
    if (imageUrl != null && imageUrl!.isNotEmpty) return imageUrl!;
    if (imageUrls.isNotEmpty) return imageUrls.first;
    // Check specific photo by destination name first
    final specific = _fallbackImageForName(name);
    if (specific != null && specific.isNotEmpty) return specific;
    // Fallback placeholder by category
    return _fallbackImageForCategory(category);
  }

  /// Gallery URLs
  List<String> get galleryUrls {
    if (_explicitGalleryUrls.isNotEmpty) return _explicitGalleryUrls;
    if (imageUrls.length <= 1) return [];
    return imageUrls.sublist(1);
  }

  /// Category icon
  IconData get categoryIcon {
    switch (category) {
      case 'Beach':
        return Icons.beach_access_rounded;
      case 'Falls':
        return Icons.water_drop_rounded;
      case 'Mountain':
        return Icons.landscape_rounded;
      case 'Resort':
        return Icons.villa_rounded;
      case 'Island':
        return Icons.sailing_rounded;
      case 'Historical':
        return Icons.account_balance_rounded;
      case 'Hotel':
        return Icons.hotel_rounded;
      case 'Dive Site':
        return Icons.scuba_diving_rounded;
      case 'Forest':
        return Icons.park_rounded;
      default:
        return Icons.place_rounded;
    }
  }

  factory DestinationRecord.fromJson(Map<String, dynamic> json) {
    final status = json['status'] as String? ??
        ((json['is_active'] as bool? ?? true) ? 'active' : 'inactive');

    // Parse image_urls from Postgres TEXT[] or JSON array
    List<String> parsedImageUrls = [];
    final rawUrls = json['image_urls'] ?? json['gallery_urls'];
    if (rawUrls is List) {
      parsedImageUrls = rawUrls.map((e) => e.toString()).toList();
    }

    // Parse destination_gallery join
    List<String> explicitGallery = [];
    final galleryData = json['destination_gallery'];
    if (galleryData is List) {
      explicitGallery = galleryData
          .map((e) => e['image_url']?.toString())
          .where((e) => e != null)
          .cast<String>()
          .toList();
    }

    // Parse operating_hours from JSONB
    Map<String, String>? parsedHours;
    final rawHours = json['operating_hours'];
    if (rawHours is Map) {
      parsedHours = rawHours.map((k, v) => MapEntry(k.toString(), v.toString()));
    }

    double parseDouble(dynamic val, double fallback) {
      if (val == null) return fallback;
      if (val is num) return val.toDouble();
      return double.tryParse(val.toString()) ?? fallback;
    }

    int parseInt(dynamic val, int fallback) {
      if (val == null) return fallback;
      if (val is int) return val;
      if (val is num) return val.toInt();
      return int.tryParse(val.toString()) ?? fallback;
    }

    return DestinationRecord(
      id: json['id']?.toString() ?? '',
      name: json['name'] as String? ?? 'Unnamed Spot',
      location: json['location'] as String? ?? 'Samal Island',
      lat: parseDouble(json['lat'] ?? json['latitude'], 7.085),
      lng: parseDouble(json['lng'] ?? json['longitude'], 125.730),
      category: json['category'] as String? ?? 'Resort',
      rating: parseDouble(json['rating_average'] ?? json['rating'], 4.5),
      status: status,
      isVerified: json['is_verified'] as bool? ?? false,
      description: json['description'] as String?,
      entranceFee: parseDouble(json['entrance_fee'], 0),
      averageStayMinutes: parseInt(json['average_stay_minutes'], 60),
      imageUrl: json['image_url'] as String?,
      imageUrls: parsedImageUrls,
      explicitGalleryUrls: explicitGallery,
      ownerName: json['owner_name'] as String?,
      operatingHours: parsedHours,
    );
  }

  static String? _fallbackImageForName(String destinationName) {
    final lower = destinationName.toLowerCase();
    if (lower.contains('kaputian beach')) {
      return 'https://upload.wikimedia.org/wikipedia/commons/9/91/Kaputian_Beach_001.jpg';
    } else if (lower.contains('isla reta')) {
      return 'https://upload.wikimedia.org/wikipedia/commons/8/8d/Samal_Island.JPG';
    } else if (lower.contains('canibad')) {
      return 'https://upload.wikimedia.org/wikipedia/commons/f/fe/Travel_to_Samal_Island_Philippines.jpg';
    } else if (lower.contains('paradise island')) {
      return 'https://upload.wikimedia.org/wikipedia/commons/5/52/Paradise_Island_Beach.jpg';
    } else if (lower.contains('babu santa')) {
      return 'https://upload.wikimedia.org/wikipedia/commons/2/2e/Samal_beach_1.jpg';
    } else if (lower.contains('pearl farm')) {
      return 'https://upload.wikimedia.org/wikipedia/commons/f/f6/Pearl_Farm_at_Samal_Island%2C_Davao.jpg';
    } else if (lower.contains('secdea')) {
      return 'https://dynamic-media-cdn.tripadvisor.com/media/photo-o/11/84/7b/82/secdea-beach-resort.jpg?h=500&s=1&w=900';
    } else if (lower.contains('cavanico')) {
      return 'https://dynamic-media-cdn.tripadvisor.com/media/photo-o/0e/96/eb/af/cavanico-il-ma-re-beach.jpg?h=500&s=1&w=900';
    } else if (lower.contains('hagimit')) {
      return 'https://upload.wikimedia.org/wikipedia/commons/a/a2/Hagimit_Falls_001.jpg';
    } else if (lower.contains('tagbaobo')) {
      return 'https://jedblinque15.wordpress.com/wp-content/uploads/2015/09/img_3743.jpg';
    } else if (lower.contains('puting bato')) {
      return 'https://upload.wikimedia.org/wikipedia/commons/b/b9/Puting_Bato.jpg';
    } else if (lower.contains('monfort')) {
      return 'https://upload.wikimedia.org/wikipedia/commons/1/1c/Monfort_Bat_Cave_Number_One_001.jpg';
    } else if (lower.contains('punta del sol')) {
      return 'https://upload.wikimedia.org/wikipedia/commons/8/82/Punta_Del_Sol_Beach_Resort_Cottage_-_panoramio.jpg';
    } else if (lower.contains('leticia')) {
      return 'https://davaoportal.com/wp-content/uploads/2013/11/Leticia-by-the-sea-318x500.jpg';
    } else if (lower.contains('hof gorei')) {
      return 'https://samalguide.com/wp-content/uploads/2021/03/Hof-Gorei4-1.jpeg';
    } else if (lower.contains('camp holiday')) {
      return 'https://davaoportal.com/wp-content/uploads/2021/03/759803-500x399.jpg';
    } else if (lower.contains('kaputian seafront')) {
      return 'https://mediaim.expedia.com/destination/2/90b1faadea60f2b839868eef5922910a.jpg';
    } else if (lower.contains('coral garden')) {
      return 'https://images.unsplash.com/photo-1546026423-cc4642628d2b?auto=format&fit=crop&w=600&q=80';
    } else if (lower.contains('talikud') || lower.contains('talicud')) {
      return 'https://ik.imagekit.io/tvlk/xpe-asset/AyJ40ZAo1DOyPyKLZ9c3RGQHTP2oT4ZXW+QmPVVkFQiXFSv42UaHGzSmaSzQ8DO5QIbWPZuF+VkYVRk6gh-Vg4ECbfuQRQ4pHjWJ5Rmbtkk=/2000297407829/Talicud-Island-Hopping---1-Day-Tour-c36915d0-9bbf-4f74-8810-a97e53ed0b93.jpeg?tr=q-60,c-at_max,w-740,h-500&_src=imagekit';
    } else if (lower.contains('vanishing island')) {
      return 'https://blogger.googleusercontent.com/img/b/R29vZ2xl/AVvXsEjMjE1W_4BUks0wWQTiH3rdutZk_Kir-NJBwtcDZs5zaVW54KlsP7szQrHOcV1A9mXP8goWdHor7Txe19bmpZj7UwIUMjznw05LHJjoYcupY8Ni5n2ZrpzuQrIfaLiRIcecWOcuDZfZEtU/s1600/vanishing2.jpg';
    }
    return null;
  }

  static String _fallbackImageForCategory(String category) {
    switch (category) {
      case 'Beach':
        return 'https://images.unsplash.com/photo-1507525428034-b723cf961d3e?auto=format&fit=crop&w=500&q=80';
      case 'Falls':
        return 'https://images.unsplash.com/photo-1470071459604-3b5ec3a7fe05?auto=format&fit=crop&w=500&q=80';
      case 'Mountain':
        return 'https://images.unsplash.com/photo-1454496522488-7a8e488e8606?auto=format&fit=crop&w=500&q=80';
      case 'Resort':
        return 'https://images.unsplash.com/photo-1544735716-392fe2489ffa?auto=format&fit=crop&w=500&q=80';
      case 'Island':
        return 'https://images.unsplash.com/photo-1505118380757-91f5f5632de0?auto=format&fit=crop&w=500&q=80';
      case 'Historical':
        return 'https://images.unsplash.com/photo-1507163546605-a84d8ff1a3bb?auto=format&fit=crop&w=500&q=80';
      case 'Hotel':
        return 'https://images.unsplash.com/photo-1566073771259-6a8506099945?auto=format&fit=crop&w=500&q=80';
      default:
        return 'https://images.unsplash.com/photo-1506929562872-bb421503ef21?auto=format&fit=crop&w=500&q=80';
    }
  }
}
