import 'package:flutter/widgets.dart';
import 'package:open_baby_sara/data/models/activity_model.dart';

/// Parses what a parent typed. Many keyboards only offer a decimal comma.
double? parseDecimal(String input) =>
    double.tryParse(input.trim().replaceAll(',', '.'));

/// For text fields: "120", "6.45". At most two decimals, no trailing zeros.
String trimNumber(double value) =>
    value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');

/// Oz, lb, inch and °F are only sensible defaults for US users.
bool prefersImperial() =>
    WidgetsBinding.instance.platformDispatcher.locale.countryCode == 'US';

const _mlPerOz = 29.5735;

double convertVolume(double value, {required String from, required String to}) {
  final fromOz = from.toLowerCase() == 'oz';
  final toOz = to.toLowerCase() == 'oz';
  if (fromOz == toOz) return value;
  return fromOz ? value * _mlPerOz : value / _mlPerOz;
}

/// Body temperatures outside 30–45 °C are typos or a wrong unit.
bool isPlausibleTemperature(double value, String unit) {
  final celsius = unit == '°F' ? (value - 32) * 5 / 9 : value;
  return celsius >= 30 && celsius <= 45;
}

/// Oldest date that can be entered: one year back, or further when a record
/// that is already older than that is being edited.
DateTime earliestEntryDate([ActivityModel? existing]) {
  final oneYearAgo = DateTime.now().subtract(const Duration(days: 365));
  final date = existing?.activityDateTime.subtract(const Duration(days: 2));
  return date != null && date.isBefore(oneYearAgo) ? date : oneYearAgo;
}
