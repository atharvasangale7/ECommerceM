const functions = require("firebase-functions");
const admin = require("firebase-admin");
const twilio = require("twilio");

admin.initializeApp();

const TWILIO_SID = functions.config().twilio && functions.config().twilio.sid;
const TWILIO_TOKEN = functions.config()
    .twilio && functions.config().twilio.token;
const TWILIO_NUMBER = functions.config()
    .twilio && functions.config().twilio.number;

const client = twilio(TWILIO_SID, TWILIO_TOKEN);

exports.sendNotification = functions.https.onCall(async (data, context) => {
  const type = data && data.type ? data.type : ""; // "otp" or "notification"
  const title = data && data.title ? data.title.trim() : "";
  const message = data && data.message ? data.message.trim() : "";
  const userId = data && data.userId ? data.userId : "";
  const orderId = data && data.orderId ? data.orderId : "";

  if (!title || !message) {
    throw new functions.https.HttpsError(
        "invalid-argument",
        "Both title and message are required.",
    );
  }

  let fcmSent = false;
  let smsSent = false;
  let otp = null;

  try {
    // ---------- OTP flow ----------
    if (type === "otp") {
      if (!orderId) {
        throw new functions.https.HttpsError(
            "invalid-argument",
            "orderId is required for OTP.",
        );
      }

      const orderDoc = await admin.firestore()
          .collection("orders").doc(orderId).get();
      if (!orderDoc.exists) {
        throw new functions.https.HttpsError("not-found", "Order not found.");
      }

      const orderData = orderDoc.data();
      const userPhone = orderData && orderData.phone ? orderData.phone : "";

      // Generate OTP
      otp = Math.floor(1000 + Math.random() * 9000).toString();

      // Save OTP in Firestore
      await admin.firestore().collection("orders").doc(orderId).update({
        deliveryOtp: otp,
        deliveryOtpTimestamp: admin.firestore.FieldValue.serverTimestamp(),
      });

      // Send SMS via Twilio
      if (userPhone) {
        await client.messages.create({
          body: title + ": " + message + " OTP: " + otp,
          from: TWILIO_NUMBER,
          to: userPhone.indexOf("+") === 0 ? userPhone : "+91" + userPhone,
        });
        smsSent = true;
      }
    }

    // ---------- FCM Notification ----------
    const tokens = [];
    const usersRef = admin.firestore().collection("users");

    if (userId) {
      const userDoc = await usersRef.doc(userId).get();
      if (userDoc.exists) {
        const userData = userDoc.data();
        if (userData && userData.fcmToken) {
          tokens.push(userData.fcmToken);
        }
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

    if (tokens.length > 0) {
      const payload = {
        notification: {
          title: title,
          body: type === "otp" ? message + " OTP: " + otp : message,
        },
        tokens: tokens,
      };

      await admin.messaging().sendMulticast(payload);
      fcmSent = true;
    }

    return {
      success: true,
      otp: otp,
      fcmSent: fcmSent,
      smsSent: smsSent,
    };
  } catch (error) {
    console.error("Error in sendNotification:", error);
    throw new functions.https.HttpsError(
        "internal",
        "Failed to send notification or OTP.",
    );
  }
});
