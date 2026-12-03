import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../utils/constants.dart';
import '../utils/password_hasher.dart';

/// Stockage clé/valeur sécurisé (Keystore Android). Abstrait pour les tests.
abstract class SecureStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class FlutterSecureStore implements SecureStore {
  final FlutterSecureStorage _s = const FlutterSecureStorage();
  @override
  Future<String?> read(String key) => _s.read(key: key);
  @override
  Future<void> write(String key, String value) =>
      _s.write(key: key, value: value);
  @override
  Future<void> delete(String key) => _s.delete(key: key);
}

class MemorySecureStore implements SecureStore {
  final Map<String, String> data = {};
  @override
  Future<String?> read(String key) async => data[key];
  @override
  Future<void> write(String key, String value) async => data[key] = value;
  @override
  Future<void> delete(String key) async => data.remove(key);
}

enum LoginOutcome { success, wrongPassword, locked, notConfigured }

class LoginResult {
  final LoginOutcome outcome;
  final Duration? retryAfter;
  final int remainingAttempts;
  const LoginResult(this.outcome,
      {this.retryAfter, this.remainingAttempts = 0});
}

/// Mot de passe administrateur local.
///
/// * Aucun mot de passe dans le code : il est créé au premier accès à
///   l'espace administrateur, sur l'appareil de l'administrateur.
/// * Seul un hachage PBKDF2-SHA256 salé est conservé, dans le stockage
///   chiffré Android (Keystore).
/// * Après 5 échecs, blocage progressif (30 s, 1 min, 2 min… 1 h max).
///
/// La sécurité des données en ligne ne repose PAS sur ce mot de passe :
/// toute écriture dans le cloud exige un compte Firebase déclaré
/// administrateur dans Firestore (voir firestore.rules).
class AdminAuthService {
  final SecureStore store;
  final int iterations;
  final DateTime Function() clock;

  AdminAuthService(
    this.store, {
    this.iterations = AppConstants.pbkdf2Iterations,
    DateTime Function()? clock,
  }) : clock = clock ?? DateTime.now;

  static const _kHash = 'admin_pwd_v1';
  static const _kFailures = 'admin_failures';
  static const _kLockUntil = 'admin_lock_until';

  Future<bool> isConfigured() async => (await store.read(_kHash)) != null;

  Future<void> setPassword(String password) async {
    final salt = PasswordHasher.randomSalt();
    final hash = await _derive(password, salt, iterations);
    await store.write(
        _kHash,
        jsonEncode({
          'salt': base64Encode(salt),
          'hash': base64Encode(hash),
          'it': iterations,
        }));
    await _resetFailures();
  }

  /// Création du premier mot de passe : refusée s'il en existe déjà un.
  Future<bool> createInitialPassword(String password) async {
    if (await isConfigured()) return false;
    await setPassword(password);
    return true;
  }

  Future<LoginResult> verify(String password) async {
    final raw = await store.read(_kHash);
    if (raw == null) return const LoginResult(LoginOutcome.notConfigured);

    final lockUntil = int.tryParse(await store.read(_kLockUntil) ?? '');
    final now = clock();
    if (lockUntil != null) {
      final until = DateTime.fromMillisecondsSinceEpoch(lockUntil);
      if (until.isAfter(now)) {
        return LoginResult(LoginOutcome.locked,
            retryAfter: until.difference(now));
      }
    }

    final j = jsonDecode(raw) as Map<String, dynamic>;
    final salt = base64Decode(j['salt'] as String);
    final expected = base64Decode(j['hash'] as String);
    final it = (j['it'] as num).toInt();
    final actual = await _derive(password, salt, it);
    if (PasswordHasher.constantTimeEquals(actual, expected)) {
      await _resetFailures();
      return const LoginResult(LoginOutcome.success);
    }

    final failures = (int.tryParse(await store.read(_kFailures) ?? '') ?? 0) + 1;
    await store.write(_kFailures, '$failures');
    final max = AppConstants.maxFailedAttempts;
    if (failures >= max) {
      final seconds = min(3600, 30 * pow(2, failures - max).toInt());
      final until = now.add(Duration(seconds: seconds));
      await store.write(_kLockUntil, '${until.millisecondsSinceEpoch}');
      return LoginResult(LoginOutcome.locked,
          retryAfter: Duration(seconds: seconds));
    }
    return LoginResult(LoginOutcome.wrongPassword,
        remainingAttempts: max - failures);
  }

  Future<bool> changePassword(String current, String next) async {
    final r = await verify(current);
    if (r.outcome != LoginOutcome.success) return false;
    await setPassword(next);
    return true;
  }

  Future<void> _resetFailures() async {
    await store.delete(_kFailures);
    await store.delete(_kLockUntil);
  }

  static Future<List<int>> _derive(
      String password, List<int> salt, int iterations) {
    // Calcul dans un isolat séparé pour ne pas figer l'interface.
    return compute(_deriveSync, [password, salt, iterations]);
  }

  static List<int> _deriveSync(List<Object> args) => PasswordHasher.pbkdf2(
        args[0] as String,
        args[1] as List<int>,
        iterations: args[2] as int,
      );
}
