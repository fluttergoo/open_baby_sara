import 'package:flutter_test/flutter_test.dart';
import 'package:open_baby_sara/blocs/history/history_cubit.dart';
import 'package:open_baby_sara/data/repositories/activity_repository_impl.dart';
import 'package:open_baby_sara/data/services/local_database/local_database_service.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers/fakes.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late FakeCloud cloud;
  late ActivityRepositoryImpl repository;
  late Database db;

  Future<Set<String>> localIds() async => {
    for (final a in await repository.fetchLocalActivities()) a.activityID,
  };

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalDatabaseService.closeDatabase();
    await deleteDatabase(p.join(await getDatabasesPath(), 'timer.db'));
    db = await LocalDatabaseService.database;
    cloud = FakeCloud();
    repository = ActivityRepositoryImpl(database: db, activityService: cloud);
  });

  tearDown(LocalDatabaseService.closeDatabase);

  test('records made offline are uploaded once the cloud is back', () async {
    cloud.offline = true;
    await repository.saveLocallyActivity(record('a'));
    await repository.syncActivities();
    expect(cloud.docs, isEmpty);
    expect(await localIds(), {'a'});

    cloud.offline = false;
    await repository.syncActivities();
    expect(cloud.docs.keys, ['a']);
    expect(await repository.fetchLocalActivities(onlyUnsynced: true), isEmpty);
  });

  test('a deletion made offline reaches the cloud later', () async {
    await repository.saveLocallyActivity(record('a'));
    await repository.syncActivities();
    cloud.offline = true;
    await repository.deleteActivity('baby', 'a');
    await repository.syncActivities();
    expect(await localIds(), isEmpty);
    expect(cloud.docs, hasLength(1));

    cloud.offline = false;
    await repository.fullSync('baby');
    expect(cloud.docs, isEmpty);
    expect(await localIds(), isEmpty);
  });

  test('an edit made during its own upload is uploaded as well', () async {
    await repository.saveLocallyActivity(record('a', data: {'notes': 'old'}));
    cloud.duringUpload = () async {
      cloud.duringUpload = null;
      await db.update(
        'activities',
        record(
          'a',
          data: {'notes': 'new'},
          updatedAt: DateTime(2026, 12, 20, 10),
        ).toSqlite(),
        where: "activityID = 'a'",
      );
    };
    await repository.syncActivities();
    expect(
      await repository.fetchLocalActivities(onlyUnsynced: true),
      hasLength(1),
    );
    await repository.syncActivities();
    expect(cloud.docs['a']!.data['notes'], 'new');
  });

  test('a failed pull is repeated instead of skipped', () async {
    cloud.docs['a'] = record('a');
    cloud.offline = true;
    await expectLater(repository.pullFromFirestore('baby'), throwsA(anything));
    cloud.offline = false;
    await repository.pullFromFirestore('baby');
    expect(await localIds(), {'a'});
  });

  test('a local edit is not overwritten by an older cloud copy', () async {
    cloud.docs['a'] = record('a', data: {'notes': 'cloud'});
    await repository.saveLocallyActivity(
      record('a', data: {'notes': 'mine'}, updatedAt: DateTime(2026, 12, 21)),
    );
    await repository.fullSync('baby');
    expect(cloud.docs['a']!.data['notes'], 'mine');
  });

  test('upgrading queues what was written while the server refused', () async {
    await LocalDatabaseService.closeDatabase();
    final path = p.join(await getDatabasesPath(), 'timer.db');
    db = await openDatabase(path);
    for (final (id, updated) in [
      ('before', DateTime(2026, 6, 1)),
      ('during', DateTime(2026, 8, 1)),
    ]) {
      await db.insert(
        'activities',
        record(id, updatedAt: updated, isSynced: true).toSqlite(),
      );
    }
    await db.setVersion(2);
    await db.close();

    repository = ActivityRepositoryImpl(
      database: await LocalDatabaseService.database,
      activityService: cloud,
    );
    await repository.syncActivities();
    expect(cloud.docs.keys, ['during']);
  });

  test('a record deleted on another phone disappears here too', () async {
    cloud.docs['a'] = record('a');
    cloud.docs['b'] = record('b');
    await repository.pullFromFirestore('baby');
    expect(await localIds(), {'a', 'b'});

    await cloud.deleteActivityFromFirebase('baby', 'a');
    await repository.fullSync('baby');
    expect(await localIds(), {'b'});
    expect(cloud.docs.keys, ['b']);
  });

  test('a record brought back after its deletion stays', () async {
    cloud.docs['a'] = record('a');
    await repository.pullFromFirestore('baby');
    await cloud.deleteActivityFromFirebase('baby', 'a');
    cloud.docs['a'] = record('a', updatedAt: DateTime.now());
    await repository.fullSync('baby');
    await repository.fullSync('baby');
    expect(await localIds(), {'a'});
  });

  test('an edit that is newer than the deletion is not lost', () async {
    cloud.deletions['a'] = DateTime.now().subtract(const Duration(hours: 1));
    await repository.saveLocallyActivity(
      record('a', updatedAt: DateTime.now()),
    );
    await repository.fullSync('baby');
    expect(await localIds(), {'a'});
    expect(cloud.docs.keys, ['a']);
  });

  test('forgetting a baby leaves other babies alone', () async {
    await repository.saveLocallyActivity(record('a'));
    await repository.saveLocallyActivity(
      record('b').copyWith(babyID: 'sibling'),
    );
    await repository.forgetBaby('baby');
    expect(await localIds(), {'b'});
  });

  group('history', () {
    late HistoryCubit cubit;
    final now = DateTime.now();
    DateTime daysAgo(int days) =>
        DateTime(now.year, now.month, now.day - days, 0, 1);
    List<String> shown() => [
      for (final a in cubit.state.activities) a.activityID,
    ];

    setUp(() async {
      cubit = HistoryCubit(repository);
      await repository.saveLocallyActivity(record('today', at: daysAgo(0)));
      await repository.saveLocallyActivity(
        record('6 days', at: daysAgo(6), type: 'diaper'),
      );
      await repository.saveLocallyActivity(record('7 days', at: daysAgo(7)));
      await repository.saveLocallyActivity(record('400 days', at: daysAgo(400)));
    });
    tearDown(() => cubit.close());

    test('shows the chosen days, newest first, and filters', () async {
      await cubit.selectBaby('baby');
      expect(shown(), ['today']);
      await cubit.selectRange(HistoryRange.week);
      expect(shown(), ['today', '6 days']);
      await cubit.selectFilter('Diaper');
      expect(shown(), ['6 days']);
      await cubit.selectFilter(null);
      await cubit.selectCustomRange(daysAgo(400), daysAgo(400));
      expect(shown(), ['400 days']);
    });

    test('works offline', () async {
      cloud.offline = true;
      await cubit.selectBaby('baby');
      expect(cubit.state.status, HistoryStatus.loaded);
      expect(shown(), ['today']);
      expect(await cubit.sync(), isFalse);
    });

    test('a deleted record can be brought back, also in the cloud', () async {
      await cubit.selectBaby('baby');
      final activity = cubit.state.activities.single;
      await cubit.delete(activity);
      await repository.syncActivities();
      expect(shown(), isEmpty);
      expect(cloud.docs.containsKey('today'), isFalse);

      await cubit.undoDelete(activity);
      expect(shown(), ['today']);
      await repository.syncActivities();
      expect(cloud.docs.containsKey('today'), isTrue);
    });
  });
}
