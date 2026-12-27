import 'dart:async';

import 'package:open_baby_sara/data/models/activity_model.dart';
import 'package:open_baby_sara/data/services/firebase/activity_service.dart';

ActivityModel record(
  String id, {
  String type = 'sleep',
  DateTime? at,
  DateTime? updatedAt,
  Map<String, dynamic> data = const {},
  bool isSynced = false,
}) {
  final time = at ?? DateTime(2026, 12, 20, 9, 30);
  return ActivityModel(
    activityID: id,
    activityType: type,
    createdAt: time,
    updatedAt: updatedAt ?? time,
    activityDateTime: time,
    data: data,
    isSynced: isSynced,
    createdBy: 'Test',
    babyID: 'baby',
  );
}

/// An in-memory cloud that can be switched off.
class FakeCloud extends ActivityService {
  final Map<String, ActivityModel> docs = {};
  final Map<String, DateTime> deletions = {};
  bool offline = false;

  /// Runs while an upload is on its way.
  Future<void> Function()? duringUpload;

  void _check() {
    if (offline) throw TimeoutException('offline');
  }

  @override
  Future<void> uploadActivity(ActivityModel a) async {
    _check();
    await duringUpload?.call();
    docs[a.activityID] = a;
  }

  @override
  Future<void> updateActivity(ActivityModel a) => uploadActivity(a);

  @override
  Future<void> deleteActivityFromFirebase(String babyID, String id) async {
    _check();
    docs.remove(id);
    deletions[id] = DateTime.now();
  }

  @override
  Future<Map<String, DateTime>> fetchDeletionsSince(
    String babyID,
    DateTime since,
  ) async {
    _check();
    return {
      for (final d in deletions.entries)
        if (d.value.isAfter(since)) d.key: d.value,
    };
  }

  @override
  Future<ActivityModel?> getActivity(String babyID, String id) async =>
      docs[id];

  @override
  Future<List<ActivityModel>> fetchActivitiesSince(
    String babyID,
    DateTime since,
  ) async {
    _check();
    return docs.values.where((a) => a.updatedAt.isAfter(since)).toList();
  }
}
