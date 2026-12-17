import 'package:arena_app/services/room_notification_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 17, 12);

  test('room notification is available only in the 7-minute window', () {
    expect(
      isRoomNotificationWindow(now.add(const Duration(minutes: 7)), now),
      isTrue,
    );
    expect(
      isRoomNotificationWindow(
        now.add(const Duration(minutes: 7, seconds: 30)),
        now,
      ),
      isTrue,
    );
    expect(
      isRoomNotificationWindow(now.add(const Duration(minutes: 8)), now),
      isFalse,
    );
    expect(
      isRoomNotificationWindow(
        now.add(const Duration(minutes: 6, seconds: 59)),
        now,
      ),
      isFalse,
    );
  });

  test('countdown label includes minutes and seconds', () {
    expect(
      formatMatchCountdown(
        now.add(const Duration(minutes: 7, seconds: 9)),
        now,
      ),
      'Match live hone me 07:09',
    );
  });
}
