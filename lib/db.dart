import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

class Db {
  Db._();
  static final Db I = Db._();
  Database? _database;

  Future<Database> get _db async {
    _database ??= await openDatabase(
      join(await getDatabasesPath(), 'tahdeer.db'),
      version: 1,
      onConfigure: (d) async => d.execute('PRAGMA foreign_keys = ON'),
      onCreate: (d, _) async {
        await d.execute('CREATE TABLE users(id INTEGER PRIMARY KEY AUTOINCREMENT, email TEXT UNIQUE NOT NULL, password_hash TEXT NOT NULL, salt TEXT NOT NULL)');
        await d.execute('CREATE TABLE school(id INTEGER PRIMARY KEY CHECK(id = 1), name TEXT, director TEXT, email TEXT, phone TEXT, dial_iso TEXT)');
        await d.execute('CREATE TABLE classes(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT UNIQUE NOT NULL)');
        await d.execute('CREATE TABLE students(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, class_id INTEGER, FOREIGN KEY(class_id) REFERENCES classes(id) ON DELETE SET NULL)');
        await d.execute('CREATE TABLE attendance(id INTEGER PRIMARY KEY AUTOINCREMENT, day TEXT NOT NULL, student_id INTEGER NOT NULL, status INTEGER NOT NULL, UNIQUE(day, student_id), FOREIGN KEY(student_id) REFERENCES students(id) ON DELETE CASCADE)');
        await d.execute('CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT)');
      },
    );
    return _database!;
  }

  String _hash(String salt, String pw) =>
      sha256.convert(utf8.encode('$salt:$pw')).toString();

  // ---------- Settings / session ----------
  Future<String?> getSetting(String k) async {
    final r = await (await _db).query('settings', where: 'key = ?', whereArgs: [k]);
    return r.isEmpty ? null : r.first['value'] as String?;
  }

  Future<void> setSetting(String k, String? v) async {
    final d = await _db;
    if (v == null) {
      await d.delete('settings', where: 'key = ?', whereArgs: [k]);
    } else {
      await d.insert('settings', {'key': k, 'value': v}, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  Future<String?> session() => getSetting('session');

  // ---------- Auth ----------
  Future<bool> register(String email, String password) async {
    final d = await _db;
    final salt = base64Url.encode(List<int>.generate(16, (_) => Random.secure().nextInt(256)));
    try {
      await d.insert('users', {
        'email': email.toLowerCase(),
        'password_hash': _hash(salt, password),
        'salt': salt,
      });
      await setSetting('session', email.toLowerCase());
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> login(String email, String password) async {
    final rows = await (await _db).query('users', where: 'email = ?', whereArgs: [email.toLowerCase()]);
    if (rows.isEmpty) return false;
    final r = rows.first;
    if (_hash(r['salt'] as String, password) != r['password_hash']) return false;
    await setSetting('session', email.toLowerCase());
    return true;
  }

  // ---------- School ----------
  Future<Map<String, Object?>> getSchool() async {
    final r = await (await _db).query('school', where: 'id = 1');
    return r.isEmpty ? <String, Object?>{} : r.first;
  }

  Future<void> saveSchool(Map<String, Object?> m) async {
    await (await _db).insert('school', <String, Object?>{'id': 1, ...m}, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  // ---------- Classes ----------
  Future<List<Map<String, Object?>>> classes() async => (await _db).query('classes', orderBy: 'name');

  Future<bool> addClass(String name) async {
    try {
      await (await _db).insert('classes', {'name': name});
      return true;
    } catch (_) {
      return false;
    }
  }

  // ---------- Students ----------
  Future<List<Map<String, Object?>>> students() async => (await _db).rawQuery(
      'SELECT s.id, s.name, s.class_id, c.name AS class_name FROM students s LEFT JOIN classes c ON c.id = s.class_id ORDER BY s.name');

  Future<void> addStudents(List<String> names, int? classId) async {
    final d = await _db;
    await d.transaction((t) async {
      for (final n in names) {
        await t.insert('students', {'name': n, 'class_id': classId});
      }
    });
  }

  Future<void> deleteStudent(int id) async =>
      (await _db).delete('students', where: 'id = ?', whereArgs: [id]);

  // ---------- Attendance ----------
  Future<Map<int, int>> attendanceFor(String day) async {
    final rows = await (await _db).query('attendance', where: 'day = ?', whereArgs: [day]);
    return {for (final r in rows) (r['student_id'] as int): (r['status'] as int)};
  }

  Future<void> saveAttendance(String day, Map<int, int> statuses) async {
    final d = await _db;
    await d.transaction((t) async {
      for (final e in statuses.entries) {
        await t.delete('attendance', where: 'day = ? AND student_id = ?', whereArgs: [day, e.key]);
        if (e.value > 0) {
          await t.insert('attendance', {'day': day, 'student_id': e.key, 'status': e.value});
        }
      }
    });
  }

  Future<List<String>> attendanceDays() async {
    final rows = await (await _db).rawQuery('SELECT DISTINCT day FROM attendance ORDER BY day DESC');
    return rows.map((r) => r['day'] as String).toList();
  }

  Future<List<Map<String, Object?>>> dayReport(String day) async => (await _db).rawQuery(
      'SELECT s.name, c.name AS class_name, a.status FROM attendance a '
      'JOIN students s ON s.id = a.student_id LEFT JOIN classes c ON c.id = s.class_id '
      'WHERE a.day = ? ORDER BY s.name',
      [day]);
}
