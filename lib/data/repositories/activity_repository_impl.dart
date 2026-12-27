import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:open_baby_sara/data/repositories/locator.dart';
import 'package:open_baby_sara/data/models/activity_model.dart';
import 'package:open_baby_sara/data/repositories/activity_reposityory.dart';
import 'package:open_baby_sara/data/services/firebase/activity_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

class ActivityRepositoryImpl extends ActivityRepository {
  final Database database;
  final ActivityService _activityService;

  ActivityRepositoryImpl({
    required this.database,
    ActivityService? activityService,
  }) : _activityService = activityService ?? getIt<ActivityService>();

  /// Runs one sync step at a time, so a slow upload can never mark a newer
  /// edit as synced or be overtaken by a pull.
  Future<void> _queue = Future.value();

  Future<void> _serialized(Future<void> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.catchError((_) {});
    return result;
  }

  // ─── SharedPreferences helpers ────────────────────────────────────────────

  Future<DateTime> _getLastSyncTimestamp(String babyID) async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString('lastSyncV2_$babyID');
    if (stored == null) return DateTime.fromMillisecondsSinceEpoch(0);
    return DateTime.parse(stored);
  }

  Future<void> _saveLastSyncTimestamp(String babyID, DateTime timestamp) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('lastSyncV2_$babyID', timestamp.toIso8601String());
  }

  // ─── Write ────────────────────────────────────────────────────────────────

  @override
  Future<void> saveLocallyActivity(ActivityModel activityModel) async {
    await database.insert(
      'activities',
      // always isSynced=0 so it gets pushed on next sync
      activityModel.copyWith(isSynced: false).toSqlite(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // ─── Read ─────────────────────────────────────────────────────────────────

  @override
  Future<List<ActivityModel>> fetchLocalActivities({
    bool onlyUnsynced = false,
  }) async {
    String? where;
    List<dynamic>? whereArgs;

    if (onlyUnsynced) {
      where = 'isSynced = ? AND isPendingDelete = ?';
      whereArgs = [0, 0];
    } else {
      where = 'isPendingDelete = ?';
      whereArgs = [0];
    }

    final result = await database.query(
      'activities',
      where: where,
      whereArgs: whereArgs,
    );

    return result.map((e) => ActivityModel.fromSqlite(e)).toList();
  }

  @override
  Future<ActivityModel?> fetchLastSleepActivity(String babyID) async {
    final result = await database.rawQuery(
      'SELECT * FROM activities WHERE activityType = ? AND babyID = ? AND isPendingDelete = 0 ORDER BY activityDateTime DESC LIMIT 1',
      ['sleep', babyID],
    );

    if (result.isNotEmpty) {
      return ActivityModel.fromSqlite(result.first);
    } else {
      return null;
    }
  }

  @override
  Future<ActivityModel?> fetchLastPumpActivity(String babyID) async {
    final result = await database.rawQuery(
      'SELECT * FROM activities WHERE activityType IN(?,?) AND babyID = ? AND isPendingDelete = 0 ORDER BY activityDateTime DESC LIMIT 1',
      ['pumpTotal', 'pumpLeftRight', babyID],
    );

    if (result.isNotEmpty) {
      return ActivityModel.fromSqlite(result.first);
    } else {
      return null;
    }
  }

  @override
  Future<List<ActivityModel>?> fetchAllTypeOfActivity(
    String babyID,
    String activityType,
  ) async {
    final result = await database.rawQuery(
      'SELECT * FROM activities WHERE activityType = ? AND babyID = ? AND isPendingDelete = 0',
      [activityType, babyID],
    );

    return result.map((e) => ActivityModel.fromSqlite(e)).toList();
  }

  @override
  Future<List<ActivityModel>?> fetchActivity(
    DateTime day,
    String babyID,
  ) async {
    final startOfDay = DateTime(day.year, day.month, day.day);
    final endOfDay = startOfDay.add(const Duration(days: 1));

    final result = await database.query(
      'activities',
      where:
          'activityDateTime >= ? AND activityDateTime < ? AND babyID = ? AND isPendingDelete = ?',
      whereArgs: [
        startOfDay.toIso8601String(),
        endOfDay.toIso8601String(),
        babyID,
        0,
      ],
    );
    return result.map((e) => ActivityModel.fromSqlite(e)).toList();
  }

  @override
  Future<List<ActivityModel>?> fetchActivityByDateRange({
    required DateTime start,
    required DateTime end,
    required String babyID,
    List<String>? activityTypes,
  }) async {
    final startOfRange = DateTime(start.year, start.month, start.day);
    final endOfRange = DateTime(end.year, end.month, end.day, 23, 59, 59);

    final whereClauses = <String>[
      'activityDateTime >= ?',
      'activityDateTime <= ?',
      'babyID = ?',
      'isPendingDelete = ?',
    ];
    final whereArgs = <dynamic>[
      startOfRange.toIso8601String(),
      endOfRange.toIso8601String(),
      babyID,
      0,
    ];

    if (activityTypes != null && activityTypes.isNotEmpty) {
      final placeholders = List.filled(activityTypes.length, '?').join(', ');
      whereClauses.add('activityType IN ($placeholders)');
      whereArgs.addAll(activityTypes);
    }

    final result = await database.query(
      'activities',
      where: whereClauses.join(' AND '),
      whereArgs: whereArgs,
      orderBy: 'activityDateTime DESC',
    );

    return result.map((e) => ActivityModel.fromSqlite(e)).toList();
  }

  // ─── Delete (soft) ────────────────────────────────────────────────────────

  @override
  Future<void> deleteActivity(String babyID, String activityID) async {
    await database.update(
      'activities',
      {
        'isPendingDelete': 1,
        'isSynced': 0,
        'deletedAt': DateTime.now().toIso8601String(),
      },
      where: 'activityID = ? AND babyID = ?',
      whereArgs: [activityID, babyID],
    );
    _syncInBackground();
  }

  @override
  Future<void> forgetBaby(String babyID) => _serialized(() async {
    await database.delete(
      'activities',
      where: 'babyID = ?',
      whereArgs: [babyID],
    );
    // Sync time, unfinished notes and so on: `<name>_<babyID>`.
    final prefs = await SharedPreferences.getInstance();
    for (final key in prefs.getKeys().toList()) {
      if (key.endsWith('_$babyID') || prefs.get(key) == babyID) {
        await prefs.remove(key);
      }
    }
  });

  // ─── Update ───────────────────────────────────────────────────────────────

  @override
  Future<void> updateActivity(ActivityModel activityModel) async {
    await database.update(
      'activities',
      {...activityModel.toSqlite(), 'isSynced': 0},
      where: 'activityID = ?',
      whereArgs: [activityModel.activityID],
    );
    _syncInBackground();
  }

  // ─── Sync ─────────────────────────────────────────────────────────────────

  /// The local database is the source of truth for the UI, so nobody has to
  /// wait for the network. Whatever fails here stays queued.
  void _syncInBackground() {
    unawaited(
      syncActivities().catchError((Object e) {
        debugPrint('Background sync failed, will retry: $e');
      }),
    );
  }

  @override
  Future<void> syncActivities() => _serialized(_push);

  Future<void> _push() async {
    final pendingDeletes = await database.query(
      'activities',
      where: 'isPendingDelete = ?',
      whereArgs: [1],
    );

    for (final row in pendingDeletes) {
      final activityID = row['activityID'] as String;
      try {
        await _activityService.deleteActivityFromFirebase(
          row['babyID'] as String,
          activityID,
        );
        await database.delete(
          'activities',
          where: 'activityID = ? AND isPendingDelete = 1',
          whereArgs: [activityID],
        );
      } on TimeoutException {
        return; // Offline: no point in trying the others now.
      } catch (e) {
        debugPrint('Pending delete failed for $activityID: $e');
      }
    }

    for (final activity in await fetchLocalActivities(onlyUnsynced: true)) {
      try {
        await _activityService.uploadActivity(activity);
        // Matching updatedAt keeps an edit made during the upload queued.
        await database.update(
          'activities',
          {'isSynced': 1},
          where: 'activityID = ? AND updatedAt = ?',
          whereArgs: [
            activity.activityID,
            activity.updatedAt.toIso8601String(),
          ],
        );
      } on TimeoutException {
        return;
      } catch (e) {
        debugPrint('Failed to sync activity ${activity.activityID}: $e');
      }
    }
  }

  // ─── Pull from Firestore ──────────────────────────────────────────────────

  /// Re-reads a little of what was already seen, in case a record was still
  /// on its way to the server during the last pull.
  static const _pullOverlap = Duration(hours: 1);

  /// Local changes win over the server unless the server copy is clearly newer.
  static const _clockTolerance = Duration(minutes: 10);

  @override
  Future<void> pullFromFirestore(String babyID) =>
      _serialized(() => _pull(babyID));

  Future<void> _pull(String babyID) async {
    final lastSync = await _getLastSyncTimestamp(babyID);
    final since =
        lastSync.millisecondsSinceEpoch == 0
            ? lastSync
            : lastSync.subtract(_pullOverlap);
    // Deletions first: a record that was brought back afterwards is then part
    // of the activities below.
    final deletions = await _activityService.fetchDeletionsSince(babyID, since);
    final remoteActivities = await _activityService.fetchActivitiesSince(
      babyID,
      since,
    );

    var newest = lastSync;
    for (final MapEntry(key: activityID, value: deletedAt)
        in deletions.entries) {
      if (deletedAt.isAfter(newest)) newest = deletedAt;
      // Something entered here after the deletion must not get lost.
      await database.delete(
        'activities',
        where:
            'activityID = ? AND babyID = ? AND (isSynced = 1 OR updatedAt < ?)',
        whereArgs: [
          activityID,
          babyID,
          deletedAt.subtract(_clockTolerance).toIso8601String(),
        ],
      );
    }
    for (final remote in remoteActivities) {
      if (remote.updatedAt.isAfter(newest)) newest = remote.updatedAt;

      final localRows = await database.query(
        'activities',
        where: 'activityID = ?',
        whereArgs: [remote.activityID],
      );

      if (localRows.isNotEmpty) {
        final local = ActivityModel.fromSqlite(localRows.first);
        if (local.isPendingDelete) continue;
        final mustBeNewerThan =
            local.isSynced
                ? local.updatedAt
                : local.updatedAt.add(_clockTolerance);
        if (!remote.updatedAt.isAfter(mustBeNewerThan)) continue;
      }

      await database.insert(
        'activities',
        remote.copyWith(isSynced: true).toSqlite(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }

    // A phone with a clock in the future must not make us skip later records.
    final now = DateTime.now();
    await _saveLastSyncTimestamp(babyID, newest.isAfter(now) ? now : newest);
  }

  // ─── Full two-way sync ────────────────────────────────────────────────────

  @override
  Future<void> fullSync(String babyID) async {
    await pullFromFirestore(babyID);
    await syncActivities();
  }
}
