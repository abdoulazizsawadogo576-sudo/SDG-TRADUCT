import 'sync_meta.dart';

class ShopCategory {
  final String id;
  final String name;
  final int position;
  final int updatedAt;
  final bool deleted;
  final SyncMeta sync;

  const ShopCategory({
    required this.id,
    required this.name,
    required this.position,
    required this.updatedAt,
    this.deleted = false,
    this.sync = const SyncMeta(),
  });

  ShopCategory copyWith({
    String? name,
    int? position,
    int? updatedAt,
    bool? deleted,
    SyncMeta? sync,
  }) =>
      ShopCategory(
        id: id,
        name: name ?? this.name,
        position: position ?? this.position,
        updatedAt: updatedAt ?? this.updatedAt,
        deleted: deleted ?? this.deleted,
        sync: sync ?? this.sync,
      );

  Map<String, Object?> toRow() => {
        'id': id,
        'name': name,
        'position': position,
        'updated_at': updatedAt,
        'deleted': deleted ? 1 : 0,
        ...sync.toRow(),
      };

  factory ShopCategory.fromRow(Map<String, Object?> r) => ShopCategory(
        id: r['id'] as String,
        name: r['name'] as String,
        position: r['position'] as int,
        updatedAt: r['updated_at'] as int,
        deleted: (r['deleted'] as int? ?? 0) == 1,
        sync: SyncMeta.fromRow(r),
      );

  /// Données publiées (sans métadonnées de synchronisation).
  Map<String, dynamic> toRemote() => {
        'id': id,
        'name': name,
        'position': position,
        'updatedAt': updatedAt,
        'deleted': deleted,
      };

  factory ShopCategory.fromRemote(Map<String, dynamic> d) => ShopCategory(
        id: d['id'] as String,
        name: (d['name'] as String?) ?? 'Sans nom',
        position: (d['position'] as num?)?.toInt() ?? 0,
        updatedAt: (d['updatedAt'] as num?)?.toInt() ?? 0,
        deleted: d['deleted'] == true,
        sync: SyncMeta.clean((d['rev'] as num?)?.toInt() ?? 0),
      );
}
