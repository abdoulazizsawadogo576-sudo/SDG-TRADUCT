import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../database/catalog_repository.dart';
import '../models/category.dart';
import '../models/media_item.dart';
import '../models/product.dart';
import '../services/media_service.dart';
import '../utils/formatters.dart';

class CatalogStats {
  final int products;
  final int categories;
  final int inStock;
  final int preorder;
  final int unavailable;
  const CatalogStats(this.products, this.categories, this.inStock,
      this.preorder, this.unavailable);
}

class CatalogProvider extends ChangeNotifier {
  final CatalogRepository repo;
  final MediaService media;
  static const _uuid = Uuid();

  CatalogProvider(this.repo, this.media);

  List<ShopCategory> _categories = const [];
  List<Product> _products = const [];
  bool _loaded = false;

  List<ShopCategory> get categories => _categories;
  List<Product> get products => _products;
  bool get loaded => _loaded;

  Future<void> load() async {
    _categories = await repo.categories();
    _products = await repo.products();
    _loaded = true;
    notifyListeners();
  }

  ShopCategory? categoryById(String? id) {
    if (id == null) return null;
    for (final c in _categories) {
      if (c.id == id) return c;
    }
    return null;
  }

  Product? productById(String id) {
    for (final p in _products) {
      if (p.id == id) return p;
    }
    return null;
  }

  CatalogStats get stats => CatalogStats(
        _products.length,
        _categories.length,
        _products.where((p) => p.availability == Availability.inStock).length,
        _products.where((p) => p.availability == Availability.preorder).length,
        _products
            .where((p) => p.availability == Availability.unavailable)
            .length,
      );

  List<Product> get latest {
    final l = [..._products]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return l.take(5).toList();
  }

  /// Filtrage boutique / administration.
  List<Product> filter({String query = '', String? categoryId}) {
    final q = normalizeForSearch(query.trim());
    return _products.where((p) {
      if (categoryId != null && p.categoryId != categoryId) return false;
      if (q.isEmpty) return true;
      final cat = categoryById(p.categoryId)?.name ?? '';
      final hay = normalizeForSearch(
          '${p.name} ${p.description} $cat ${p.specs.map((s) => '${s.label} ${s.value}').join(' ')}');
      return q.split(RegExp(r'\s+')).every(hay.contains);
    }).toList();
  }

  /// Catégories contenant au moins un produit (affichées aux clients).
  List<ShopCategory> get nonEmptyCategories {
    final used = _products.map((p) => p.categoryId).toSet();
    return _categories.where((c) => used.contains(c.id)).toList();
  }

  int productCount(String categoryId) =>
      _products.where((p) => p.categoryId == categoryId).length;

  // ------------------------------------------------------------- Catégories

  Future<String?> createCategory(String name) async {
    if (await repo.categoryNameExists(name)) {
      return 'Une catégorie porte déjà ce nom.';
    }
    await repo.createCategory(_uuid.v4(), name);
    await load();
    return null;
  }

  Future<String?> renameCategory(String id, String name) async {
    if (await repo.categoryNameExists(name, exceptId: id)) {
      return 'Une catégorie porte déjà ce nom.';
    }
    await repo.renameCategory(id, name);
    await load();
    return null;
  }

  /// [newIndex] est la position finale (après retrait de l'élément).
  Future<void> reorderCategories(int oldIndex, int newIndex) async {
    final list = [..._categories];
    final item = list.removeAt(oldIndex);
    list.insert(newIndex.clamp(0, list.length), item);
    _categories = list; // retour visuel immédiat
    notifyListeners();
    await repo.reorderCategories(list.map((c) => c.id).toList());
    await load();
  }

  Future<void> deleteCategory(String id, {String? reassignTo}) async {
    await repo.deleteCategory(id, reassignTo: reassignTo);
    await load();
  }

  // --------------------------------------------------------------- Produits

  String newProductId() => _uuid.v4();

  Future<MediaItem> importMedia(String productId, File file, MediaType type) =>
      media.importFile(file, type: type, folder: 'products/$productId');

  /// Enregistre le produit. [discardedMedia] : médias retirés dans le
  /// formulaire, dont les fichiers locaux sont supprimés.
  Future<Product> saveProduct(Product p,
      {List<MediaItem> discardedMedia = const []}) async {
    final saved = await repo.saveProduct(p);
    for (final m in discardedMedia) {
      await media.deleteLocal(m);
    }
    await load();
    return saved;
  }

  Future<void> deleteProduct(Product p) async {
    await repo.deleteProduct(p.id);
    await media.deleteFolder('products/${p.id}');
    await load();
  }
}
