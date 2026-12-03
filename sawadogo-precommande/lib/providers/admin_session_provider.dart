import 'package:flutter/foundation.dart';

/// Session de l'espace administrateur : verrouillée automatiquement après
/// 5 minutes en arrière-plan.
class AdminSessionProvider extends ChangeNotifier {
  static const autoLockAfter = Duration(minutes: 5);

  bool _unlocked = false;
  DateTime? _pausedAt;

  bool get unlocked => _unlocked;

  void unlock() {
    _unlocked = true;
    notifyListeners();
  }

  void lock() {
    if (!_unlocked) return;
    _unlocked = false;
    notifyListeners();
  }

  void onPaused() => _pausedAt = DateTime.now();

  void onResumed() {
    final p = _pausedAt;
    _pausedAt = null;
    if (p != null && DateTime.now().difference(p) > autoLockAfter) lock();
  }
}
