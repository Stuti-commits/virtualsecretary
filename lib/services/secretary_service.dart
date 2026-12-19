import 'package:cloud_firestore/cloud_firestore.dart';
import '../constants/firestore_paths.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';
import 'package:intl/intl.dart';
import '../models/meeting_model.dart';
import '../models/fee_model.dart';

const int kDefaultFeeAmount = 2000; // INR

class SecretaryService {
  static final SecretaryService _i = SecretaryService._();
  factory SecretaryService() => _i;
  SecretaryService._();

  final _db   = FirebaseFirestore.instance;
  final _uuid = const Uuid();

  // ═══════════════════════════════════════════════════════════════════════════
  // MEETINGS
  // ═══════════════════════════════════════════════════════════════════════════

  Future<String> createMeeting({
    required String title,
    required List<String> agenda,
    required DateTime meetingDate,
    required String venue,
    required String createdByUid,
    required String createdByName,
  }) async {
    final id  = _uuid.v4();
    final now = DateTime.now();
    await _db.collection(Collections.meetingNotices).doc(id).set(MeetingModel(
      id:               id,
      title:            title,
      agenda:           agenda.where((a) => a.trim().isNotEmpty).toList(),
      meetingDate:      meetingDate,
      venue:            venue,
      createdByUid:     createdByUid,
      createdByName:    createdByName,
      createdAt:        now,
      notificationSent: false,
    ).toMap());
    await _notifyResidents(
      title: title,
      venue: venue,
      meetingDate: meetingDate,
    );
    return id;
  }
  Future<void> _notifyResidents({
    required String title,
    required String venue,
    required DateTime meetingDate,
  }) async {

    final users = await FirebaseFirestore.instance
        .collection(Collections.users)
        .where('role', isEqualTo: 'resident')
        .get();

    final body =
        '$title at $venue on ${DateFormat('dd MMM • hh:mm a').format(meetingDate)}';

    await _commitInChunks(users.docs, (batch, user) {
      final notificationRef = _db
          .collection(Collections.users)
          .doc(user.id)
          .collection(Collections.notifications)
          .doc();

      batch.set(notificationRef, {
        'title': 'New Community Meeting',
        'body': body,
        'createdAt': Timestamp.now(),
        'read': false,
        'type': 'meeting',
      });
    });
  }

  /// Firestore caps a batch at 500 writes. Splits [items] into batches of
  /// [kBatchChunkSize] and commits them one after another.
  /// [addToBatch] must add exactly ONE write per item.
  Future<void> _commitInChunks<T>(
    List<T> items,
    void Function(WriteBatch batch, T item) addToBatch,
  ) async {
    for (var start = 0; start < items.length; start += kBatchChunkSize) {
      final end = (start + kBatchChunkSize < items.length)
          ? start + kBatchChunkSize
          : items.length;
      final batch = _db.batch();
      for (final item in items.sublist(start, end)) {
        addToBatch(batch, item);
      }
      await batch.commit();
    }
  }
  Stream<List<MeetingModel>> streamMeetings() => _db
      .collection(Collections.meetingNotices)
      .orderBy('meetingDate', descending: true)
      .snapshots()
      .map((s) => s.docs.map(MeetingModel.fromDoc).toList());

  Stream<List<MeetingModel>> streamUpcomingMeetings() => _db
      .collection(Collections.meetingNotices)
      .where('meetingDate',
          isGreaterThanOrEqualTo: Timestamp.fromDate(DateTime.now()))
      .orderBy('meetingDate')
      .snapshots()
      .map((s) => s.docs.map(MeetingModel.fromDoc).toList());

  Future<void> deleteMeeting(String id) =>
      _db.collection(Collections.meetingNotices).doc(id).delete();

  // ═══════════════════════════════════════════════════════════════════════════
  // MAINTENANCE FEES
  // ═══════════════════════════════════════════════════════════════════════════

  static String periodKey(DateTime dt) =>
      '${dt.year}-${dt.month.toString().padLeft(2, '0')}';

  /// Seeds pending fee records for every resident for a given month.
  /// Only creates records that don't exist yet, so re-running it never
  /// resets a paid record back to pending.
  Future<void> seedFeeRecordsForPeriod({
    required String period,
    int amount = kDefaultFeeAmount,
  }) async {
    final residents = await _db
        .collection(Collections.users)
        .where('role', isEqualTo: 'resident')
        .get();

    final existing = await _db
        .collection(Collections.maintenanceFees)
        .where('period', isEqualTo: period)
        .get();
    final existingIds = existing.docs.map((d) => d.id).toSet();

    final now = DateTime.now();
    final newRecords = <FeeRecord>[];

    for (final doc in residents.docs) {
      final data  = doc.data();
      final flat  = (data['flatNumber'] as String?)?.isNotEmpty == true
          ? data['flatNumber'] as String
          : doc.id.substring(0, 6); // fallback if flatNumber not set
      final docId = '${period}_$flat';
      if (existingIds.contains(docId)) continue; // keep paid/pending as-is

      newRecords.add(FeeRecord(
        id:           docId,
        flatNumber:   flat,
        residentUid:  doc.id,
        residentName: data['displayName'] as String? ?? '',
        period:       period,
        amount:       amount,
        status:       FeeStatus.pending,
        createdAt:    now,
        updatedAt:    now,
      ));
    }

    await _commitInChunks(newRecords, (batch, record) {
      batch.set(
        _db.collection(Collections.maintenanceFees).doc(record.id),
        record.toMap(),
      );
    });
  }

  Future<void> markFeePaid(String docId, String secretaryUid) =>
      _db.collection(Collections.maintenanceFees).doc(docId).update({
        'status':      FeeStatus.paid.value,
        'paidAt':      FieldValue.serverTimestamp(),
        'markedByUid': secretaryUid,
        'updatedAt':   FieldValue.serverTimestamp(),
      });

  Future<void> markFeePending(String docId) =>
      _db.collection(Collections.maintenanceFees).doc(docId).update({
        'status':      FeeStatus.pending.value,
        'paidAt':      null,
        'markedByUid': null,
        'updatedAt':   FieldValue.serverTimestamp(),
      });

  Stream<List<FeeRecord>> streamFeesForPeriod(String period) => _db
      .collection(Collections.maintenanceFees)
      .where('period', isEqualTo: period)
      .orderBy('flatNumber')
      .snapshots()
      .map((s) => s.docs.map(FeeRecord.fromDoc).toList());

  Stream<List<FeeRecord>> streamMyFees(String residentUid) => _db
      .collection(Collections.maintenanceFees)
      .where('residentUid', isEqualTo: residentUid)
      .orderBy('period', descending: true)
      .snapshots()
      .map((s) => s.docs.map(FeeRecord.fromDoc).toList());

  /// Writes a log entry; your Cloud Function picks this up and sends FCM
  /// to all pending residents for the period.
  Future<void> sendFeeReminders(String period) async {
    debugPrint('[SecretaryService] sendFeeReminders → $period');
    await _db.collection(Collections.feeReminderLogs).add({
      'period':    period,
      'sentAt':    FieldValue.serverTimestamp(),
      'processed': false,
    });
  }
}
