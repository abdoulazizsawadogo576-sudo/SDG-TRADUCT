enum MediaType { image, video }

/// Photo ou vidéo. Un média peut exister localement (fichier dans le
/// stockage de l'application), à distance (Firebase Storage) ou les deux.
class MediaItem {
  final String id;
  final MediaType type;

  /// Chemin relatif au dossier de l'application (ex. media/products/x/y.jpg).
  final String? localPath;

  /// URL de téléchargement Firebase Storage, renseignée après envoi confirmé.
  final String? remoteUrl;

  /// Chemin de l'objet dans Firebase Storage.
  final String? storagePath;

  const MediaItem({
    required this.id,
    required this.type,
    this.localPath,
    this.remoteUrl,
    this.storagePath,
  });

  bool get isImage => type == MediaType.image;
  bool get isVideo => type == MediaType.video;
  bool get isUploaded => remoteUrl != null && storagePath != null;

  MediaItem copyWith({
    String? localPath,
    String? remoteUrl,
    String? storagePath,
    bool clearLocal = false,
  }) =>
      MediaItem(
        id: id,
        type: type,
        localPath: clearLocal ? null : (localPath ?? this.localPath),
        remoteUrl: remoteUrl ?? this.remoteUrl,
        storagePath: storagePath ?? this.storagePath,
      );

  /// Représentation locale (SQLite / sauvegarde).
  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.name,
        if (localPath != null) 'localPath': localPath,
        if (remoteUrl != null) 'url': remoteUrl,
        if (storagePath != null) 'storagePath': storagePath,
      };

  /// Représentation publiée (Firestore) : jamais de chemin local.
  Map<String, dynamic> toRemote() => {
        'id': id,
        'type': type.name,
        'url': remoteUrl,
        'storagePath': storagePath,
      };

  factory MediaItem.fromJson(Map<String, dynamic> j) => MediaItem(
        id: j['id'] as String,
        type: j['type'] == 'video' ? MediaType.video : MediaType.image,
        localPath: j['localPath'] as String?,
        remoteUrl: j['url'] as String?,
        storagePath: j['storagePath'] as String?,
      );
}
