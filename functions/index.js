///**
// * Import function triggers from their respective submodules:
// *
// * const {onCall} = require("firebase-functions/v2/https");
// * const {onDocumentWritten} = require("firebase-functions/v2/firestore");
// *
// * See a full list of supported triggers at https://firebase.google.com/docs/functions
// */
//
//const {setGlobalOptions} = require("firebase-functions");
//const {onRequest} = require("firebase-functions/https");
//const logger = require("firebase-functions/logger");
//
//// For cost control, you can set the maximum number of containers that can be
//// running at the same time. This helps mitigate the impact of unexpected
//// traffic spikes by instead downgrading performance. This limit is a
//// per-function limit. You can override the limit for each function using the
//// `maxInstances` option in the function's options, e.g.
//// `onRequest({ maxInstances: 5 }, (req, res) => { ... })`.
//// NOTE: setGlobalOptions does not apply to functions using the v1 API. V1
//// functions should each use functions.runWith({ maxInstances: 10 }) instead.
//// In the v1 API, each function can only serve one request per container, so
//// this will be the maximum concurrent request count.
//setGlobalOptions({ maxInstances: 10 });
//
//// Create and deploy your first functions
//// https://firebase.google.com/docs/functions/get-started
//
//// exports.helloWorld = onRequest((request, response) => {
////   logger.info("Hello logs!", {structuredData: true});
////   response.send("Hello from Firebase!");
//// });


const functions = require('firebase-functions');
const admin = require('firebase-admin');
admin.initializeApp();

exports.sendAlertNotification = functions.firestore
    .document('alerts/{alertId}')
    .onCreate(async (snapshot, context) => {
        const alertData = snapshot.data();
        const alertType = alertData.type ? alertData.type.replace('_', ' ') : 'Emergency';
        const location = alertData.location || 'Unknown Location';

        const message = {
            notification: {
                title: `🚨 Smart Guardian: ${alertType}`,
                body: `An alert was triggered at ${location}. Check the dashboard now!`,
            },
            data: {
                click_action: 'FLUTTER_NOTIFICATION_CLICK',
                type: alertData.type,
                status: 'high_priority',
            },
            topic: 'security_alerts',
        };

        try {
            const response = await admin.messaging().send(message);
            console.log('Successfully sent notification:', response);
            return response;
        } catch (error) {
            console.error('Error sending notification:', error);
            return null;
        }
    });

// HTTPS Callable function for manual triggers from the app
exports.manualAlertTrigger = functions.https.onCall(async (data, context) => {
    // Check if user is authenticated
    if (!context.auth) {
        throw new functions.https.HttpsError('unauthenticated', 'The function must be called while authenticated.');
    }

    const alertType = data.type || 'Manual Alert';
    const timestamp = data.timestamp || new Date().toISOString();

    const message = {
        notification: {
            title: `⚠️ Manual Alert: ${alertType}`,
            body: `A manual alert was triggered by ${context.auth.token.email}`,
        },
        topic: 'security_alerts',
    };

    try {
        await admin.messaging().send(message);
        return { success: true, message: 'Notification sent successfully' };
    } catch (error) {
        throw new functions.https.HttpsError('internal', error.message);
    }
});
