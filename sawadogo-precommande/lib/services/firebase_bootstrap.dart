import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Configuration Firebase injectée à la compilation :
///   flutter build apk --dart-define-from-file=config/firebase.json
/// Sans configuration, l'application fonctionne entièrement hors ligne.
class FirebaseBootstrap {
  static const _apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const _projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
  static const _bucket = String.fromEnvironment('FIREBASE_STORAGE_BUCKET');
  static const _sender =
      String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID');
  static const _androidAppId =
      String.fromEnvironment('FIREBASE_ANDROID_APP_ID');

  static bool get hasConfig =>
      _apiKey.isNotEmpty &&
      _projectId.isNotEmpty &&
      _androidAppId.isNotEmpty &&
      _sender.isNotEmpty;

  static bool _ready = false;
  static String? initError;

  /// Firebase initialisé avec succès.
  static bool get isReady => _ready;

  static Future<void> init() async {
    if (!hasConfig) return;
    try {
      await Firebase.initializeApp(
        options: FirebaseOptions(
          apiKey: _apiKey,
          appId: _androidAppId,
          messagingSenderId: _sender,
          projectId: _projectId,
          storageBucket: _bucket.isEmpty ? null : _bucket,
        ),
      );
      _ready = true;
    } catch (e) {
      initError = e.toString();
      debugPrint('Initialisation Firebase impossible : $e');
    }
  }
}
