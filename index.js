const functions = require("firebase-functions");
const admin = require("firebase-admin");

admin.initializeApp();

exports.sendNotification = functions.https.onCall(async (data, context) => {
  const title = data && data.title ? data.title.trim() : "";
  const message = data && data.message ? data.message.trim() : "";
  const userId = data && data.userId ? data.userId : "";

  if (!title || !message) {
    throw new functions.https.HttpsError(
        "invalid-argument",
        "Both title and message are required.",
    );
  }

  const tokens = [];

  try {
    const usersRef = admin.firestore().collection("users");

    if (userId) {
      const userDoc = await usersRef.doc(userId).get();
      if (userDoc.exists) {
        const userData = userDoc.data();
        if (userData && userData.fcmToken) {
          tokens.push(userData.fcmToken);
        } else {
          console.warn("User " + userId + " not found or has no FCM token.");
        }
      } else {
        console.warn("User " + userId + " not found.");
      }
    } else {
      const snapshot = await usersRef.get();
      snapshot.forEach((doc) => {
        const userData = doc.data();
        if (userData && userData.fcmToken) {
          tokens.push(userData.fcmToken);
        }
      });
    }

    if (tokens.length === 0) {
      return {
        success: false,
        message: "No FCM tokens found for " +
        (userId ? "user " + userId : "any user") + ".",
      };
    }

    const messagePayload = {
      notification: {title: title, body: message},
      tokens: tokens,
    };

    const response = await admin.messaging().sendMulticast(messagePayload);

    const failedTokens = [];
    response.responses.forEach((resp, idx) => {
      if (!resp.success) {
        failedTokens.push(tokens[idx]);
      }
    });

    return {
      success: true,
      message: "Notification sent successfully.",
      successCount: response.successCount,
      failureCount: response.failureCount,
      failedTokens: failedTokens,
    };
  } catch (error) {
    console.error("Error sending notification:", error);
    throw new functions.https
        .HttpsError("internal", "Failed to send notification.");
  }
});
