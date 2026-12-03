import 'dart:io';

import 'package:sawadogo_precommande/services/remote_gateway.dart';

/// Serveur partagé en mémoire (simule Firestore + Storage).
class FakeServer {
  final Map<String, Map<String, Map<String, dynamic>>> collections = {};
  final Map<String, List<int>> files = {};
  final Set<String> admins = {};
  int _clock = 1000;

  int tick() => _clock += 10;

  Map<String, dynamic>? doc(String col, String id) => collections[col]?[id];
}

/// Client d'un appareil. [userId] null = client non connecté.
class FakeRemoteGateway implements RemoteGateway {
  final FakeServer server;
  String? userId;
  bool online = true;

  /// Échoue la prochaine écriture (simulation de coupure réseau).
  bool failNextPush = false;

  /// Simule une coupure APRÈS validation serveur (réponse perdue).
  bool loseNextPushResponse = false;

  FakeRemoteGateway(this.server, {this.userId});

  @override
  bool get isConfigured => true;

  @override
  String? get currentUserId => userId;

  void _checkOnline() {
    if (!online) throw const RemoteException('Pas de connexion Internet.');
  }

  RemoteDoc _toDoc(String id, Map<String, dynamic> d) => RemoteDoc(
        id: id,
        data: Map<String, dynamic>.from(d)..remove('serverUpdatedAt'),
        rev: d['rev'] as int,
        serverUpdatedAtMs: d['serverUpdatedAt'] as int,
      );

  @override
  Future<List<RemoteDoc>> fetchChanged(String collection, int sinceMs) async {
    _checkOnline();
    final docs = server.collections[collection] ?? {};
    final list = docs.entries
        .where((e) => (e.value['serverUpdatedAt'] as int) > sinceMs)
        .map((e) => _toDoc(e.key, e.value))
        .toList()
      ..sort((a, b) => a.serverUpdatedAtMs.compareTo(b.serverUpdatedAtMs));
    return list;
  }

  @override
  Future<RemoteDoc?> fetchDoc(String collection, String id) async {
    _checkOnline();
    final d = server.doc(collection, id);
    return d == null ? null : _toDoc(id, d);
  }

  @override
  Future<PushResult> pushDoc(String collection, String id,
      {required int expectedRev,
      required Map<String, dynamic> data,
      required bool deleted}) async {
    _checkOnline();
    if (failNextPush) {
      failNextPush = false;
      throw const RemoteException('Serveur injoignable.');
    }
    if (userId == null || !server.admins.contains(userId)) {
      throw const RemoteException('Accès refusé', permissionDenied: true);
    }
    final col = server.collections.putIfAbsent(collection, () => {});
    final current = col[id];
    final remoteRev = current == null ? 0 : current['rev'] as int;
    if (remoteRev != expectedRev) {
      return PushConflict(
          current == null ? null : (Map.of(current)..remove('serverUpdatedAt')),
          remoteRev);
    }
    if (current == null && deleted) return const PushNothingToDelete();
    col[id] = {
      ...data,
      'deleted': deleted,
      'rev': remoteRev + 1,
      'updatedBy': userId,
      'serverUpdatedAt': server.tick(),
    };
    if (loseNextPushResponse) {
      loseNextPushResponse = false;
      throw const RemoteException('Connexion perdue.');
    }
    return PushOk(remoteRev + 1, current);
  }

  @override
  Future<String> uploadFile(
      File file, String storagePath, String contentType) async {
    _checkOnline();
    if (userId == null || !server.admins.contains(userId)) {
      throw const RemoteException('Accès refusé', permissionDenied: true);
    }
    server.files[storagePath] = await file.readAsBytes();
    return 'https://storage.example/$storagePath';
  }

  @override
  Future<void> deleteFile(String storagePath) async {
    _checkOnline();
    server.files.remove(storagePath);
  }
}
