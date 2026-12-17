const { getFirestore, FieldValue } = require("firebase-admin/firestore");
const { getMessaging } = require("firebase-admin/messaging");
const { initializeApp } = require("firebase-admin/app");
const { logger } = require("firebase-functions");
const { onDocumentWritten } = require("firebase-functions/v2/firestore");

const {
  isRoomNotificationWindow,
  realPlayerUids,
} = require("./room_notification_helpers");

initializeApp();

const db = getFirestore();

exports.sendTournamentRoomNotification = onDocumentWritten(
  {
    document:
      "tournaments/{tournamentId}/room_notification_requests/{requestId}",
    region: "asia-south1",
  },
  async (event) => {
    const before = event.data?.before;
    const after = event.data?.after;
    if (!after?.exists) return;

    const request = after.data();
    if (request.status !== "pending") return;
    if (before?.exists && before.data().status !== "failed") return;

    const requestRef = after.ref;
    const claimedRequest = await db.runTransaction(async (transaction) => {
      const current = await transaction.get(requestRef);
      if (!current.exists || current.data().status !== "pending") return null;
      transaction.update(requestRef, {
        status: "sending",
        startedAt: FieldValue.serverTimestamp(),
        error: FieldValue.delete(),
      });
      return current.data();
    });
    if (!claimedRequest) return;

    try {
      const tournamentRef = db
        .collection("tournaments")
        .doc(event.params.tournamentId);
      const [requester, tournament, room] = await Promise.all([
        db.collection("users").doc(claimedRequest.requestedBy).get(),
        tournamentRef.get(),
        tournamentRef.collection("private").doc("room").get(),
      ]);

      if (requester.data()?.role !== "admin") {
        throw new Error("Requesting admin account could not be verified.");
      }
      if (!tournament.exists) {
        throw new Error("Tournament no longer exists.");
      }

      const tournamentData = tournament.data();
      const startAt = tournamentData.dateTime?.toDate?.();
      if (
        tournamentData.status !== "upcoming" ||
        !startAt ||
        !isRoomNotificationWindow(startAt.getTime(), Date.now())
      ) {
        throw new Error("The 7-minute notification window has passed.");
      }
      if (
        claimedRequest.scheduledFor?.toMillis?.() !== startAt.getTime()
      ) {
        throw new Error("The tournament start time changed.");
      }

      const roomData = room.data();
      const roomId = String(roomData?.roomId ?? "").trim();
      const roomPassword = String(roomData?.roomPassword ?? "").trim();
      if (
        roomId.length === 0 ||
        roomPassword.length === 0 ||
        roomId.length > 256 ||
        roomPassword.length > 256
      ) {
        throw new Error("Valid room ID and password are required.");
      }

      const playerUids = realPlayerUids(tournamentData.players);
      if (playerUids.length === 0) {
        throw new Error("No joined players were found.");
      }

      const tokenSnapshots = await Promise.all(
        playerUids.map((uid) =>
          db.collection("users").doc(uid).collection("fcm_tokens").get(),
        ),
      );
      const tokenEntries = tokenSnapshots.flatMap((snapshot) =>
        snapshot.docs.map((tokenDoc) => ({
          uid: tokenDoc.ref.parent.parent.id,
          token: tokenDoc.id,
          ref: tokenDoc.ref,
        })),
      );
      if (tokenEntries.length === 0) {
        throw new Error("No joined players have notifications enabled.");
      }

      const title = `${tournamentData.name || "Match"} room details`;
      const body = `Room ID: ${roomId} | Password: ${roomPassword}`;
      let sentCount = 0;
      let failedCount = 0;
      const sentPlayers = new Set();
      const invalidTokens = [];
      const messaging = getMessaging();

      for (let offset = 0; offset < tokenEntries.length; offset += 500) {
        const batch = tokenEntries.slice(offset, offset + 500);
        const result = await messaging.sendEachForMulticast({
          tokens: batch.map((entry) => entry.token),
          notification: { title, body },
          data: {
            type: "tournament_room_details",
            tournamentId: event.params.tournamentId,
            roomId,
            roomPassword,
          },
          android: { priority: "high" },
          apns: { payload: { aps: { sound: "default" } } },
        });

        result.responses.forEach((response, index) => {
          if (response.success) {
            sentCount += 1;
            sentPlayers.add(batch[index].uid);
            return;
          }
          failedCount += 1;
          const errorCode = response.error?.code;
          if (
            errorCode === "messaging/registration-token-not-registered" ||
            errorCode === "messaging/invalid-registration-token"
          ) {
            invalidTokens.push(batch[index].ref);
          }
        });
      }

      await Promise.all(invalidTokens.map((ref) => ref.delete()));
      if (sentCount === 0) {
        throw new Error("No player device accepted the notification.");
      }

      await requestRef.update({
        status: "sent",
        sentCount,
        sentPlayerCount: sentPlayers.size,
        failedCount,
        recipientCount: playerUids.length,
        completedAt: FieldValue.serverTimestamp(),
      });
    } catch (error) {
      const message =
        typeof error?.message === "string"
          ? error.message.slice(0, 240)
          : "Notification delivery failed.";
      logger.error("Tournament room notification failed", {
        tournamentId: event.params.tournamentId,
        requestId: event.params.requestId,
        error,
      });
      await requestRef.update({
        status: "failed",
        error: message,
        completedAt: FieldValue.serverTimestamp(),
      });
    }
  },
);
