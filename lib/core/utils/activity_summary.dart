import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:open_baby_sara/core/constant/iso_tooth_descriptions_constants.dart';
import 'package:open_baby_sara/core/utils/measurement_helper.dart';
import 'package:open_baby_sara/data/models/activity_model.dart';

/// Localized, human readable content of one record.
class ActivitySummary {
  final String title;

  /// Clock time, or a time range for activities with a start and an end.
  final String time;
  final List<String> details;
  final String notes;

  const ActivitySummary({
    required this.title,
    required this.time,
    required this.details,
    required this.notes,
  });
}

ActivitySummary summarizeActivity(BuildContext context, ActivityModel a) {
  final data = a.data;
  final details = <String>[];
  var title = context.tr(a.activityType);
  var time = formatClock(context, a.activityDateTime);

  String text(String key) => data[key]?.toString().trim() ?? '';
  List<String> list(String key) => switch (data[key]) {
    final List<dynamic> l => [for (final e in l) e.toString()],
    final String s when s.isNotEmpty => [
      for (final e in s.split(',')) e.trim(),
    ],
    _ => [],
  };
  String amount(String key, String unitKey) {
    final value = data[key];
    if (value is! num || value == 0) return '';
    return '${formatNumber(context, value)} ${text(unitKey)}'.trim();
  }

  void add(String value) {
    if (value.isNotEmpty) details.add(value);
  }

  void addLabelled(String labelKey, String value) {
    if (value.isNotEmpty) details.add('${context.tr(labelKey)}: $value');
  }

  void addSide(String side) {
    final parts = [
      _duration(context, data['${side}SideTotalTime']),
      amount('${side}SideAmount', '${side}SideUnit'),
    ].where((e) => e.isNotEmpty);
    addLabelled('${side}_side', parts.join(' · '));
  }

  switch (a.activityType) {
    case 'sleep':
      final start = _readTime(a, 'startTime');
      final end = _readTime(a, 'endTime');
      if (start != null && end != null) {
        time = '${formatClock(context, start)} – ${formatClock(context, end)}';
      }
      add(_duration(context, data['totalTime']));

    case 'breastFeed' || 'pumpLeftRight':
      addSide('left');
      addSide('right');

    case 'bottleFeed' || 'solids' || 'pumpTotal':
      add(amount('totalAmount', 'totalUnit'));
      add(_duration(context, data['totalTime']));
      add(switch (text('mainSelection')) {
        'breast milk' => context.tr('breast_milk'),
        'formula' => context.tr('formula'),
        final other => other,
      });

    case 'diaper':
      final kinds = list('mainSelection');
      if (kinds.isNotEmpty) title += ' · ${kinds.map(context.tr).join(' + ')}';
      add(
        [
          ...list('textures'),
          ...list('colors'),
        ].map((e) => context.tr(e)).join(', '),
      );
      if (data['isBlowout'] == true) add(context.tr('blowout'));
      if (data['isDiaperRush'] == true) add(context.tr('diaper_rush'));
      if (data['isBloodInStool'] == true) add(context.tr('blood_in_stool'));

    case 'growth':
      addLabelled('weight', amount('weight', 'weightUnit'));
      addLabelled('height', amount('height', 'heightUnit'));
      addLabelled('head_size', amount('headSize', 'headSizeUnit'));

    case 'babyFirsts':
      add(list('milestoneTitle').map((e) => context.tr(e)).join(', '));

    case 'teething':
      if (data['isErupted'] == true) {
        add(context.tr('Tooth erupted'));
      } else if (data['isShed'] == true) {
        add(context.tr('Tooth shed'));
      }
      for (final iso in list('teethingIsoNumber')) {
        final key = isoToothDescriptions[iso];
        add(key != null ? context.tr(key) : '${context.tr('tooth')} $iso');
      }

    case 'fever':
      add(amount('temperature', 'temperatureUnit'));

    case 'medication' || 'vaccination':
      for (final item in data['medications'] as List<dynamic>? ?? const []) {
        final unit = item['unit']?.toString() ?? '';
        add(
          [
            item['name'],
            item['amount'],
            if (unit.isNotEmpty) context.tr(unit),
          ].where((e) => e != null && '$e'.isNotEmpty).join(' '),
        );
      }

    case 'doctorVisit':
      for (final key in ['reason', 'reaction']) {
        final value = text(key);
        if (value.isNotEmpty) addLabelled('${key}_label', context.tr(value));
      }
      addLabelled('diagnosis_label', text('diagnosis'));
  }

  return ActivitySummary(
    title: title,
    time: time,
    details: details,
    notes: text('notes'),
  );
}

