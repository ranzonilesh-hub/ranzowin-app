const roomNotificationWindowStart = Duration(minutes: 7);
const roomNotificationWindowEnd = Duration(minutes: 8);

bool isRoomNotificationWindow(DateTime startAt, DateTime now) {
  final remaining = startAt.difference(now);
  return remaining >= roomNotificationWindowStart &&
      remaining < roomNotificationWindowEnd;
}

String formatMatchCountdown(DateTime startAt, DateTime now) {
  final remaining = startAt.difference(now);
  if (remaining.isNegative) return 'Match start time passed';

  final minutes = remaining.inMinutes.toString().padLeft(2, '0');
  final seconds = remaining.inSeconds.remainder(60).toString().padLeft(2, '0');
  return 'Match live hone me $minutes:$seconds';
}
