import 'package:flutter_test/flutter_test.dart';
import 'package:samal_nav/models/payment_record.dart';
import 'package:samal_nav/models/reservation_record.dart';
import 'package:samal_nav/models/review_record.dart';

void main() {
  group('public_profiles display-name projection', () {
    test('reservation records read the projected tourist name', () {
      final record = ReservationRecord.fromJson({
        'id': 'reservation-1',
        'establishment_id': 'establishment-1',
        'tourist_id': 'tourist-1',
        'pax_count': 2,
        'reservation_status': 'confirmed',
        'eta': '2026-12-07T10:00:00Z',
        'created_at': '2026-12-01T10:00:00Z',
        'public_profiles': {'display_name': 'Tourist One'},
      });

      expect(record.touristName, 'Tourist One');
    });

    test('payment records read the projected tourist name', () {
      final record = PaymentRecord.fromJson({
        'id': 'payment-1',
        'establishment_id': 'establishment-1',
        'tourist_id': 'tourist-1',
        'amount': 125.0,
        'status': 'paid',
        'created_at': '2026-12-01T10:00:00Z',
        'public_profiles': {'display_name': 'Tourist One'},
      });

      expect(record.touristName, 'Tourist One');
    });

    test('review records read the projected tourist name', () {
      final record = ReviewRecord.fromJson({
        'id': 'review-1',
        'tourist_id': 'tourist-1',
        'destination_id': 'destination-1',
        'stars': 5,
        'created_at': '2026-12-01T10:00:00Z',
        'public_profiles': {'display_name': 'Tourist One'},
      });

      expect(record.touristName, 'Tourist One');
    });

    test('legacy profile embed remains a read compatibility fallback', () {
      final record = ReviewRecord.fromJson({
        'id': 'review-2',
        'tourist_id': 'tourist-1',
        'destination_id': 'destination-1',
        'stars': 4,
        'created_at': '2026-12-01T10:00:00Z',
        'profiles': {'display_name': 'Legacy Tourist'},
      });

      expect(record.touristName, 'Legacy Tourist');
    });
  });
}
