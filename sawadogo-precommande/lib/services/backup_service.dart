import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../database/catalog_repository.dart';
import '../models/media_item.dart';
import '../models/product.dart';
import '../models/shop_settings.dart';
import 'media_service.dart';

class BackupException implements Exception {
  final String message;
  const BackupException(this.message);
  @override
  String toString() => message;
}

class BackupInfo {
  final DateTime createdAt;
  final int products;
  final int categories;
  const BackupInfo(this.createdAt, this.products, this.categories);
}

/// Sauvegarde manuelle complète (données + photos + vidéos) dans un
/// fichier ZIP, et restauration.
class BackupService {
  static const format = 'sawadogo-precommande-backup';
  static const formatVersion = 1;

  final CatalogRepository repo;
  final MediaService media;
  final Future<Directory> Function() _tempDir;

  BackupService(this.repo, this.media, {Future<Directory> Function()? tempDir})
      : _tempDir = tempDir ?? getTemporaryDirectory;

  Iterable<MediaItem> _referencedMedia(
      List<Product> products, ShopSettings s) sync* {
    for (final pr in products) {
      yield* pr.media;
    }
    if (s.logo != null) yield s.logo!;
    if (s.banner != null) yield s.banner!;
  }

  /// Crée le fichier de sauvegarde et retourne son chemin.
  Future<File> createBackup() async {
    final data = await repo.exportAll();
    final products = await repo.products(includeDeleted: true);
    final settings = await repo.settings();
    final now = DateTime.now();
    final payload = {
      'format': format,
      'version': formatVersion,
      'createdAt': now.toIso8601String(),
      ...data,
    };

    final dir = await _tempDir();
    final name =
        'sawadogo-sauvegarde-${DateFormat('yyyyMMdd-HHmm').format(now)}.zip';
    final path = p.join(dir.path, name);
    final enc = ZipFileEncoder();
    enc.create(path);
    try {
      enc.addArchiveFile(
          ArchiveFile.string('backup.json', jsonEncode(payload)));
      final added = <String>{};
      for (final m in _referencedMedia(products, settings)) {
        final f = media.localFile(m);
        if (f == null || !added.add(m.localPath!)) continue;
        await enc.addFile(f, p.posix.joinAll(p.split(m.localPath!)));
      }
    } finally {
      await enc.close();
    }
    return File(path);
  }

  Archive _open(File zip) {
    try {
      return ZipDecoder().decodeStream(InputFileStream(zip.path));
    } catch (_) {
      throw const BackupException('Fichier illisible : ce n\'est pas une '
          'sauvegarde Sawadogo Précommande valide.');
    }
  }

  Map<String, dynamic> _readPayload(Archive archive) {
    final f = archive.findFile('backup.json');
    if (f == null) {
      throw const BackupException('Sauvegarde invalide : backup.json absent.');
    }
    final Map<String, dynamic> j;
    try {
      j = jsonDecode(utf8.decode(f.readBytes() ?? const []))
          as Map<String, dynamic>;
    } catch (_) {
      throw const BackupException('Sauvegarde corrompue.');
    }
    if (j['format'] != format) {
      throw const BackupException('Ce fichier n\'est pas une sauvegarde de '
          'Sawadogo Précommande.');
    }
    if ((j['version'] as num? ?? 0) > formatVersion) {
      throw const BackupException('Sauvegarde créée par une version plus '
          'récente de l\'application. Mettez l\'application à jour.');
    }
    return j;
  }

  Future<BackupInfo> inspect(File zip) async {
    final j = _readPayload(_open(zip));
    final products =
        ((j['products'] as List?) ?? []).where((e) => (e as Map)['deleted'] != 1);
    return BackupInfo(
      DateTime.tryParse(j['createdAt'] as String? ?? '') ?? DateTime(2000),
      products.length,
      ((j['categories'] as List?) ?? [])
          .where((e) => (e as Map)['deleted'] != 1)
          .length,
    );
  }

  /// Restaure : remplace toutes les données locales par celles du fichier.
  Future<void> restore(File zip) async {
    final archive = _open(zip);
    final j = _readPayload(archive);
    for (final f in archive.files) {
      if (!f.isFile || !f.name.startsWith('media/')) continue;
      // `resolve` refuse tout chemin sortant du dossier (zip slip).
      final out = File(media.resolve(f.name));
      await out.parent.create(recursive: true);
      final bytes = f.readBytes();
      if (bytes != null) await out.writeAsBytes(bytes, flush: true);
    }
    await repo.importAll(j);
    await cleanupUnreferencedFiles();
  }

  /// Supprime les fichiers de médias qui ne sont plus utilisés.
  Future<int> cleanupUnreferencedFiles() async {
    final products = await repo.products(includeDeleted: true);
    final settings = await repo.settings();
    final keep = _referencedMedia(products, settings)
        .map((m) => m.localPath)
        .whereType<String>()
        .map(media.resolve)
        .toSet();
    final dir = Directory(media.resolve('media'));
    if (!await dir.exists()) return 0;
    var removed = 0;
    await for (final e in dir.list(recursive: true)) {
      if (e is File && !keep.contains(p.normalize(e.path))) {
        await e.delete();
        removed++;
      }
    }
    return removed;
  }
}
