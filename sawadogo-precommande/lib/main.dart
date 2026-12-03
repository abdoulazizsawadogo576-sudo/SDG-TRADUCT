import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'database/app_database.dart';
import 'database/catalog_repository.dart';
import 'providers/admin_session_provider.dart';
import 'providers/app_services.dart';
import 'providers/catalog_provider.dart';
import 'providers/settings_provider.dart';
import 'providers/sync_provider.dart';
import 'services/admin_auth_service.dart';
import 'services/backup_service.dart';
import 'services/cloud_auth_service.dart';
import 'services/firebase_bootstrap.dart';
import 'services/firebase_remote_gateway.dart';
import 'services/media_service.dart';
import 'services/sync_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations(
      [DeviceOrientation.portraitUp, DeviceOrientation.portraitDown]);
  await initializeDateFormatting('fr_FR');
  Intl.defaultLocale = 'fr_FR';

  await FirebaseBootstrap.init();

  final db = await AppDatabase.open();
  final repo = CatalogRepository(db);
  final media = await MediaService.create();
  final remote = FirebaseRemoteGateway();
  final sync = SyncService(repo, remote, media);
  final services = AppServices(
    repo: repo,
    media: media,
    remote: remote,
    sync: sync,
    adminAuth: AdminAuthService(FlutterSecureStore()),
    cloudAuth: CloudAuthService(),
    backup: BackupService(repo, media),
  );

  final settings = SettingsProvider(repo, media);
  final catalog = CatalogProvider(repo, media);
  await Future.wait([settings.load(), catalog.load()]);

  final syncProvider = SyncProvider(
    sync: sync,
    repo: repo,
    cloudAuth: services.cloudAuth,
    onDataChanged: () async {
      await catalog.load();
      await settings.load();
    },
  );

  runApp(SawadogoApp(
    services: services,
    settings: settings,
    catalog: catalog,
    sync: syncProvider,
    session: AdminSessionProvider(),
  ));

  await syncProvider.init();
}
