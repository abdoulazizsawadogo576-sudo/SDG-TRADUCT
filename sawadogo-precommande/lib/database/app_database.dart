import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../utils/constants.dart';

/// Base SQLite locale : source de vérité sur l'appareil, fonctionne hors ligne.
class AppDatabase {
  static const int schemaVersion = 1;
  static const String fileName = 'sawadogo_precommande.db';

  final Database db;
  AppDatabase._(this.db);

  static const _syncColumns = '''
    dirty INTEGER NOT NULL DEFAULT 1,
    remote_rev INTEGER NOT NULL DEFAULT 0,
    local_version INTEGER NOT NULL DEFAULT 1,
    sync_error TEXT,
    conflict_remote TEXT
  ''';

  /// [factory] et [path] permettent d'utiliser une base en mémoire en test.
  static Future<AppDatabase> open({
    DatabaseFactory? factory,
    String? path,
  }) async {
    final f = factory ?? databaseFactory;
    final dbPath = path ?? p.join(await f.getDatabasesPath(), fileName);
    final db = await f.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = OFF');
        },
        onCreate: (db, version) async {
          await _createSchema(db);
          await _seed(db);
        },
      ),
    );
    return AppDatabase._(db);
  }

  static Future<void> _createSchema(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE categories (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        position INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted INTEGER NOT NULL DEFAULT 0,
        $_syncColumns
      )''');
    await db.execute('''
      CREATE TABLE products (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        description TEXT NOT NULL DEFAULT '',
        specs TEXT NOT NULL DEFAULT '[]',
        price INTEGER NOT NULL,
        category_id TEXT,
        availability TEXT NOT NULL,
        media TEXT NOT NULL DEFAULT '[]',
        main_media_id TEXT,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        deleted INTEGER NOT NULL DEFAULT 0,
        $_syncColumns
      )''');
    await db.execute(
        'CREATE INDEX idx_products_category ON products(category_id)');
    await db.execute('CREATE INDEX idx_products_dirty ON products(dirty)');
    await db.execute('''
      CREATE TABLE settings (
        id TEXT PRIMARY KEY,
        data TEXT NOT NULL,
        $_syncColumns
      )''');
    await db.execute('''
      CREATE TABLE meta (
        key TEXT PRIMARY KEY,
        value TEXT
      )''');
  }

  /// Identifiant stable dérivé du nom : la même catégorie par défaut créée
  /// sur deux appareils a le même identifiant (pas de doublon au cloud).
  static String defaultCategoryId(String name) {
    const from = 'àâäéèêëîïôöùûüç';
    const to = 'aaaeeeeiioouuuc';
    final b = StringBuffer();
    for (final ch in name.toLowerCase().split('')) {
      final i = from.indexOf(ch);
      b.write(i >= 0 ? to[i] : ch);
    }
    final slug = b
        .toString()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-|-$'), '');
    return 'cat-$slug';
  }

  static Future<void> _seed(DatabaseExecutor db) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    var i = 0;
    for (final name in AppConstants.defaultCategories) {
      await db.insert('categories', {
        'id': defaultCategoryId(name),
        'name': name,
        'position': i++,
        'updated_at': now,
        'deleted': 0,
        'dirty': 1,
        'remote_rev': 0,
        'local_version': 1,
      });
    }
  }

  Future<void> close() => db.close();
}