/// Totals of one day. Volumes are in the unit used most recently that day.
class DayTotals {
  final int feeds;
  final double feedVolume;
  final String feedUnit;
  final Duration sleep;
  final int diapers;

  const DayTotals({
    required this.feeds,
    required this.feedVolume,
    required this.feedUnit,
    required this.sleep,
    required this.diapers,
  });

  factory DayTotals.of(List<ActivityModel> activities) {
    final feeds = activities.where(
      (a) => const {
        'breastFeed',
        'bottleFeed',
        'solids',
      }.contains(a.activityType),
    );
    var unit = '';
    var volume = 0.0;
    for (final feed in feeds) {
      final amount = feed.data['totalAmount'];
      final from = feed.data['totalUnit']?.toString() ?? '';
      if (amount is! num || amount == 0 || from.isEmpty) continue;
      if (unit.isEmpty) unit = from;
      volume += convertVolume(amount.toDouble(), from: from, to: unit);
    }
    return DayTotals(
      feeds: feeds.length,
      feedVolume: volume,
      feedUnit: unit,
      sleep: activities
          .where((a) => a.activityType == 'sleep')
          .fold(
            Duration.zero,
            (sum, a) =>
                sum +
                Duration(
                  milliseconds: (a.data['totalTime'] as num? ?? 0).toInt(),
                ),
          ),
      diapers: activities.where((a) => a.activityType == 'diaper').length,
    );
  }
}

String formatClock(BuildContext context, DateTime time) =>
    TimeOfDay.fromDateTime(time).format(context);

String formatNumber(BuildContext context, num value) =>
    NumberFormat('0.##', context.locale.toLanguageTag()).format(value);

String formatHoursMinutes(BuildContext context, Duration d) {
  final hours = d.inHours;
  final minutes = d.inMinutes % 60;
  return [
    if (hours > 0) '$hours ${context.tr('hours_short')}',
    if (minutes > 0 || hours == 0) '$minutes ${context.tr('minutes_short')}',
  ].join(' ');
}

/// "Today", "Yesterday" or the date, with the year when it is not this one.
String formatDay(BuildContext context, DateTime day) {
  final now = DateTime.now();
  // Noon avoids an off-by-one when the clocks change.
  final daysAgo =
      DateTime(now.year, now.month, now.day, 12)
          .difference(DateTime(day.year, day.month, day.day, 12))
          .inHours /
      24;
  if (daysAgo.round() == 0) return context.tr('today');
  if (daysAgo.round() == 1) return context.tr('yesterday');
  final locale = context.locale.toLanguageTag();
  return (day.year == now.year
          ? DateFormat.MMMMEEEEd(locale)
          : DateFormat.yMMMMd(locale))
      .format(day);
}

String _duration(BuildContext context, Object? milliseconds) {
  if (milliseconds is! num || milliseconds <= 0) return '';
  final d = Duration(milliseconds: milliseconds.toInt());
  return d.inMinutes == 0
      ? '< 1 ${context.tr('minutes_short')}'
      : formatHoursMinutes(context, d);
}

/// Newer records store the full date, older ones only hour and minute.
DateTime? _readTime(ActivityModel a, String key) {
  final full = DateTime.tryParse(a.data['${key}Date']?.toString() ?? '');
  if (full != null) return full;
  final hour = a.data['${key}Hour'];
  final minute = a.data['${key}Min'];
  if (hour is! int || minute is! int) return null;
  final day = a.activityDateTime;
  return DateTime(day.year, day.month, day.day, hour, minute);
}
