import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'firebase_bootstrap.dart';

/// Compte administrateur cloud (Firebase Authentication).
/// Un compte n'a le droit d'écrire que s'il existe un document
/// `admins/{uid}` créé manuellement dans la console Firebase.
class CloudAuthService {
  bool get available => FirebaseBootstrap.isReady;

  User? get user => available ? FirebaseAuth.instance.currentUser : null;

  Stream<User?> authChanges() => available
      ? FirebaseAuth.instance.authStateChanges()
      : Stream<User?>.value(null);

  static String messageFor(Object e) {
    if (e is FirebaseAuthException) {
      return switch (e.code) {
        'invalid-email' => 'Adresse e-mail invalide.',
        'user-disabled' => 'Ce compte a été désactivé.',
        'user-not-found' ||
        'wrong-password' ||
        'invalid-credential' =>
          'E-mail ou mot de passe incorrect.',
        'too-many-requests' =>
          'Trop de tentatives. Réessayez dans quelques minutes.',
        'network-request-failed' => 'Pas de connexion Internet.',
        'requires-recent-login' =>
          'Par sécurité, reconnectez-vous puis réessayez.',
        'weak-password' => 'Mot de passe trop faible (6 caractères minimum).',
        _ => 'Erreur d\'authentification (${e.code}).',
      };
    }
    if (e is FirebaseException) {
      return 'Erreur cloud (${e.code}) : ${e.message ?? ''}';
    }
    return e.toString();
  }

  Future<void> signIn(String email, String password) async {
    await FirebaseAuth.instance
        .signInWithEmailAndPassword(email: email.trim(), password: password);
  }

  Future<void> signOut() async {
    if (available) await FirebaseAuth.instance.signOut();
  }

  /// Vérifie auprès du serveur que le compte connecté est administrateur.
  Future<bool> isAdmin() async {
    final u = user;
    if (u == null) return false;
    try {
      final doc = await FirebaseFirestore.instance
          .collection('admins')
          .doc(u.uid)
          .get(const GetOptions(source: Source.server));
      return doc.exists;
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') return false;
      rethrow;
    }
  }

  Future<void> sendPasswordReset(String email) =>
      FirebaseAuth.instance.sendPasswordResetEmail(email: email.trim());

  /// Change le mot de passe cloud (réauthentification obligatoire).
  Future<void> changePassword(String current, String next) async {
    final u = user;
    if (u == null || u.email == null) {
      throw StateError('Aucun compte cloud connecté.');
    }
    final cred =
        EmailAuthProvider.credential(email: u.email!, password: current);
    await u.reauthenticateWithCredential(cred);
    await u.updatePassword(next);
  }

  /// Réauthentifie le compte cloud (utilisé pour réinitialiser le mot de
  /// passe local oublié).
  Future<void> reauthenticate(String email, String password) async {
    if (user == null) {
      await signIn(email, password);
      return;
    }
    final cred = EmailAuthProvider.credential(
        email: email.trim(), password: password);
    await user!.reauthenticateWithCredential(cred);
  }
}
