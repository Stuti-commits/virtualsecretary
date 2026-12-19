/// Single source of truth for Firestore collection names.
///

class Collections {
  Collections._();

  static const users             = 'users';
  static const notifications     = 'notifications'; // sub-collection: users/{uid}/notifications
  static const parcels           = 'parcels';
  static const visitors          = 'visitors';
  static const maintenanceIssues = 'maintenance_issues';
  static const meetingNotices    = 'meeting_notices';
  static const maintenanceFees   = 'maintenance_fees';
  static const feeReminderLogs   = 'fee_reminder_logs';
}

/// Firestore allows max 500 writes per batch. Staying below it.
const int kBatchChunkSize = 450;
