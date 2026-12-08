class ReviewRecord {
  final String id;
  final String touristId;
  final String destinationId;
  final String? establishmentId;
  final int stars;
  final String? reviewText;
  final DateTime createdAt;
  final String? touristName;
  final int helpfulYes;
  final int helpfulNo;
  final bool? currentUserVote;

  const ReviewRecord({
    required this.id,
    required this.touristId,
    required this.destinationId,
    this.establishmentId,
    required this.stars,
    this.reviewText,
    required this.createdAt,
    this.touristName,
    this.helpfulYes = 0,
    this.helpfulNo = 0,
    this.currentUserVote,
  });

  factory ReviewRecord.fromJson(Map<String, dynamic> json) {
    final profile =
        (json['public_profiles'] ?? json['profiles']) as Map<String, dynamic>?;
    return ReviewRecord(
      id: json['id'] as String,
      touristId: json['tourist_id'] as String,
      destinationId: json['destination_id'] as String,
      establishmentId: json['establishment_id'] as String?,
      stars: json['stars'] as int,
      reviewText: json['review_text'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
      touristName: profile?['display_name'] as String?,
      helpfulYes: (json['helpful_yes'] as num?)?.toInt() ?? 0,
      helpfulNo: (json['helpful_no'] as num?)?.toInt() ?? 0,
    );
  }

  ReviewRecord copyWith({
    int? helpfulYes,
    int? helpfulNo,
    bool? currentUserVote,
    bool clearCurrentUserVote = false,
  }) => ReviewRecord(
    id: id,
    touristId: touristId,
    destinationId: destinationId,
    establishmentId: establishmentId,
    stars: stars,
    reviewText: reviewText,
    createdAt: createdAt,
    touristName: touristName,
    helpfulYes: helpfulYes ?? this.helpfulYes,
    helpfulNo: helpfulNo ?? this.helpfulNo,
    currentUserVote: clearCurrentUserVote
        ? null
        : currentUserVote ?? this.currentUserVote,
  );
}
