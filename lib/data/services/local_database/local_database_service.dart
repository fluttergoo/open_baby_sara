import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

class LocalDatabaseService {
  static Database? _database;

  static Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  static Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, 'timer.db');

    return await openDatabase(
      path,
      version: 3,
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute(
            'ALTER TABLE activities ADD COLUMN deletedAt TEXT',
          );
          await db.execute(
            'ALTER TABLE activities ADD COLUMN isPendingDelete INTEGER DEFAULT 0',
          );
        }
        if (oldVersion < 3) {
          // From 30 June 2026 the server rejected every write, while the app
          // still marked records as uploaded. Queue those records again.
          await db.execute(
            "UPDATE activities SET isSynced = 0 WHERE updatedAt >= '2026-06-29'",
          );
        }
      },
      onCreate: (db, version) async {
        await db.execute(
          '''CREATE TABLE timer(id INTEGER PRIMARY KEY,startTime TEXT, isRunning INTEGER)''',
        );
        await db.execute(
          '''CREATE TABLE activities(activityID TEXT PRIMARY KEY, activityType TEXT, createdAt TEXT,updatedAt TEXT,activityDateTime TEXT,data TEXT,createdBy TEXT,babyID TEXT,isSynced INTEGER,deletedAt TEXT,isPendingDelete INTEGER DEFAULT 0)''',
        );
        await db.execute(
          '''CREATE TABLE leftPumpTimer(id INTEGER PRIMARY KEY,startTime TEXT, isRunning INTEGER)''',
        );
        await db.execute(
          '''CREATE TABLE rightPumpTimer(id INTEGER PRIMARY KEY,startTime TEXT, isRunning INTEGER)''',
        );
        await db.execute(
          '''CREATE TABLE sleepTimer(id INTEGER PRIMARY KEY,startTime TEXT, isRunning INTEGER)''',
        );
        await db.execute(
          '''CREATE TABLE pumpTotalTimer(id INTEGER PRIMARY KEY,startTime TEXT, isRunning INTEGER)''',
        );
        await db.execute(
          '''CREATE TABLE rightBreastfeedTimer(id INTEGER PRIMARY KEY,startTime TEXT, isRunning INTEGER)''',
        );
        await db.execute(
          '''CREATE TABLE leftBreastfeedTimer(id INTEGER PRIMARY KEY,startTime TEXT, isRunning INTEGER)''',
        );
        await db.execute(
          '''CREATE TABLE medications(id INTEGER PRIMARY KEY AUTOINCREMENT,name TEXT)''',
        );
        await db.execute(
          '''CREATE TABLE vaccinations(id INTEGER PRIMARY KEY AUTOINCREMENT,name TEXT)''',
        );
        await db.execute(
          '''CREATE TABLE relaxing_sound(id INTEGER PRIMARY KEY,sound_index INTEGER, isRunning INTEGER)''',
        );
      },
    );
  }

  static Future<void> closeDatabase() async {
    final db = _database;

    if (db != null) {
      await db.close();
    }
    _database = null;
  }
}
