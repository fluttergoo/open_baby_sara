import 'package:open_baby_sara/data/models/activity_model.dart';

abstract class ActivityService {
  Future<void> uploadActivity(ActivityModel activityModel);

  Future<ActivityModel?> getActivity(String babyID, String activityID);
  Future<void> deleteActivityFromFirebase(String babyID, String activityID);

  /// Records of [babyID] that any family member deleted after [since].
  Future<Map<String, DateTime>> fetchDeletionsSince(
    String babyID,
    DateTime since,
  );
  Future<void> updateActivity(ActivityModel activityModel);

  /// Fetches all activities for [babyID] that were updated after [since].
  /// Used for incremental pull during two-way sync.
  Future<List<ActivityModel>> fetchActivitiesSince(
    String babyID,
    DateTime since,
  );
}
