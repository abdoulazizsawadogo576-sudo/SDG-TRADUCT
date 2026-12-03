import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../models/category.dart';
import '../models/product.dart';
import '../models/shop_settings.dart';
import '../models/sync_meta.dart';
import 'app_database.dart';

/// Accès aux données locales. Toutes les écritures « utilisateur » marquent
/// l'enregistrement comme modifié (dirty) pour la prochaine synchronisation.
class CatalogRepository {
  final AppDatabase _app;
  CatalogRepository(this._app);

  Database get _db => _app.db;
  int get _now => DateTime.now().millisecondsSinceEpoch;

  // ---------------------------------------------------------------- Catégories

  Future<List<ShopCategory>> categories({bool includeDeleted = false}) async {
    final rows = await _db.query(
      'categories',
      where: includeDeleted ? null : 'deleted = 0',
      orderBy: 'position ASC, name COLLATE NOCASE ASC',
    );
    return rows.map(ShopCategory.fromRow).toList();
  }

  Future<ShopCategory?> category(String id) async {
    final rows = await _db.query('categories', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : ShopCategory.fromRow(rows.first);
  }

  Future<bool> categoryNameExists(String name, {String? exceptId}) async {
    final rows = await _db.query(
      'categories',
      where: 'deleted = 0 AND lower(name) = lower(?)'
          '${exceptId != null ? ' AND id != ?' : ''}',
      whereArgs: [name.trim(), ?exceptId],
    );
    return rows.isNotEmpty;
  }

  Future<ShopCategory> createCategory(String id, String name) async {
    final maxPos = Sqflite.firstIntValue(await _db.rawQuery(
            'SELECT MAX(position) FROM categories WHERE deleted = 0')) ??
        -1;
    final c = ShopCategory(
      id: id,
      name: name.trim(),
      position: maxPos + 1,
      updatedAt: _now,
    );
    await _db.insert('categories', c.toRow(),
        conflictAlgorithm: ConflictAlgorithm.abort);
    return c;
  }

  Future<void> renameCategory(String id, String name) async {
    final c = await category(id);
    if (c == null) return;
    await _db.update(
      'categories',
      c.copyWith(name: name.trim(), updatedAt: _now, sync: c.sync.touched())
          .toRow(),
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Enregistre un nouvel ordre ; seules les catégories déplacées sont
  /// marquées modifiées.
  Future<void> reorderCategories(List<String> orderedIds) async {
    await _db.transaction((txn) async {
      for (var i = 0; i < orderedIds.length; i++) {
        final rows = await txn
            .query('categories', where: 'id = ?', whereArgs: [orderedIds[i]]);
        if (rows.isEmpty) continue;
        final c = ShopCategory.fromRow(rows.first);
        if (c.position == i) continue;
        await txn.update(
          'categories',
          c.copyWith(position: i, updatedAt: _now, sync: c.sync.touched())
              .toRow(),
          where: 'id = ?',
          whereArgs: [c.id],
        );
      }
    });
  }

  Future<int> countProductsInCategory(String categoryId) async =>
      Sqflite.firstIntValue(await _db.rawQuery(
          'SELECT COUNT(*) FROM products WHERE deleted = 0 AND category_id = ?',
          [categoryId])) ??
      0;

  /// Supprime une catégorie sans jamais supprimer ses produits : ils sont
  /// réaffectés à [reassignTo] (ou laissés sans catégorie si null).
  Future<void> deleteCategory(String id, {String? reassignTo}) async {
    if (reassignTo == id) {
      throw ArgumentError('Impossible de réaffecter vers la même catégorie.');
    }
    await _db.transaction((txn) async {
      final products = await txn.query('products',
          where: 'deleted = 0 AND category_id = ?', whereArgs: [id]);
      for (final r in products) {
        final p = Product.fromRow(r);
        await txn.update(
          'products',
          p
              .copyWith(
                categoryId: reassignTo,
                clearCategory: reassignTo == null,
                updatedAt: _now,
                sync: p.sync.touched(),
              )
              .toRow(),
          where: 'id = ?',
          whereArgs: [p.id],
        );
      }
      final rows =
          await txn.query('categories', where: 'id = ?', whereArgs: [id]);
      if (rows.isEmpty) return;
      final c = ShopCategory.fromRow(rows.first);
      await txn.update(
        'categories',
        c.copyWith(deleted: true, updatedAt: _now, sync: c.sync.touched())
            .toRow(),
        where: 'id = ?',
        whereArgs: [id],
      );
    });
  }

  // ------------------------------------------------------------------ Produits

  Future<List<Product>> products({bool includeDeleted = false}) async {
    final rows = await _db.query(
      'products',
      where: includeDeleted ? null : 'deleted = 0',
      orderBy: 'created_at DESC',
    );
    return rows.map(Product.fromRow).toList();
  }

  Future<Product?> product(String id) async {
    final rows = await _db.query('products', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : Product.fromRow(rows.first);
  }

  /// Crée ou met à jour un produit saisi par l'administrateur.
  Future<Product> saveProduct(Product p) async {
    final existing = await product(p.id);
    final saved = p.copyWith(
      updatedAt: _now,
      sync: existing == null ? const SyncMeta() : existing.sync.touched(),
    );
    await _db.insert('products', saved.toRow(),
        conflictAlgorithm: ConflictAlgorithm.replace);
    return saved;
  }

  /// Suppression : marque le produit supprimé ; la suppression est propagée
  /// au cloud lors de la synchronisation, puis l'enregistrement est purgé.
  Future<void> deleteProduct(String id) async {
    final p = await product(id);
    if (p == null) return;
    await _db.update(
      'products',
      p
          .copyWith(
              deleted: true, media: const [], updatedAt: _now,
              sync: p.sync.touched())
          .toRow(),
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // ---------------------------------------------------------------- Paramètres

  Future<ShopSettings> settings() async {
    final rows = await _db.query('settings',
        where: 'id = ?', whereArgs: [ShopSettings.docId]);
    if (rows.isEmpty) return ShopSettings.defaults();
    final r = rows.first;
    return ShopSettings.fromJson(
      jsonDecode(r['data'] as String) as Map<String, dynamic>,
      sync: SyncMeta.fromRow(r),
    );
  }

  Future<ShopSettings> saveSettings(ShopSettings s) async {
    final rows = await _db.query('settings',
        where: 'id = ?', whereArgs: [ShopSettings.docId]);
    final sync = rows.isEmpty
        ? const SyncMeta()
        : SyncMeta.fromRow(rows.first).touched();
    final saved = s.copyWith(updatedAt: _now, sync: sync);
    await writeSettingsRow(saved);
    return saved;
  }

  /// Écriture brute (synchronisation / restauration).
  Future<void> writeSettingsRow(ShopSettings s, {DatabaseExecutor? exec}) =>
      (exec ?? _db).insert(
        'settings',
        {
          'id': ShopSettings.docId,
          'data': jsonEncode(s.toJson()),
          ...s.sync.toRow(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

  // ----------------------------------------------- Accès bas niveau (sync)

  Future<List<ShopCategory>> dirtyCategories() async => (await _db
          .query('categories', where: 'dirty = 1 AND conflict_remote IS NULL'))
      .map(ShopCategory.fromRow)
      .toList();

  Future<List<Product>> dirtyProducts() async => (await _db
          .query('products', where: 'dirty = 1 AND conflict_remote IS NULL'))
      .map(Product.fromRow)
      .toList();

  Future<void> writeCategoryRow(ShopCategory c) => _db.insert(
      'categories', c.toRow(),
      conflictAlgorithm: ConflictAlgorithm.replace);

  Future<void> writeProductRow(Product p) => _db.insert('products', p.toRow(),
      conflictAlgorithm: ConflictAlgorithm.replace);

  Future<void> purgeCategory(String id) =>
      _db.delete('categories', where: 'id = ?', whereArgs: [id]);

  Future<void> purgeProduct(String id) =>
      _db.delete('products', where: 'id = ?', whereArgs: [id]);

  /// Met à jour uniquement les colonnes de synchronisation.
  Future<void> updateSyncColumns(
      String table, String id, Map<String, Object?> values) {
    assert(const {'categories', 'products', 'settings'}.contains(table));
    return _db.update(table, values, where: 'id = ?', whereArgs: [id]);
  }

  Future<SyncCounts> syncCounts() async {
    Future<int> count(String sql) async =>
        Sqflite.firstIntValue(await _db.rawQuery(sql)) ?? 0;
    var pending = 0, errors = 0, conflicts = 0;
    for (final t in const ['categories', 'products', 'settings']) {
      pending += await count('SELECT COUNT(*) FROM $t WHERE dirty = 1');
      errors += await count(
          'SELECT COUNT(*) FROM $t WHERE sync_error IS NOT NULL');
      conflicts += await count(
          'SELECT COUNT(*) FROM $t WHERE conflict_remote IS NOT NULL');
    }
    return SyncCounts(pending: pending, errors: errors, conflicts: conflicts);
  }

  // ---------------------------------------------------------------------- Meta

  Future<String?> getMeta(String key) async {
    final rows =
        await _db.query('meta', where: 'key = ?', whereArgs: [key], limit: 1);
    return rows.isEmpty ? null : rows.first['value'] as String?;
  }

  Future<void> setMeta(String key, String? value) => _db.insert(
      'meta', {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace);

  // ------------------------------------------------------ Sauvegarde complète

  Future<Map<String, dynamic>> exportAll() async => {
        'categories': await _db.query('categories'),
        'products': await _db.query('products'),
        'settings': await _db.query('settings'),
      };

  /// Remplace tout le contenu local dans une transaction unique.
  Future<void> importAll(Map<String, dynamic> data) async {
    List<Map<String, Object?>> rows(String k) => ((data[k] as List?) ?? [])
        .map((e) => Map<String, Object?>.from(e as Map))
        .toList();
    final cats = rows('categories').map(ShopCategory.fromRow).toList();
    final prods = rows('products').map(Product.fromRow).toList();
    final sets = rows('settings');
    await _db.transaction((txn) async {
      await txn.delete('categories');
      await txn.delete('products');
      await txn.delete('settings');
      for (final c in cats) {
        await txn.insert('categories', c.toRow());
      }
      for (final p in prods) {
        await txn.insert('products', p.toRow());
      }
      for (final s in sets) {
        await txn.insert('settings', {
          'id': s['id'],
          'data': s['data'],
          ...SyncMeta.fromRow(s).toRow(),
        });
      }
      // Forcer une relecture complète du cloud à la prochaine synchro.
      await txn.delete('meta', where: "key LIKE 'pull_cursor_%'");
    });
  }
}

class SyncCounts {
  final int pending;
  final int errors;
  final int conflicts;
  const SyncCounts({this.pending = 0, this.errors = 0, this.conflicts = 0});
}
