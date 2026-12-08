import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/review_record.dart';

abstract interface class ReviewVotingGateway {
  bool get isAuthenticated;

  Future<List<ReviewRecord>> loadDestinationReviews(String destinationId);

  Future<ReviewRecord> setVote(ReviewRecord review, bool isHelpful);

  Future<ReviewRecord> removeVote(ReviewRecord review);
}

/// Client for the authenticated, request-bound SEC-D07 voting contract.
/// Historical review counters are retained and combined with new vote totals.
class ReviewVotingService implements ReviewVotingGateway {
  ReviewVotingService(this._client);

  final SupabaseClient _client;

  @override
  bool get isAuthenticated => _client.auth.currentUser != null;

  @override
  Future<List<ReviewRecord>> loadDestinationReviews(
    String destinationId,
  ) async {
    final rows = await _client
        .from('reviews')
        .select(
          'id,tourist_id,destination_id,establishment_id,stars,review_text,created_at,helpful_yes,helpful_no,public_profiles(display_name)',
        )
        .eq('destination_id', destinationId)
        .eq('publication_state', 'published')
        .order('created_at', ascending: false);

    final reviews = (rows as List)
        .map((row) => ReviewRecord.fromJson(row as Map<String, dynamic>))
        .toList();
    if (reviews.isEmpty) return reviews;

    final ids = reviews.map((review) => review.id).toList();
    final totals = await _client
        .from('public_review_vote_totals')
        .select('review_id,helpful_yes,helpful_no')
        .inFilter('review_id', ids);
    final totalByReview = <String, Map<String, dynamic>>{
      for (final row in totals as List)
        (row['review_id'] as String): row as Map<String, dynamic>,
    };

    final currentVotes = <String, bool>{};
    if (_client.auth.currentUser != null) {
      final votes = await _client.rpc(
        'get_my_review_vote_states',
        params: {'p_review_ids': ids},
      );
      for (final row in votes as List) {
        currentVotes[row['review_id'] as String] = row['is_helpful'] as bool;
      }
    }

    return reviews.map((review) {
      final totals = totalByReview[review.id];
      return review.copyWith(
        helpfulYes: review.helpfulYes + ((totals?['helpful_yes'] as int?) ?? 0),
        helpfulNo: review.helpfulNo + ((totals?['helpful_no'] as int?) ?? 0),
        currentUserVote: currentVotes[review.id],
      );
    }).toList();
  }

  @override
  Future<ReviewRecord> setVote(ReviewRecord review, bool isHelpful) async {
    if (_client.auth.currentUser == null) {
      throw const ReviewVotingException('Sign in to vote on a review.');
    }
    await _client.rpc(
      'set_review_vote',
      params: {'p_review_id': review.id, 'p_is_helpful': isHelpful},
    );
    return _loadOne(review.id);
  }

  @override
  Future<ReviewRecord> removeVote(ReviewRecord review) async {
    if (_client.auth.currentUser == null) {
      throw const ReviewVotingException('Sign in to manage your review vote.');
    }
    await _client.rpc('remove_review_vote', params: {'p_review_id': review.id});
    return _loadOne(review.id);
  }

  Future<ReviewRecord> _loadOne(String reviewId) async {
    final rows = await _client
        .from('reviews')
        .select(
          'id,tourist_id,destination_id,establishment_id,stars,review_text,created_at,helpful_yes,helpful_no,public_profiles(display_name)',
        )
        .eq('id', reviewId)
        .eq('publication_state', 'published')
        .limit(1);
    final row = (rows as List).cast<Map<String, dynamic>>().firstOrNull;
    if (row == null) {
      throw const ReviewVotingException(
        'This published review is unavailable.',
      );
    }
    final result = ReviewRecord.fromJson(row);
    final refreshed = await loadDestinationReviews(result.destinationId);
    return refreshed.firstWhere((review) => review.id == reviewId);
  }
}

class ReviewVotingException implements Exception {
  const ReviewVotingException(this.message);

  final String message;

  @override
  String toString() => message;
}
