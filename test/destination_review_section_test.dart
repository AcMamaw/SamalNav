import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samal_nav/models/review_record.dart';
import 'package:samal_nav/services/review_voting_service.dart';
import 'package:samal_nav/widgets/destination_review_section.dart';

void main() {
  testWidgets('sample review counts are displayed read-only', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: DestinationReviewSection(destinationName: 'Isla Reta Beach'),
        ),
      ),
    );

    expect(find.text('Maria Santos'), findsOneWidget);
    expect(find.text('Yes 32  No 2'), findsOneWidget);
    expect(find.byType(IconButton), findsNothing);
  });

  testWidgets('guest cannot vote and sees unchanged server counts', (
    tester,
  ) async {
    final gateway = _FakeReviewVotingGateway(isAuthenticated: false);
    await _showPersistedReview(tester, gateway);

    await tester.tap(find.text('Yes 4'));
    await tester.pump();

    expect(find.text('Sign in to vote on a review.'), findsOneWidget);
    expect(gateway.setCalls, 0);
    expect(find.text('Yes 4'), findsOneWidget);
  });

  testWidgets('yes/no changes and removal use authoritative returned counts', (
    tester,
  ) async {
    final gateway = _FakeReviewVotingGateway(isAuthenticated: true);
    await _showPersistedReview(tester, gateway);

    await tester.tap(find.text('Yes 4'));
    await tester.pumpAndSettle();
    expect(find.text('Yes 5'), findsOneWidget);
    expect(gateway.vote, isTrue);

    await tester.tap(find.text('No 2'));
    await tester.pumpAndSettle();
    expect(find.text('Yes 4'), findsOneWidget);
    expect(find.text('No 3'), findsOneWidget);
    expect(gateway.vote, isFalse);

    await tester.tap(find.text('No 3'));
    await tester.pumpAndSettle();
    expect(find.text('No 2'), findsOneWidget);
    expect(gateway.vote, isNull);
  });

  testWidgets('failed vote does not optimistically change counts', (
    tester,
  ) async {
    final gateway = _FakeReviewVotingGateway(isAuthenticated: true)
      ..failNextVote = true;
    await _showPersistedReview(tester, gateway);

    await tester.tap(find.text('Yes 4'));
    await tester.pumpAndSettle();

    expect(find.text('Yes 4'), findsOneWidget);
    expect(find.text('No 2'), findsOneWidget);
    expect(find.text('Exception: synthetic RPC failure'), findsOneWidget);
  });

  testWidgets('duplicate taps while a vote is pending submit only once', (
    tester,
  ) async {
    final gateway = _FakeReviewVotingGateway(isAuthenticated: true)
      ..holdNextVote = true;
    await _showPersistedReview(tester, gateway);

    await tester.tap(find.text('Yes 4'));
    await tester.pump();
    await tester.tap(find.text('Yes 4'), warnIfMissed: false);
    await tester.pump();

    expect(gateway.setCalls, 1);
    gateway.completePendingVote();
    await tester.pumpAndSettle();
    expect(find.text('Yes 5'), findsOneWidget);
  });
}

Future<void> _showPersistedReview(
  WidgetTester tester,
  ReviewVotingGateway gateway,
) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: DestinationReviewSection(
          destinationName: 'Test destination',
          destinationId: '20000000-0000-4000-8000-000000000001',
          votingGateway: gateway,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

class _FakeReviewVotingGateway implements ReviewVotingGateway {
  _FakeReviewVotingGateway({required this.isAuthenticated});

  static final _base = ReviewRecord(
    id: '30000000-0000-4000-8000-000000000001',
    touristId: '10000000-0000-4000-8000-000000000001',
    destinationId: '20000000-0000-4000-8000-000000000001',
    stars: 4,
    reviewText: 'Persisted review',
    createdAt: DateTime.utc(2026),
    helpfulYes: 4,
    helpfulNo: 2,
  );

  @override
  final bool isAuthenticated;
  bool? vote;
  int yes = 4;
  int no = 2;
  int setCalls = 0;
  bool failNextVote = false;
  bool holdNextVote = false;
  Completer<ReviewRecord>? _pendingCompleter;
  bool? _pendingVote;

  @override
  Future<List<ReviewRecord>> loadDestinationReviews(
    String destinationId,
  ) async => [_current];

  ReviewRecord get _current =>
      _base.copyWith(helpfulYes: yes, helpfulNo: no, currentUserVote: vote);

  @override
  Future<ReviewRecord> setVote(ReviewRecord review, bool isHelpful) async {
    setCalls++;
    if (failNextVote) {
      failNextVote = false;
      throw Exception('synthetic RPC failure');
    }
    if (holdNextVote) {
      holdNextVote = false;
      _pendingVote = isHelpful;
      _pendingCompleter = Completer<ReviewRecord>();
      return _pendingCompleter!.future;
    }
    return _applyVote(isHelpful);
  }

  ReviewRecord _applyVote(bool isHelpful) {
    if (vote == null) {
      if (isHelpful) {
        yes++;
      } else {
        no++;
      }
    } else if (vote != isHelpful) {
      if (isHelpful) {
        yes++;
        no--;
      } else {
        no++;
        yes--;
      }
    }
    vote = isHelpful;
    return _current;
  }

  void completePendingVote() {
    _pendingCompleter!.complete(_applyVote(_pendingVote!));
  }

  @override
  Future<ReviewRecord> removeVote(ReviewRecord review) async {
    if (vote == true) yes--;
    if (vote == false) no--;
    vote = null;
    return _current;
  }
}
