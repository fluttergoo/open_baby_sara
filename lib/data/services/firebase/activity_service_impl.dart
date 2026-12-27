import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:open_baby_sara/data/models/activity_model.dart';
import 'package:open_baby_sara/data/services/firebase/activity_service.dart';

/// Talks to Firestore. Every method lets errors through on purpose: the
/// repository only marks a record as synced when the call really succeeded.
class ActivityServiceImpl extends ActivityService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  /// Firestore writes wait forever while offline; give up and retry later.
  static const _timeout = Duration(seconds: 15);

  CollectionReference<Map<String, dynamic>> _activities(String babyID) =>
      _firestore.collection('babies').doc(babyID).collection('activities');

  CollectionReference<Map<String, dynamic>> _deletions(String babyID) =>
      _firestore.collection('babies').doc(babyID).collection('deletions');

  @override
  Future<void> uploadActivity(ActivityModel activityModel) {
    return _activities(activityModel.babyID)
        .doc(activityModel.activityID)
        .set({
          ...activityModel.toFirestore(),
          // Server time, so other devices find records that were created
          // offline hours ago, whatever this phone's clock says.
          'updatedAt': FieldValue.serverTimestamp(),
        })
        .timeout(_timeout);
  }

  @override
  Future<ActivityModel?> getActivity(String babyID, String activityID) async {
    final doc = await _activities(babyID).doc(activityID).get();
    if (!doc.exists) return null;
    return ActivityModel.fromFirestore(doc.data()!);
  }

  @override
  Future<void> deleteActivityFromFirebase(String babyID, String activityID) {
    final batch =
        _firestore.batch()
          ..delete(_activities(babyID).doc(activityID))
          ..set(_deletions(babyID).doc(activityID), {
            'deletedAt': FieldValue.serverTimestamp(),
          });
    return batch.commit().timeout(_timeout);
  }

  @override
  Future<Map<String, DateTime>> fetchDeletionsSince(
    String babyID,
    DateTime since,
  ) async {
    try {
      final snapshot = await _deletions(babyID)
          .where('deletedAt', isGreaterThan: Timestamp.fromDate(since))
          .get(const GetOptions(source: Source.server))
          .timeout(_timeout);
      return {
        for (final d in snapshot.docs)
          d.id: (d.data()['deletedAt'] as Timestamp).toDate(),
      };
    } on FirebaseException catch (e) {
      // Security rules older than this app: the records themselves still sync.
      if (e.code == 'permission-denied') return {};
      rethrow;
    }
  }

  @override
  Future<void> updateActivity(ActivityModel activityModel) =>
      uploadActivity(activityModel);

  @override
  Future<List<ActivityModel>> fetchActivitiesSince(
    String babyID,
    DateTime since,
  ) async {
    final snapshot = await _activities(babyID)
        .where('updatedAt', isGreaterThan: Timestamp.fromDate(since))
        // Must come from the server: a cached answer would look complete.
        .get(const GetOptions(source: Source.server))
        .timeout(_timeout);
    return snapshot.docs
        .map((d) => ActivityModel.fromFirestore(d.data()))
        .toList();
  }
}
