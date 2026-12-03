import 'dart:convert';

/// État de synchronisation d'un enregistrement local.
enum SyncStatus { synced, pending, error, conflict }

/// Métadonnées de synchronisation communes à toutes les entités.
///
/// * [dirty] : modifié localement, en attente d'envoi.
/// * [remoteRev] : révision du serveur sur laquelle la version locale est
///   basée. Le serveur incrémente `rev` à chaque écriture ; si elle ne
///   correspond plus au moment de l'envoi, c'est un conflit.
/// * [localVersion] : incrémenté à chaque modification locale, pour ne pas
///   marquer « synchronisé » un enregistrement modifié pendant l'envoi.
class SyncMeta {
  final bool dirty;
  final int remoteRev;
  final int localVersion;
  final String? syncError;
  final Map<String, dynamic>? conflictRemote;

  const SyncMeta({
    this.dirty = true,
    this.remoteRev = 0,
    this.localVersion = 1,
    this.syncError,
    this.conflictRemote,
  });

  SyncStatus get status {
    if (conflictRemote != null) return SyncStatus.conflict;
    if (syncError != null) return SyncStatus.error;
    if (dirty) return SyncStatus.pending;
    return SyncStatus.synced;
  }

  Map<String, Object?> toRow() => {
        'dirty': dirty ? 1 : 0,
        'remote_rev': remoteRev,
        'local_version': localVersion,
        'sync_error': syncError,
        'conflict_remote':
            conflictRemote == null ? null : jsonEncode(conflictRemote),
      };

  factory SyncMeta.fromRow(Map<String, Object?> r) => SyncMeta(
        dirty: (r['dirty'] as int? ?? 1) == 1,
        remoteRev: r['remote_rev'] as int? ?? 0,
        localVersion: r['local_version'] as int? ?? 1,
        syncError: r['sync_error'] as String?,
        conflictRemote: r['conflict_remote'] == null
            ? null
            : jsonDecode(r['conflict_remote'] as String)
                as Map<String, dynamic>,
      );

  /// Nouvelle modification locale.
  SyncMeta touched() => SyncMeta(
        dirty: true,
        remoteRev: remoteRev,
        localVersion: localVersion + 1,
        conflictRemote: conflictRemote,
      );

  /// Version identique à celle du serveur (après réception ou envoi confirmé).
  static SyncMeta clean(int rev, {int localVersion = 1}) =>
      SyncMeta(dirty: false, remoteRev: rev, localVersion: localVersion);
}
