import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

import '../visit.dart';

abstract interface class VisitStore {
  Future<void> insert(Visit visit);
  Future<List<Visit>> screenRows(DateTime now);
  Future<List<Visit>> outstanding();
  Future<void> update(Visit visit);
  Future<void> recover();
}

class SqliteVisitStore implements VisitStore {
  SqliteVisitStore(this.db);
  final Database db;

  // The demo server commits separately from the client's sync status.
  static Future<void> _createReceipts(Database db) =>
      db.execute('CREATE TABLE demo_receipts (id TEXT PRIMARY KEY NOT NULL)');

  Future<void> acceptOnce(String id) async {
    await db.insert('demo_receipts', {
      'id': id,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  static Future<SqliteVisitStore> open() async {
    final file = path.join(await getDatabasesPath(), 'fieldlog.db');
    return SqliteVisitStore(
      await openDatabase(
        file,
        version: 2,
        onUpgrade: (db, oldVersion, newVersion) async {
          if (oldVersion < 2) {
            await _createReceipts(db);
            await db.execute(
              "INSERT INTO demo_receipts SELECT id FROM visits WHERE status = 'synced'",
            );
          }
        },
        onCreate: (db, version) async {
          await db.execute('''
      CREATE TABLE visits (
        id TEXT PRIMARY KEY NOT NULL, shop TEXT NOT NULL,
        outcome TEXT NOT NULL, note TEXT NOT NULL, created INTEGER NOT NULL,
        status TEXT NOT NULL, attempts INTEGER NOT NULL,
        error TEXT, retryAt INTEGER, syncedAt INTEGER
      )''');
          await db.execute('CREATE INDEX by_date ON visits(created DESC)');
          await _createReceipts(db);
        },
      ),
    );
  }

  Map<String, Object?> _metadata(Visit v) => {
    'status': v.status.name,
    'attempts': v.attempts,
    'error': v.error,
    'retryAt': v.retryAt?.millisecondsSinceEpoch,
    'syncedAt': v.syncedAt?.millisecondsSinceEpoch,
  };

  @override
  Future<void> insert(Visit visit) async {
    await db.insert('visits', {
      'id': visit.id,
      'shop': visit.shop,
      'note': visit.note,
      'outcome': visit.outcome.name,
      'created': visit.created.millisecondsSinceEpoch,
      ..._metadata(visit),
    });
  }

  @override
  Future<void> update(Visit visit) async {
    final changed = await db.update(
      'visits',
      _metadata(visit),
      where: 'id = ?',
      whereArgs: [visit.id],
    );
    if (changed != 1) throw StateError('Missing visit');
  }

  @override
  Future<void> recover() async {
    await db.update('visits', {
      'status': 'pending',
      'retryAt': null,
    }, where: "status = 'syncing'");
  }

  @override
  Future<List<Visit>> screenRows(DateTime now) {
    final (start, end) = dayBounds(now);
    // One SQLite snapshot keeps today's cards and the all-day queue consistent.
    return _read("(created >= ? AND created < ?) OR status != 'synced'", [
      start.millisecondsSinceEpoch,
      end.millisecondsSinceEpoch,
    ], 'created DESC, rowid DESC');
  }

  @override
  Future<List<Visit>> outstanding() =>
      _read("status != 'synced'", [], 'created ASC, rowid ASC');

  Future<List<Visit>> _read(
    String where,
    List<Object> args,
    String order,
  ) async {
    final rows = await db.query(
      'visits',
      where: where,
      whereArgs: args,
      orderBy: order,
    );
    return rows.map((row) {
      DateTime? date(String key) => row[key] == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(row[key] as int, isUtc: true);
      return Visit(
        id: row['id'] as String,
        shop: row['shop'] as String,
        outcome: Outcome.values.byName(row['outcome'] as String),
        note: row['note'] as String,
        created: date('created')!,
        status: SyncStatus.values.byName(row['status'] as String),
        attempts: row['attempts'] as int,
        error: row['error'] as String?,
        retryAt: date('retryAt'),
        syncedAt: date('syncedAt'),
      );
    }).toList();
  }
}
