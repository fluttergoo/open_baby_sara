import 'package:open_baby_sara/data/repositories/timer_repository.dart';

/// Keeps timer state in memory only. Used while editing an old record, so the
/// timer that is running right now is never stopped or overwritten.
class InMemoryTimerRepository extends TimerRepository {
  final Map<String, Map<String, dynamic>> _timers = {};

  @override
  Future<void> saveTimerStart(DateTime startTime, String activityType) async {
    _timers[activityType] = {
      'id': 1,
      'startTime': startTime.toIso8601String(),
      'isRunning': 1,
    };
  }

  @override
  Future<void> stopTimer(String activityType) async {
    _timers[activityType]?['isRunning'] = 0;
  }

  @override
  Future<Map<String, dynamic>?> loadTimer(String activityType) async =>
      _timers[activityType];

  @override
  Future<void> clearTimer(String activityType) async {
    _timers.remove(activityType);
  }
}
