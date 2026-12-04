import 'dart:convert';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

class LocalStore {
  LocalStore._(this.db);
  final Database db;

  static Future<LocalStore> open() async {
    final dir = await getApplicationDocumentsDirectory();
    final database = await openDatabase(
      p.join(dir.path, 'go_green_power.sqlite'),
      version: 4,
      onCreate: (db, _) async {
        await db.execute('''CREATE TABLE outbox (
          id TEXT PRIMARY KEY, operation_type TEXT NOT NULL,
          payload_json TEXT NOT NULL, idempotency_key TEXT NOT NULL UNIQUE,
          state TEXT NOT NULL DEFAULT 'pending', attempts INTEGER NOT NULL DEFAULT 0,
          created_at TEXT NOT NULL, next_attempt_at TEXT,
          last_error TEXT, server_result_json TEXT, synced_at TEXT, lease_until TEXT)''');
        await db.execute('CREATE INDEX idx_outbox_state_created ON outbox(state, created_at)');
        await db.execute('CREATE INDEX idx_outbox_lease ON outbox(state, lease_until)');
        await db.execute('''CREATE TABLE cached_records (
          record_type TEXT NOT NULL, record_id TEXT NOT NULL,
          payload_json TEXT NOT NULL, updated_at TEXT NOT NULL,
          PRIMARY KEY(record_type, record_id))''');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('ALTER TABLE outbox ADD COLUMN next_attempt_at TEXT');
          await db.execute('ALTER TABLE outbox ADD COLUMN last_error TEXT');
          await db.execute('ALTER TABLE outbox ADD COLUMN server_result_json TEXT');
          await db.execute('ALTER TABLE outbox ADD COLUMN synced_at TEXT');
        }
        if (oldVersion < 3) {
          await db.execute('CREATE INDEX IF NOT EXISTS idx_cached_records_type ON cached_records(record_type)');
        }
        if (oldVersion < 4) {
          await db.execute('ALTER TABLE outbox ADD COLUMN lease_until TEXT');
          await db.execute('CREATE INDEX IF NOT EXISTS idx_outbox_lease ON outbox(state, lease_until)');
        }
      },
    );
    return LocalStore._(database);
  }

  Future<String> enqueue(String type, String payloadJson) async {
    if (type != 'violation.create') {
      throw ArgumentError.value(type, 'type', 'Unsupported offline operation');
    }
    final decoded = jsonDecode(payloadJson);
    if (decoded is! Map<String, dynamic> || decoded['type'] != type || decoded['data'] is! Map) {
      throw const FormatException('Invalid offline operation envelope');
    }
    final id = const Uuid().v4();
    final now = DateTime.now().toUtc().toIso8601String();
    await db.insert('outbox', {
      'id': id,
      'operation_type': type,
      'payload_json': payloadJson,
      'idempotency_key': const Uuid().v4(),
      'created_at': now,
      'next_attempt_at': now,
    });
    return id;
  }

  /// Atomically leases due work so foreground and WorkManager isolates cannot
  /// process the same outbox row concurrently. Expired leases recover after a crash.
  Future<List<Map<String, Object?>>> claimDuePending({int limit = 30}) async {
    final now = DateTime.now().toUtc();
    final nowIso = now.toIso8601String();
    final leaseIso = now.add(const Duration(minutes: 5)).toIso8601String();
    return db.transaction((txn) async {
      final rows = await txn.query(
        'outbox',
        where: "(state = 'pending' AND (next_attempt_at IS NULL OR next_attempt_at <= ?)) OR (state = 'processing' AND lease_until <= ?)",
        whereArgs: [nowIso, nowIso],
        orderBy: 'created_at ASC',
        limit: limit,
      );
      if (rows.isEmpty) return rows;
      final ids = rows.map((row) => row['id'] as String).toList();
      final placeholders = List.filled(ids.length, '?').join(',');
      await txn.rawUpdate(
        "UPDATE outbox SET state = 'processing', lease_until = ? WHERE id IN ($placeholders)",
        [leaseIso, ...ids],
      );
      return rows.map((row) => {...row, 'state': 'processing', 'lease_until': leaseIso}).toList();
    });
  }

  Future<Map<String, int>> counts() async {
    final rows = await db.rawQuery('SELECT state, COUNT(*) AS n FROM outbox GROUP BY state');
    final result = <String, int>{'pending': 0, 'processing': 0, 'synced': 0, 'conflict': 0, 'failed': 0};
    for (final row in rows) {
      result[row['state'] as String] = (row['n'] as int?) ?? 0;
    }
    return result;
  }

  Future<List<Map<String, Object?>>> recent({int limit = 50}) => db.query(
        'outbox', orderBy: 'created_at DESC', limit: limit);

  Future<void> markSynced(String id, String resultJson) async {
    await db.update('outbox', {
      'state': 'synced', 'server_result_json': resultJson,
      'synced_at': DateTime.now().toUtc().toIso8601String(), 'last_error': null, 'lease_until': null,
    }, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> scheduleRetry(String id, int attempts, String message) async {
    final exponent = attempts.clamp(0, 10).toInt();
    final seconds = (1 << exponent).clamp(2, 3600).toInt();
    final next = DateTime.now().toUtc().add(Duration(seconds: seconds)).toIso8601String();
    await db.update('outbox', {
      'state': 'pending', 'attempts': attempts, 'next_attempt_at': next, 'last_error': message, 'lease_until': null,
    }, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> markTerminal(String id, String state, String message) async {
    await db.update('outbox', {
      'state': state, 'last_error': message, 'lease_until': null,
    }, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> retryTerminal(String id) async {
    await db.update('outbox', {
      'state': 'pending', 'attempts': 0, 'next_attempt_at': DateTime.now().toUtc().toIso8601String(),
      'last_error': null, 'lease_until': null,
    }, where: 'id = ? AND state = ?', whereArgs: [id, 'failed']);
  }

  Future<void> requeueConfirmedAbsentConflict(String id) async {
    await db.update('outbox', {
      'state': 'pending', 'attempts': 0,
      'next_attempt_at': DateTime.now().toUtc().toIso8601String(),
      'last_error': null, 'lease_until': null,
    }, where: "id = ? AND state = 'conflict'", whereArgs: [id]);
  }

  Future<void> cacheSubscriberCatalogPage(List<dynamic> items, {String? snapshotId}) async {
    final now = snapshotId ?? DateTime.now().toUtc().toIso8601String();
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final raw in items) {
        if (raw is! Map) continue;
        final item = Map<String, dynamic>.from(raw);
        final id = item['id'];
        if (id is! String || id.isEmpty) continue;
        batch.insert('cached_records', {
          'record_type': 'subscriber',
          'record_id': id,
          'payload_json': jsonEncode(item),
          'updated_at': now,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      await batch.commit(noResult: true);
    });
  }

  Future<void> completeSubscriberCatalogSnapshot(String snapshotId) async {
    await db.delete('cached_records',
      where: "record_type = 'subscriber' AND updated_at <> ?",
      whereArgs: [snapshotId]);
  }

  Future<List<Map<String, dynamic>>> searchCachedSubscribers(String query, {int limit = 50}) async {
    final term = '%${query.trim().toLowerCase()}%';
    final rows = await db.query('cached_records',
      columns: ['payload_json'],
      where: "record_type = 'subscriber' AND lower(payload_json) LIKE ?",
      whereArgs: [term], limit: limit, orderBy: 'updated_at DESC');
    return rows.map((row) => Map<String, dynamic>.from(
      jsonDecode(row['payload_json'] as String) as Map)).toList();
  }

  Future<int> cachedSubscriberCount() async {
    final result = await db.rawQuery("SELECT COUNT(*) AS n FROM cached_records WHERE record_type = 'subscriber'");
    return (result.first['n'] as int?) ?? 0;
  }

  Future<void> close() => db.close();
}
