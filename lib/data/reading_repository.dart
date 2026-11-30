import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'reading.dart';

/// Stockage local (SQLite) des relevés. Aucune donnée ne quitte le téléphone.
class ReadingRepository {
  Database? _db;

  Future<Database> get _database async {
    if (_db != null) return _db!;
    final dir = await getDatabasesPath();
    _db = await openDatabase(
      p.join(dir, 'linky.db'),
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE readings (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            at INTEGER NOT NULL,
            hc REAL NOT NULL,
            hp REAL NOT NULL,
            note TEXT
          )
        ''');
        await db.execute('CREATE INDEX idx_readings_at ON readings(at)');
      },
    );
    return _db!;
  }

  Future<List<Reading>> all() async {
    final db = await _database;
    final rows = await db.query('readings', orderBy: 'at ASC');
    return rows.map(Reading.fromMap).toList();
  }

  Future<int> insert(Reading r) async {
    final db = await _database;
    final map = r.toMap()..remove('id');
    return db.insert('readings', map);
  }

  Future<void> update(Reading r) async {
    final db = await _database;
    await db.update('readings', r.toMap(), where: 'id = ?', whereArgs: [r.id]);
  }

  Future<void> delete(int id) async {
    final db = await _database;
    await db.delete('readings', where: 'id = ?', whereArgs: [id]);
  }

  /// Remplace tous les relevés (utilisé par l'import).
  Future<void> replaceAll(List<Reading> readings) async {
    final db = await _database;
    await db.transaction((txn) async {
      await txn.delete('readings');
      for (final r in readings) {
        final map = r.toMap()..remove('id');
        await txn.insert('readings', map);
      }
    });
  }
}
