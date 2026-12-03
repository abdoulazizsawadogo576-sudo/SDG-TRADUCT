import 'dart:io';

import 'package:sawadogo_precommande/database/app_database.dart';
import 'package:sawadogo_precommande/database/catalog_repository.dart';
import 'package:sawadogo_precommande/providers/catalog_provider.dart';
import 'package:sawadogo_precommande/services/backup_service.dart';
import 'package:sawadogo_precommande/services/media_service.dart';
import 'package:sawadogo_precommande/services/sync_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fake_remote_gateway.dart';

/// Un « téléphone » complet : base SQLite en mémoire, dossier de médias
/// temporaire et client du faux serveur.
class TestDevice {
  final AppDatabase db;
  final CatalogRepository repo;
  final MediaService media;
  final FakeRemoteGateway remote;
  final SyncService sync;
  final CatalogProvider catalog;
  final BackupService backup;
  final Directory dir;

  TestDevice._(this.db, this.repo, this.media, this.remote, this.sync,
      this.catalog, this.backup, this.dir);

  static int _n = 0;

  static Future<TestDevice> create(FakeServer server, {String? user}) async {
    sqfliteFfiInit();
    final dir = await Directory.systemTemp.createTemp('sawadogo_test_');
    final db = await AppDatabase.open(
        factory: databaseFactoryFfi,
        path: 'file:device${_n++}?mode=memory&cache=shared');
    final repo = CatalogRepository(db);
    final media = await MediaService.create(root: dir);
    final remote = FakeRemoteGateway(server, userId: user);
    final sync = SyncService(repo, remote, media);
    final catalog = CatalogProvider(repo, media);
    await catalog.load();
    final backup = BackupService(repo, media, tempDir: () async => dir);
    return TestDevice._(db, repo, media, remote, sync, catalog, backup, dir);
  }

  /// Crée un faux fichier image (le contenu importe peu pour la synchro).
  Future<File> fakeImage(String name) async {
    final f = File('${dir.path}/$name');
    await f.writeAsBytes(List.generate(256, (i) => i));
    return f;
  }

  Future<void> dispose() async {
    await db.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  }
}
