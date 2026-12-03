import '../database/catalog_repository.dart';
import '../services/admin_auth_service.dart';
import '../services/backup_service.dart';
import '../services/cloud_auth_service.dart';
import '../services/media_service.dart';
import '../services/remote_gateway.dart';
import '../services/sync_service.dart';

/// Regroupe les services partagés (injection simple via Provider).
class AppServices {
  final CatalogRepository repo;
  final MediaService media;
  final RemoteGateway remote;
  final SyncService sync;
  final AdminAuthService adminAuth;
  final CloudAuthService cloudAuth;
  final BackupService backup;

  AppServices({
    required this.repo,
    required this.media,
    required this.remote,
    required this.sync,
    required this.adminAuth,
    required this.cloudAuth,
    required this.backup,
  });
}
