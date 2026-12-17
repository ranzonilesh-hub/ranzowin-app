import 'package:flutter_test/flutter_test.dart';

import 'package:arena_app/screens/mode_rules.dart';

void main() {
  test(
    'web-managed mode rules replace app-specific rules and keep common rules',
    () {
      final sections = ModeRules.fromAdminRule('FULL MAP', {
        'format': 'Updated format',
        'time': 'Updated timing',
        'room': 'Updated room instructions',
        'fairPlay': 'Updated fair-play rules',
      });

      expect(sections.take(4).map((section) => section.title), [
        'Match format',
        'Match timing',
        'Room and joining',
        'Fair play',
      ]);
      expect(sections.first.points, ['Updated format']);
      expect(sections.any((section) => section.title == 'Result'), isTrue);
      expect(
        sections.any((section) => section.title == 'Match eligibility'),
        isFalse,
      );
    },
  );

  test('missing web-managed rules fall back to existing mode rules', () {
    final sections = ModeRules.fromAdminRule('FULL MAP', null);

    expect(
      sections.any((section) => section.title == 'Match eligibility'),
      isTrue,
    );
    expect(sections.any((section) => section.title == 'Result'), isTrue);
  });
}
