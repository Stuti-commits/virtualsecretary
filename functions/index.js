const admin = require("firebase-admin");
const {setGlobalOptions} = require("firebase-functions/v2");
const {onDocumentCreated, onDocumentUpdated} =
  require("firebase-functions/v2/firestore");
const {logger} = require("firebase-functions");

admin.initializeApp();

// MUST match your Firestore database location
// (Firebase console -> Firestore -> Data -> top of page, or
//  `gcloud firestore databases list`).
// nam5 -> us-central1, eur3 -> europe-west1, asia-south1 -> asia-south1, ...
setGlobalOptions({region: "us-central1"});

// Mirror of lib/constants/firestore_paths.dart. Keep both in sync.
const COLLECTIONS = {
  users: "users",
  notifications: "notifications",
  parcels: "parcels",
  visitors: "visitors",
  maintenanceIssues: "maintenance_issues",
};

// Mirror of the status values in lib/models/*.dart
const PARCEL_STATUS = {expected: "expected", arrived: "arrived", collected: "collected"};
const VISITOR_STATUS = {approved: "approved", checkedIn: "checked_in", checkedOut: "checked_out"};

// Readable labels for values stored in snake_case / lowercase.
const PARCEL_TYPE_LABEL = {amazon: "Amazon", blinkit: "Blinkit", swiggy: "Swiggy", other: "Other"};
const humanize = (s = "") => s.replace(/_/g, " ");

async function sendToTopic(topic, notification, data = {}) {
  try {
    await admin.messaging().send({topic, notification, data});
    logger.info(`Sent "${notification.title}" to ${topic}`);
  } catch (error) {
    logger.error(`Failed to send topic notification to ${topic}`, error);
  }
}

// ─── In-app notifications (e.g. meeting notices) ──────────────────────────────
// The app writes one doc per resident at users/{uid}/notifications/{id},
// so push only to that user's topic (not role_resident, which would send
// every notice to every resident once per resident).
exports.sendResidentNotification = onDocumentCreated(
  `${COLLECTIONS.users}/{uid}/${COLLECTIONS.notifications}/{notificationId}`,
  async (event) => {
    const data = event.data?.data();
    if (!data) return;

    await sendToTopic(
      `user_${event.params.uid}`,
      {title: data.title || "Notification", body: data.body || ""},
      {type: data.type || "general"},
    );
  },
);

// ─── Parcels ──────────────────────────────────────────────────────────────────
exports.onParcelRegistered = onDocumentCreated(
  `${COLLECTIONS.parcels}/{parcelId}`,
  async (event) => {
    const data = event.data?.data();
    if (!data) return;

    const type = PARCEL_TYPE_LABEL[data.type] || data.type;
    await sendToTopic(
      "role_security",
      {
        title: "New parcel expected",
        body: `${data.residentName} from flat ${data.flatNumber} registered a ${type} delivery.`,
      },
      {
        type: "parcel_expected",
        parcelId: event.params.parcelId,
        residentUid: data.residentUid || "",
      },
    );
  },
);

exports.onParcelArrivalUpdated = onDocumentUpdated(
  `${COLLECTIONS.parcels}/{parcelId}`,
  async (event) => {
    const before = event.data?.before.data();
    const after = event.data?.after.data();
    if (!before || !after) return;
    if (before.status === after.status || after.status !== PARCEL_STATUS.arrived) return;

    const type = PARCEL_TYPE_LABEL[after.type] || after.type;
    await sendToTopic(
      `user_${after.residentUid}`,
      {
        title: "Parcel has arrived",
        body: `${type} delivery is waiting at ${after.deliveryToDoor ? "your door" : "the gate"}.`,
      },
      {
        type: "parcel_arrived",
        parcelId: event.params.parcelId,
      },
    );
  },
);

// ─── Visitors ─────────────────────────────────────────────────────────────────
exports.onVisitorApproved = onDocumentCreated(
  `${COLLECTIONS.visitors}/{visitorId}`,
  async (event) => {
    const data = event.data?.data();
    if (!data) return;

    // Cloud Functions run in UTC; format in IST explicitly.
    const when = data.expectedTime.toDate().toLocaleString("en-IN", {
      timeZone: "Asia/Kolkata",
      dateStyle: "medium",
      timeStyle: "short",
    });

    await sendToTopic(
      "role_security",
      {
        title: "Visitor pre-approved",
        body: `${data.name} is approved for flat ${data.flatNumber} at ${when}.`,
      },
      {
        type: "visitor_approved",
        visitorId: event.params.visitorId,
        residentUid: data.residentUid || "",
      },
    );
  },
);

exports.onVisitorEntryExit = onDocumentUpdated(
  `${COLLECTIONS.visitors}/{visitorId}`,
  async (event) => {
    const before = event.data?.before.data();
    const after = event.data?.after.data();
    if (!before || !after) return;
    if (before.status === after.status) return;

    const verb = {
      [VISITOR_STATUS.checkedIn]: "checked in",
      [VISITOR_STATUS.checkedOut]: "checked out",
    }[after.status];
    if (!verb) return;

    await sendToTopic(
      `user_${after.residentUid}`,
      {
        title: `Visitor ${verb}`,
        body: `${after.name} has ${verb}.`,
      },
      {
        type: "visitor_status",
        status: after.status,
        visitorId: event.params.visitorId,
      },
    );
  },
);

// ─── Maintenance ──────────────────────────────────────────────────────────────
exports.onMaintenanceFiled = onDocumentCreated(
  `${COLLECTIONS.maintenanceIssues}/{issueId}`,
  async (event) => {
    const data = event.data?.data();
    if (!data) return;

    await sendToTopic(
      "role_secretary",
      {
        title: "New maintenance issue",
        body: `${data.reportedByName} reported a ${humanize(data.category)} issue from flat ${data.flatNumber}.`,
      },
      {
        type: "maintenance_open",
        issueId: event.params.issueId,
      },
    );
  },
);

exports.onMaintenanceStatusChanged = onDocumentUpdated(
  `${COLLECTIONS.maintenanceIssues}/{issueId}`,
  async (event) => {
    const before = event.data?.before.data();
    const after = event.data?.after.data();
    if (!before || !after) return;
    if (before.status === after.status) return;

    await sendToTopic(
      `user_${after.reportedByUid}`,
      {
        title: "Maintenance status updated",
        body: `Your ${humanize(after.category)} issue is now ${humanize(after.status)}.`,
      },
      {
        type: "maintenance_status",
        status: after.status,
        issueId: event.params.issueId,
      },
    );
  },
);
