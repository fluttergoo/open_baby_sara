import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:open_baby_sara/core/constant/activity_constants.dart';
import 'package:open_baby_sara/data/models/activity_model.dart';
import 'package:open_baby_sara/data/repositories/activity_reposityory.dart';

enum HistoryRange { today, week, month, custom }

enum HistoryStatus { loading, loaded, failed }

@immutable
class HistoryState {
  final HistoryStatus status;
  final HistoryRange range;
  final DateTime? customStart;
  final DateTime? customEnd;

  /// A key of [activityTypeMap], or null for everything.
  final String? filter;

  /// Newest first.
  final List<ActivityModel> activities;

  const HistoryState({
    this.status = HistoryStatus.loading,
    this.range = HistoryRange.today,
    this.customStart,
    this.customEnd,
    this.filter,
    this.activities = const [],
  });

  HistoryState _with({
    HistoryStatus? status,
    HistoryRange? range,
    DateTime? customStart,
    DateTime? customEnd,
    String? Function()? filter,
    List<ActivityModel>? activities,
  }) => HistoryState(
    status: status ?? this.status,
    range: range ?? this.range,
    customStart: customStart ?? this.customStart,
    customEnd: customEnd ?? this.customEnd,
    filter: filter != null ? filter() : this.filter,
    activities: activities ?? this.activities,
  );

  /// First and last day shown, both included.
  (DateTime, DateTime) days(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    return switch (range) {
      HistoryRange.today => (today, today),
      HistoryRange.week => (DateTime(now.year, now.month, now.day - 6), today),
      HistoryRange.month => (
        DateTime(now.year, now.month, now.day - 29),
        today,
      ),
      HistoryRange.custom => (customStart ?? today, customEnd ?? today),
    };
  }
}

/// Shows what is on the phone right away and refreshes from the cloud behind.
class HistoryCubit extends Cubit<HistoryState> {
  final ActivityRepository _repository;
  String? _babyID;
  int _request = 0;

  HistoryCubit(this._repository) : super(const HistoryState());

  Future<void> selectBaby(String babyID) async {
    if (babyID == _babyID) return;
    _babyID = babyID;
    emit(state._with(status: HistoryStatus.loading, activities: const []));
    await reload();
    await sync();
  }

  Future<void> selectRange(HistoryRange range) {
    emit(state._with(range: range));
    return reload();
  }

  Future<void> selectCustomRange(DateTime start, DateTime end) {
    emit(
      state._with(
        range: HistoryRange.custom,
        customStart: start,
        customEnd: end,
      ),
    );
    return reload();
  }

  Future<void> selectFilter(String? filter) {
    emit(state._with(filter: () => filter));
    return reload();
  }

  /// Reads the local database again.
  Future<void> reload() async {
    final babyID = _babyID;
    if (babyID == null) return;
    final request = ++_request;
    final (start, end) = state.days(DateTime.now());
    HistoryState next;
    try {
      final activities = await _repository.fetchActivityByDateRange(
        start: start,
        end: end,
        babyID: babyID,
        activityTypes: activityTypeMap[state.filter],
      );
      next = state._with(
        status: HistoryStatus.loaded,
        activities: activities ?? const [],
      );
    } catch (e) {
      debugPrint('History could not be read: $e');
      next = state._with(status: HistoryStatus.failed);
    }
    // A slower, older request must not replace a newer selection.
    if (!isClosed && request == _request) emit(next);
  }

  /// Two-way sync. Returns false when the cloud could not be reached.
  Future<bool> sync() async {
    final babyID = _babyID;
    if (babyID == null) return true;
    try {
      await _repository.fullSync(babyID);
    } catch (e) {
      debugPrint('History sync failed, showing local data: $e');
      return false;
    }
    if (!isClosed) await reload();
    return true;
  }

  Future<void> delete(ActivityModel activity) async {
    await _repository.deleteActivity(activity.babyID, activity.activityID);
    await reload();
  }

  Future<void> undoDelete(ActivityModel activity) async {
    await _repository.saveLocallyActivity(
      activity.copyWith(
        updatedAt: DateTime.now(),
        isSynced: false,
        isPendingDelete: false,
      ),
    );
    if (!isClosed) await reload();
  }
}
