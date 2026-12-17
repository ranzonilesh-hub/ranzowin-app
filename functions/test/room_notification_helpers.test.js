const assert = require("node:assert/strict");
const test = require("node:test");

const {
  isRoomNotificationWindow,
  realPlayerUids,
} = require("../room_notification_helpers");

const minute = 60 * 1000;

test("notification is allowed from 7:00 up to, but not including, 8:00", () => {
  const now = 1_000_000;

  assert.equal(isRoomNotificationWindow(now + 7 * minute, now), true);
  assert.equal(isRoomNotificationWindow(now + 7.5 * minute, now), true);
  assert.equal(isRoomNotificationWindow(now + 8 * minute, now), false);
  assert.equal(isRoomNotificationWindow(now + 7 * minute - 1, now), false);
});

test("joined-player list excludes team placeholders and removes duplicates", () => {
  assert.deepEqual(
    realPlayerUids(["player-a", "player-a", "player-b_m1", "player-c_m3", null]),
    ["player-a"],
  );
});
