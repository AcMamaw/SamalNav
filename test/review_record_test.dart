import 'package:flutter_test/flutter_test.dart';
import 'package:samal_nav/models/review_record.dart';

void main() {
  test(
    'parses historical helpfulness counts without inventing vote identity',
    () {
      final record = ReviewRecord.fromJson({
        'id': '30000000-0000-4000-8000-000000000001',
        'tourist_id': '10000000-0000-4000-8000-000000000001',
        'destination_id': '20000000-0000-4000-8000-000000000001',
        'stars': 4,
        'review_text': 'Good visit',
        'created_at': '2026-12-01T00:00:00Z',
        'helpful_yes': 12,
        'helpful_no': 3,
        'public_profiles': {'display_name': 'Visitor'},
      });

      expect(record.helpfulYes, 12);
      expect(record.helpfulNo, 3);
      expect(record.currentUserVote, isNull);
      expect(record.copyWith(currentUserVote: false).currentUserVote, isFalse);
    },
  );
}
