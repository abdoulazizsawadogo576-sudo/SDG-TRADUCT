import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../models/media_item.dart';

/// Stockage local organisé des médias :
///   `documents/media/products/{idProduit}/{idMedia}.jpg`
///   `documents/media/branding/{idMedia}.jpg`
class MediaService {
  final Directory _root;
  MediaService._(this._root);

  static Future<MediaService> create({Directory? root}) async {
    final base = root ?? await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(base.path, 'media'));
    await dir.create(recursive: true);
    return MediaService._(base);
  }

  Directory get rootDir => _root;

  static const _uuid = Uuid();

  static String extensionOf(String path, MediaType type) {
    final ext = p.extension(path).toLowerCase().replaceFirst('.', '');
    if (ext.isNotEmpty && ext.length <= 5) return ext;
    return type == MediaType.image ? 'jpg' : 'mp4';
  }

  static String contentTypeFor(String path) {
    switch (p.extension(path).toLowerCase()) {
      case '.png':
        return 'image/png';
      case '.webp':
        return 'image/webp';
      case '.gif':
        return 'image/gif';
      case '.heic':
        return 'image/heic';
      case '.jpg':
      case '.jpeg':
        return 'image/jpeg';
      case '.mov':
        return 'video/quicktime';
      case '.3gp':
        return 'video/3gpp';
      case '.webm':
        return 'video/webm';
      case '.mkv':
        return 'video/x-matroska';
      default:
        return 'video/mp4';
    }
  }

  /// Copie un fichier choisi dans la galerie vers le stockage de l'appli.
  Future<MediaItem> importFile(
    File source, {
    required MediaType type,
    required String folder,
  }) async {
    final id = _uuid.v4();
    final ext = extensionOf(source.path, type);
    final rel = p.join('media', folder, '$id.$ext');
    final dest = File(p.join(_root.path, rel));
    await dest.parent.create(recursive: true);
    await source.copy(dest.path);
    return MediaItem(id: id, type: type, localPath: rel);
  }

  File? localFile(MediaItem m) {
    if (m.localPath == null) return null;
    final f = File(resolve(m.localPath!));
    return f.existsSync() ? f : null;
  }

  String resolve(String relativePath) {
    final full = p.normalize(p.join(_root.path, relativePath));
    // Sécurité : jamais en dehors du dossier de l'application.
    if (!p.isWithin(_root.path, full)) {
      throw ArgumentError('Chemin de média invalide : $relativePath');
    }
    return full;
  }

  Future<void> deleteLocal(MediaItem m) async {
    final f = localFile(m);
    if (f != null) {
      try {
        await f.delete();
      } catch (_) {/* fichier déjà supprimé */}
    }
  }

  Future<void> deleteFolder(String folder) async {
    final d = Directory(resolve(p.join('media', folder)));
    if (await d.exists()) await d.delete(recursive: true);
  }

  /// Chemin dans Firebase Storage pour un média de produit.
  static String productStoragePath(String productId, MediaItem m) =>
      'products/$productId/${m.id}.${extensionOf(m.localPath ?? '', m.type)}';

  static String brandingStoragePath(String name, MediaItem m) =>
      'branding/$name-${m.id}.${extensionOf(m.localPath ?? '', m.type)}';
}
