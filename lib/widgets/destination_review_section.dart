import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/review.dart';
import '../models/review_record.dart';
import '../services/review_voting_service.dart';

/// Shows persisted destination reviews when a database destination ID exists.
/// Bundled examples remain read-only historical/sample content.
class DestinationReviewSection extends StatefulWidget {
  const DestinationReviewSection({
    super.key,
    required this.destinationName,
    this.destinationId,
    this.votingGateway,
  });

  final String destinationName;
  final String? destinationId;
  final ReviewVotingGateway? votingGateway;

  @override
  State<DestinationReviewSection> createState() =>
      _DestinationReviewSectionState();
}

class _DestinationReviewSectionState extends State<DestinationReviewSection> {
  Future<List<ReviewRecord>>? _reviewsFuture;
  ReviewVotingGateway? _votingGateway;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant DestinationReviewSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.destinationId != widget.destinationId) _load();
  }

  void _load() {
    if (!_isUuid(widget.destinationId)) {
      _reviewsFuture = null;
      return;
    }
    try {
      _votingGateway =
          widget.votingGateway ?? ReviewVotingService(Supabase.instance.client);
      _reviewsFuture = _votingGateway!.loadDestinationReviews(
        widget.destinationId!,
      );
    } catch (error) {
      _reviewsFuture = Future.error(error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final future = _reviewsFuture;
    if (future == null) return _sampleReviews();
    return FutureBuilder<List<ReviewRecord>>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return const Text('Reviews could not be loaded. Please try again.');
        }
        final rows = snapshot.data ?? const <ReviewRecord>[];
        if (rows.isEmpty) {
          return const Text('No published reviews yet.');
        }
        return Column(
          children: rows
              .map(
                (review) => _PersistedReviewCard(
                  key: ValueKey(review.id),
                  review: review,
                  votingGateway: _votingGateway!,
                ),
              )
              .toList(),
        );
      },
    );
  }

  Widget _sampleReviews() {
    final rows = globalReviews[widget.destinationName] ?? const <Review>[];
    if (rows.isEmpty) return const SizedBox.shrink();
    return Column(
      children: rows
          .map(
            (review) => ListTile(
              title: Text(review.authorName),
              subtitle: Text(review.comment),
              trailing: Text(
                'Yes ${review.helpfulYes}  No ${review.helpfulNo}',
              ),
            ),
          )
          .toList(),
    );
  }
}

class _PersistedReviewCard extends StatefulWidget {
  const _PersistedReviewCard({
    super.key,
    required this.review,
    required this.votingGateway,
  });

  final ReviewRecord review;
  final ReviewVotingGateway votingGateway;

  @override
  State<_PersistedReviewCard> createState() => _PersistedReviewCardState();
}

class _PersistedReviewCardState extends State<_PersistedReviewCard> {
  late ReviewRecord _review = widget.review;
  bool _saving = false;
  String? _error;

  Future<void> _vote(bool isHelpful) async {
    if (_saving) return;
    final gateway = widget.votingGateway;
    if (!gateway.isAuthenticated) {
      setState(() => _error = 'Sign in to vote on a review.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final updated = _review.currentUserVote == isHelpful
          ? await gateway.removeVote(_review)
          : await gateway.setVote(_review, isHelpful);
      if (mounted) setState(() => _review = updated);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.review.touristName ?? 'Visitor'),
          Text('★' * _review.stars),
          if (_review.reviewText?.isNotEmpty == true)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(_review.reviewText!),
            ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton.icon(
                onPressed: _saving ? null : () => _vote(true),
                icon: Icon(
                  _review.currentUserVote == true
                      ? Icons.thumb_up
                      : Icons.thumb_up_outlined,
                ),
                label: Text('Yes ${_review.helpfulYes}'),
              ),
              TextButton.icon(
                onPressed: _saving ? null : () => _vote(false),
                icon: Icon(
                  _review.currentUserVote == false
                      ? Icons.thumb_down
                      : Icons.thumb_down_outlined,
                ),
                label: Text('No ${_review.helpfulNo}'),
              ),
              if (_saving)
                const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
          if (_error != null)
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
    ),
  );
}

bool _isUuid(String? value) =>
    value != null &&
    RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-8][0-9a-fA-F]{3}-[89abAB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}$',
    ).hasMatch(value);
