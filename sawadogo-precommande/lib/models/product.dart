import 'dart:convert';

import 'media_item.dart';
import 'sync_meta.dart';

enum Availability { inStock, preorder, unavailable }

extension AvailabilityLabel on Availability {
  String get label => switch (this) {
        Availability.inStock => 'Disponible',
        Availability.preorder => 'Sur précommande',
        Availability.unavailable => 'Indisponible',
      };

  String get code => switch (this) {
        Availability.inStock => 'in_stock',
        Availability.preorder => 'preorder',
        Availability.unavailable => 'unavailable',
      };

  static Availability fromCode(String? c) => switch (c) {
        'in_stock' => Availability.inStock,
        'unavailable' => Availability.unavailable,
        _ => Availability.preorder,
      };
}

/// Caractéristique technique (ex. « Mémoire » : « 256 Go »).
class Spec {
  final String label;
  final String value;
  const Spec(this.label, this.value);

  Map<String, dynamic> toJson() => {'label': label, 'value': value};
  factory Spec.fromJson(Map<String, dynamic> j) =>
      Spec((j['label'] ?? '').toString(), (j['value'] ?? '').toString());
}

class Product {
  final String id;
  final String name;
  final String description;
  final List<Spec> specs;
  final int price;
  final String? categoryId;
  final Availability availability;
  final List<MediaItem> media;
  final String? mainMediaId;
  final int createdAt;
  final int updatedAt;
  final bool deleted;
  final SyncMeta sync;

  const Product({
    required this.id,
    required this.name,
    this.description = '',
    this.specs = const [],
    required this.price,
    this.categoryId,
    this.availability = Availability.preorder,
    this.media = const [],
    this.mainMediaId,
    required this.createdAt,
    required this.updatedAt,
    this.deleted = false,
    this.sync = const SyncMeta(),
  });

  List<MediaItem> get images => media.where((m) => m.isImage).toList();
  MediaItem? get video {
    for (final m in media) {
      if (m.isVideo) return m;
    }
    return null;
  }

  /// Image principale : celle choisie, sinon la première photo.
  MediaItem? get mainImage {
    final imgs = images;
    if (imgs.isEmpty) return null;
    for (final m in imgs) {
      if (m.id == mainMediaId) return m;
    }
    return imgs.first;
  }

  /// Photos avec l'image principale en premier.
  List<MediaItem> get orderedImages {
    final main = mainImage;
    if (main == null) return const [];
    return [main, ...images.where((m) => m.id != main.id)];
  }

  Product copyWith({
    String? name,
    String? description,
    List<Spec>? specs,
    int? price,
    String? categoryId,
    bool clearCategory = false,
    Availability? availability,
    List<MediaItem>? media,
    String? mainMediaId,
    int? updatedAt,
    bool? deleted,
    SyncMeta? sync,
  }) =>
      Product(
        id: id,
        name: name ?? this.name,
        description: description ?? this.description,
        specs: specs ?? this.specs,
        price: price ?? this.price,
        categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
        availability: availability ?? this.availability,
        media: media ?? this.media,
        mainMediaId: mainMediaId ?? this.mainMediaId,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        deleted: deleted ?? this.deleted,
        sync: sync ?? this.sync,
      );

  Map<String, Object?> toRow() => {
        'id': id,
        'name': name,
        'description': description,
        'specs': jsonEncode(specs.map((s) => s.toJson()).toList()),
        'price': price,
        'category_id': categoryId,
        'availability': availability.code,
        'media': jsonEncode(media.map((m) => m.toJson()).toList()),
        'main_media_id': mainMediaId,
        'created_at': createdAt,
        'updated_at': updatedAt,
        'deleted': deleted ? 1 : 0,
        ...sync.toRow(),
      };

  factory Product.fromRow(Map<String, Object?> r) => Product(
        id: r['id'] as String,
        name: r['name'] as String,
        description: (r['description'] as String?) ?? '',
        specs: (jsonDecode((r['specs'] as String?) ?? '[]') as List)
            .map((e) => Spec.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        price: r['price'] as int,
        categoryId: r['category_id'] as String?,
        availability: AvailabilityLabel.fromCode(r['availability'] as String?),
        media: (jsonDecode((r['media'] as String?) ?? '[]') as List)
            .map((e) => MediaItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        mainMediaId: r['main_media_id'] as String?,
        createdAt: r['created_at'] as int,
        updatedAt: r['updated_at'] as int,
        deleted: (r['deleted'] as int? ?? 0) == 1,
        sync: SyncMeta.fromRow(r),
      );

  /// Données publiées : uniquement les médias déjà envoyés.
  Map<String, dynamic> toRemote() => {
        'id': id,
        'name': name,
        'description': description,
        'specs': specs.map((s) => s.toJson()).toList(),
        'price': price,
        'categoryId': categoryId,
        'availability': availability.code,
        'media':
            media.where((m) => m.isUploaded).map((m) => m.toRemote()).toList(),
        'mainMediaId': mainMediaId,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
        'deleted': deleted,
      };

  factory Product.fromRemote(Map<String, dynamic> d) => Product(
        id: d['id'] as String,
        name: (d['name'] as String?) ?? 'Sans nom',
        description: (d['description'] as String?) ?? '',
        specs: ((d['specs'] as List?) ?? const [])
            .map((e) => Spec.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        price: (d['price'] as num?)?.toInt() ?? 0,
        categoryId: d['categoryId'] as String?,
        availability: AvailabilityLabel.fromCode(d['availability'] as String?),
        media: ((d['media'] as List?) ?? const [])
            .map((e) => MediaItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        mainMediaId: d['mainMediaId'] as String?,
        createdAt: (d['createdAt'] as num?)?.toInt() ?? 0,
        updatedAt: (d['updatedAt'] as num?)?.toInt() ?? 0,
        deleted: d['deleted'] == true,
        sync: SyncMeta.clean((d['rev'] as num?)?.toInt() ?? 0),
      );
}
