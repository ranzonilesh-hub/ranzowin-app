const ROOM_NOTIFICATION_WINDOW_START_MS = 7 * 60 * 1000;
const ROOM_NOTIFICATION_WINDOW_END_MS = 8 * 60 * 1000;

function isRoomNotificationWindow(startAtMs, nowMs) {
  const remaining = startAtMs - nowMs;
  return (
    remaining >= ROOM_NOTIFICATION_WINDOW_START_MS &&
    remaining < ROOM_NOTIFICATION_WINDOW_END_MS
  );
}

function realPlayerUids(players) {
  if (!Array.isArray(players)) return [];
  return [
    ...new Set(
      players
        .filter((uid) => typeof uid === "string")
        .map((uid) => uid.trim())
        .filter((uid) => uid.length > 0 && !/_m[1-3]$/.test(uid)),
    ),
  ];
}

module.exports = { isRoomNotificationWindow, realPlayerUids };
