import 'package:face_remember/src/common/models/person_model.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;

  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('face_remember.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    return await openDatabase(
      path,
      version: 2,
      onCreate: _createDB,
      onUpgrade: _onUpgrade,
      onOpen: _onOpen,
    );
  }

  Future<void> _createDB(Database db, int version) async {
    await db.execute('''
      CREATE TABLE people (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        post TEXT,
        category TEXT,
        phone TEXT,
        notes TEXT,
        image_path TEXT NOT NULL,
        embedding TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await _addColumnIfNotExists(db, 'people', 'post', 'TEXT');
    }
  }

  Future<void> _onOpen(Database db) async {
    await _addColumnIfNotExists(db, 'people', 'post', 'TEXT');
  }

  Future<void> _addColumnIfNotExists(
    Database db,
    String tableName,
    String columnName,
    String columnType,
  ) async {
    try {
      final info = await db.rawQuery('PRAGMA table_info($tableName)');
      final columnExists = info.any((col) => col['name'] == columnName);
      if (!columnExists) {
        await db.execute(
          'ALTER TABLE $tableName ADD COLUMN $columnName $columnType',
        );
      }
    } catch (e) {
      // Ignore if table not created yet or already altered
    }
  }

  Future<int> insertPerson(PersonModel person) async {
    final db = await instance.database;
    return await db.insert(
      'people',
      person.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<PersonModel>> getAllPeople() async {
    final db = await instance.database;
    final maps = await db.query('people', orderBy: 'id DESC');
    return maps.map((m) => PersonModel.fromMap(m)).toList();
  }

  Future<PersonModel?> getPersonById(int id) async {
    final db = await instance.database;
    final maps = await db.query('people', where: 'id = ?', whereArgs: [id]);
    if (maps.isNotEmpty) {
      return PersonModel.fromMap(maps.first);
    }
    return null;
  }

  Future<int> updatePerson(PersonModel person) async {
    final db = await instance.database;
    return await db.update(
      'people',
      person.toMap(),
      where: 'id = ?',
      whereArgs: [person.id],
    );
  }

  Future<int> deletePerson(int id) async {
    final db = await instance.database;
    return await db.delete('people', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> close() async {
    final db = await instance.database;
    db.close();
  }
}
