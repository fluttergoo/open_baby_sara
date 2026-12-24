import 'dart:convert';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_baby_sara/core/utils/activity_summary.dart';
import 'package:open_baby_sara/core/utils/measurement_helper.dart';
import 'package:open_baby_sara/data/models/activity_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fakes.dart';

class _FileLoader extends AssetLoader {
  const _FileLoader();

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) async =>
      jsonDecode(File('$path/$locale.json'.replaceAll('_', '-')).readAsStringSync())
          as Map<String, dynamic>;
}

Future<BuildContext> _pump(WidgetTester tester, Locale locale) async {
  late BuildContext result;
  await tester.runAsync(() async {
    await tester.pumpWidget(
      EasyLocalization(
        supportedLocales: [locale],
        path: 'lib/l10n',
        startLocale: locale,
        assetLoader: const _FileLoader(),
        child: Builder(
          builder:
              (context) => MaterialApp(
                locale: context.locale,
                supportedLocales: context.supportedLocales,
                localizationsDelegates: context.localizationDelegates,
                home: Builder(
                  builder: (context) {
                    result = context;
                    return const SizedBox();
                  },
                ),
              ),
        ),
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 100));
  });
  await tester.pumpAndSettle();
  return result;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
  });

  test('typed numbers', () {
    expect(parseDecimal('37,5'), 37.5);
    expect(parseDecimal(' 4.2 '), 4.2);
    expect(parseDecimal(''), isNull);
    expect(isPlausibleTemperature(37.5, '°C'), isTrue);
    expect(isPlausibleTemperature(37.5, '°F'), isFalse);
    expect(isPlausibleTemperature(99.5, '°F'), isTrue);
  });

  test('day totals convert between oz and ml', () {
    final totals = DayTotals.of([
      record('1', type: 'bottleFeed', data: {'totalAmount': 100, 'totalUnit': 'ml'}),
      record('2', type: 'bottleFeed', data: {'totalAmount': 2.0, 'totalUnit': 'oz'}),
      record('3', type: 'breastFeed', data: {'totalAmount': 0, 'totalUnit': null}),
      record('4', data: {'totalTime': 5400000}),
      record('5', type: 'diaper'),
    ]);
    expect(totals.feeds, 3);
    expect(totals.feedUnit, 'ml');
    expect(totals.feedVolume, closeTo(159.1, 0.1));
    expect(totals.sleep, const Duration(minutes: 90));
    expect(totals.diapers, 1);
  });

  testWidgets('Turkish summaries', (tester) async {
    final context = await _pump(tester, const Locale('tr', 'TR'));

    final sleep = summarizeActivity(
      context,
      record(
        's',
        // Older than a week: the previous history showed "Tap to start".
        at: DateTime(2025, 3, 1, 22, 30),
        data: {
          'startTimeDate': '2025-03-01T22:30:00.000',
          'endTimeDate': '2025-03-02T06:05:00.000',
          'totalTime': 27300000,
          'notes': 'huzurlu',
        },
      ),
    );
    expect(sleep.title, 'Uyku');
    expect(sleep.time, '22:30 – 06:05');
    expect(sleep.details, ['7 sa 35 dk']);
    expect(sleep.notes, 'huzurlu');

    final fever = summarizeActivity(
      context,
      record('f', type: 'fever', data: {'temperature': 38.5, 'temperatureUnit': '°C'}),
    );
    expect(fever.details, ['38,5 °C']);

    final feed = summarizeActivity(
      context,
      record('b', type: 'breastFeed', data: {'leftSideTotalTime': 600000, 'rightSideTotalTime': 0}),
    );
    expect(feed.details, ['Sol Taraf: 10 dk']);
  });

  testWidgets('every type survives empty data', (tester) async {
    final context = await _pump(tester, const Locale('en', 'US'));
    for (final type in ActivityType.values) {
      final summary = summarizeActivity(context, record('x', type: type.name));
      expect(summary.title, isNot(type.name), reason: 'untranslated title');
    }
  });

  test('all languages have the same texts as English', () {
    Map<String, dynamic> read(File f) =>
        jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
    final english = read(File('lib/l10n/en-US.json')).keys.toSet();
    for (final f in Directory('lib/l10n').listSync().whereType<File>()) {
      expect(
        english.difference(read(f).keys.toSet()),
        isEmpty,
        reason: f.path,
      );
    }
  });

  test('numbers in edit fields keep the saved precision', () {
    expect(trimNumber(120), '120');
    expect(trimNumber(6.45), '6.45');
    expect(trimNumber(38.4), '38.4');
    expect(trimNumber(0), '0');
  });
}
