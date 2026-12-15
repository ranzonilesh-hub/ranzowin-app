import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arena_app/screens/tournament_ui.dart';

void main() {
  testWidgets('statusChip renders expected labels for all tournament states', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              statusChip('live'),
              statusChip('upcoming'),
              statusChip('completed'),
              statusChip('cancelled'),
              statusChip('legacy-unknown'),
            ],
          ),
        ),
      ),
    );

    expect(find.text('LIVE'), findsOneWidget);
    expect(find.text('UPCOMING'), findsNWidgets(2));
    expect(find.text('COMPLETED'), findsOneWidget);
    expect(find.text('CANCELLED'), findsOneWidget);
  });
}
