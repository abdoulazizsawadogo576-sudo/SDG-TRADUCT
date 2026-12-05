import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';

import 'cloudinary_uploader.dart';
import 'firebase_bootstrap.dart';
import 'remote_gateway.dart';

class FirebaseRemoteGateway implements RemoteGateway {
  FirebaseRemoteGateway() {
    if (isConfigured) {
      // La base SQLite est notre cache hors ligne : on désactive celui de
      // Firestore pour que chaque lecture/écriture reflète le serveur.
      _db.settings = const Settings(persistenceEnabled: false);
    }
  }

  FirebaseFirestore get _db => FirebaseFirestore.instance;
  FirebaseStorage get _storage => FirebaseStorage.instance;

  /// Photos et vidéos hébergées sur Cloudinary si configuré, sinon sur
  /// Firebase Storage.
  final CloudinaryUploader? _cloudinary =
      CloudinaryUploader.isConfigured ? CloudinaryUploader() : null;

  @override
  bool get isConfigured => FirebaseBootstrap.isReady;

  @override
  String? get currentUserId =>
      isConfigured ? FirebaseAuth.instance.currentUser?.uid : null;

  RemoteException _wrap(Object e) {
    if (e is FirebaseException) {
      final denied = e.code == 'permission-denied' || e.code == 'unauthorized';
      final msg = switch (e.code) {
        'permission-denied' || 'unauthorized' =>
          'Accès refusé par le serveur (compte non administrateur ?).',
        'unavailable' => 'Serveur injoignable. Vérifiez la connexion Internet.',
        'deadline-exceeded' => 'Délai dépassé. Connexion trop lente ?',
        'unauthenticated' => 'Session cloud expirée. Reconnectez-vous.',
        'quota-exceeded' => 'Quota Firebase dépassé.',
        _ => 'Erreur cloud (${e.code}) : ${e.message ?? ''}',
      };
      return RemoteException(msg, permissionDenied: denied);
    }
    if (e is SocketException) {
      return const RemoteException('Pas de connexion Internet.');
    }
    if (e is RemoteException) return e;
    return RemoteException('Erreur inattendue : $e');
  }

  RemoteDoc _toDoc(DocumentSnapshot<Map<String, dynamic>> s) {
    final d = s.data() ?? <String, dynamic>{};
    final ts = d['serverUpdatedAt'];
    return RemoteDoc(
      id: s.id,
      data: Map<String, dynamic>.from(d)..remove('serverUpdatedAt'),
      rev: (d['rev'] as num?)?.toInt() ?? 0,
      serverUpdatedAtMs: ts is Timestamp ? ts.millisecondsSinceEpoch : 0,
    );
  }

  @override
  Future<List<RemoteDoc>> fetchChanged(String collection, int sinceMs) async {
    try {
      final q = await _db
          .collection(collection)
          .where('serverUpdatedAt',
              isGreaterThan: Timestamp.fromMillisecondsSinceEpoch(sinceMs))
          .orderBy('serverUpdatedAt')
          .get(const GetOptions(source: Source.server));
      return q.docs.map(_toDoc).toList();
    } catch (e) {
      throw _wrap(e);
    }
  }

  @override
  Future<RemoteDoc?> fetchDoc(String collection, String id) async {
    try {
      final s = await _db
          .collection(collection)
          .doc(id)
          .get(const GetOptions(source: Source.server));
      return s.exists ? _toDoc(s) : null;
    } catch (e) {
      throw _wrap(e);
    }
  }

  @override
  Future<PushResult> pushDoc(
    String collection,
    String id, {
    required int expectedRev,
    required Map<String, dynamic> data,
    required bool deleted,
  }) async {
    final uid = currentUserId;
    if (uid == null) {
      throw const RemoteException('Connectez-vous au compte administrateur '
          'cloud pour envoyer les modifications.');
    }
    final ref = _db.collection(collection).doc(id);
    try {
      // Une transaction n'aboutit qu'après validation par le serveur :
      // aucune écriture n'est considérée réussie hors ligne.
      return await _db.runTransaction<PushResult>((tx) async {
        final snap = await tx.get(ref);
        final current = snap.data();
        final remoteRev =
            snap.exists ? ((current?['rev'] as num?)?.toInt() ?? 0) : 0;
        if (remoteRev != expectedRev) {
          return PushConflict(current, remoteRev);
        }
        if (!snap.exists && deleted) return const PushNothingToDelete();
        final newRev = remoteRev + 1;
        tx.set(ref, {
          ...data,
          'deleted': deleted,
          'rev': newRev,
          'updatedBy': uid,
          'serverUpdatedAt': FieldValue.serverTimestamp(),
        });
        return PushOk(newRev, current);
      }, timeout: const Duration(seconds: 30));
    } catch (e) {
      throw _wrap(e);
    }
  }

  @override
  Future<String> uploadFile(
      File file, String storagePath, String contentType) async {
    final cloudinary = _cloudinary;
    if (cloudinary != null) return cloudinary.upload(file, contentType);
    try {
      final ref = _storage.ref(storagePath);
      // `putFile` se termine quand le serveur a reçu le fichier complet.
      final snap = await ref.putFile(
        file,
        SettableMetadata(
          contentType: contentType,
          cacheControl: 'public, max-age=31536000',
        ),
      );
      if (snap.state != TaskState.success) {
        throw const RemoteException('Envoi du fichier interrompu.');
      }
      return await ref.getDownloadURL();
    } catch (e) {
      throw _wrap(e);
    }
  }

  @override
  Future<void> deleteFile(String storagePath) async {
    // Un envoi « unsigned » ne permet pas la suppression : les anciens
    // fichiers restent sur Cloudinary (supprimables depuis sa console).
    if (_cloudinary != null) return;
    try {
      await _storage.ref(storagePath).delete();
    } on FirebaseException catch (e) {
      if (e.code == 'object-not-found') return;
      throw _wrap(e);
    }
  }
}
