import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samal_nav/widgets/destination_photo.dart';

void main() {
  testWidgets('missing or invalid photo URL renders a bounded placeholder', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Column(
          children: [
            DestinationPhoto(null, width: 120, height: 80),
            DestinationPhoto('javascript:alert(1)', width: 120, height: 80),
          ],
        ),
      ),
    );

    expect(find.byType(DestinationPhoto), findsNWidgets(2));
    expect(find.byType(Image), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
