import 'dart:io';

/// Document lu sur le serveur.
class RemoteDoc {
  final String id;
  final Map<String, dynamic> data;
  final int rev;

  /// Horodatage serveur (ms) de la dernière écriture.
  final int serverUpdatedAtMs;

  const RemoteDoc({
    required this.id,
    required this.data,
    required this.rev,
    required this.serverUpdatedAtMs,
  });
}

/// Résultat d'une écriture conditionnelle.
sealed class PushResult {
  const PushResult();
}

/// Écriture confirmée par le serveur.
class PushOk extends PushResult {
  final int newRev;

  /// Données avant écriture (pour supprimer les fichiers devenus inutiles).
  final Map<String, dynamic>? previous;
  const PushOk(this.newRev, this.previous);
}

/// Le document a été modifié ailleurs depuis la dernière synchronisation.
class PushConflict extends PushResult {
  final Map<String, dynamic>? remote;
  final int remoteRev;
  const PushConflict(this.remote, this.remoteRev);
}

/// Suppression d'un document qui n'a jamais existé sur le serveur.
class PushNothingToDelete extends PushResult {
  const PushNothingToDelete();
}

class RemoteException implements Exception {
  final String message;
  final bool permissionDenied;
  const RemoteException(this.message, {this.permissionDenied = false});
  @override
  String toString() => message;
}

/// Accès au cloud. Implémenté par Firebase et par une version en mémoire
/// pour les tests.
abstract class RemoteGateway {
  /// Firebase est-il configuré dans cette version de l'application ?
  bool get isConfigured;

  /// Identifiant de l'administrateur connecté au cloud, sinon null.
  String? get currentUserId;

  /// Documents modifiés depuis [sinceMs] (horodatage serveur), suppressions
  /// comprises. Toujours lu depuis le serveur, jamais depuis un cache.
  Future<List<RemoteDoc>> fetchChanged(String collection, int sinceMs);

  /// Lit un document précis depuis le serveur.
  Future<RemoteDoc?> fetchDoc(String collection, String id);

  /// Écrit [data] si la révision serveur vaut encore [expectedRev]
  /// (transaction). Ne retourne qu'après confirmation du serveur.
  Future<PushResult> pushDoc(
    String collection,
    String id, {
    required int expectedRev,
    required Map<String, dynamic> data,
    required bool deleted,
  });

  /// Envoie un fichier ; retourne l'URL de téléchargement une fois l'envoi
  /// confirmé par le serveur.
  Future<String> uploadFile(File file, String storagePath, String contentType);

  Future<void> deleteFile(String storagePath);
}
