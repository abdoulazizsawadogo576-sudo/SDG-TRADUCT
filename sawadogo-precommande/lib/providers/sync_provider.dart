import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

import '../database/catalog_repository.dart';
import '../services/cloud_auth_service.dart';
import '../services/sync_service.dart';

enum CloudAdminState { unavailable, signedOut, checking, admin, notAdmin, error }

class SyncProvider extends ChangeNotifier {
  final SyncService sync;
  final CatalogRepository repo;
  final CloudAuthService cloudAuth;
  final Future<void> Function() onDataChanged;

  SyncProvider({
    required this.sync,
    required this.repo,
    required this.cloudAuth,
    required this.onDataChanged,
  });

  bool _running = false;
  SyncReport? _lastReport;
  DateTime? _lastSyncAt;
  String? _lastSummary;
  bool _lastOk = true;
  SyncCounts _counts = const SyncCounts();
  bool _online = true;
  CloudAdminState _adminState = CloudAdminState.unavailable;
  StreamSubscription<List<ConnectivityResult>>? _connSub;
  StreamSubscription<Object?>? _authSub;
  Timer? _debounce;

  bool get running => _running;
  SyncReport? get lastReport => _lastReport;
  DateTime? get lastSyncAt => _lastSyncAt;
  String? get lastSummary => _lastSummary;
  bool get lastOk => _lastOk;
  SyncCounts get counts => _counts;
  bool get online => _online;
  bool get cloudConfigured => sync.remote.isConfigured;
  CloudAdminState get adminState => _adminState;
  String? get cloudEmail => cloudAuth.user?.email;

  Future<void> init() async {
    await refreshCounts();
    _lastSyncAt =
        DateTime.tryParse(await repo.getMeta('last_sync_at') ?? '');
    _lastSummary = await repo.getMeta('last_sync_summary');
    _lastOk = (await repo.getMeta('last_sync_ok')) != '0';
    if (!cloudConfigured) {
      notifyListeners();
      return;
    }
    _authSub = cloudAuth.authChanges().listen((_) => checkAdmin());
    try {
      final initial = await Connectivity().checkConnectivity();
      _online = !initial.contains(ConnectivityResult.none);
    } catch (_) {}
    _connSub = Connectivity().onConnectivityChanged.listen((r) {
      final wasOnline = _online;
      _online = !r.contains(ConnectivityResult.none);
      notifyListeners();
      // Retour du réseau : synchronisation automatique.
      if (_online && !wasOnline) scheduleSync();
    });
    notifyListeners();
    scheduleSync(delay: const Duration(seconds: 2));
  }

  /// Planifie une synchronisation (regroupe les modifications rapprochées).
  void scheduleSync({Duration delay = const Duration(seconds: 3)}) {
    if (!cloudConfigured) return;
    _debounce?.cancel();
    _debounce = Timer(delay, () {
      if (_online) syncNow();
    });
  }

  Future<SyncReport?> syncNow() async {
    if (_running) return null;
    _running = true;
    notifyListeners();
    try {
      final report = await sync.run(
          allowPush: _adminState == CloudAdminState.admin);
      _lastReport = report;
      _lastSyncAt = report.at;
      _lastSummary = report.summary;
      _lastOk = report.ok;
      await onDataChanged();
      return report;
    } finally {
      _running = false;
      await refreshCounts();
    }
  }

  Future<void> refreshCounts() async {
    _counts = await repo.syncCounts();
    notifyListeners();
  }

  Future<void> checkAdmin() async {
    if (!cloudConfigured) {
      _adminState = CloudAdminState.unavailable;
    } else if (cloudAuth.user == null) {
      _adminState = CloudAdminState.signedOut;
    } else {
      _adminState = CloudAdminState.checking;
      notifyListeners();
      try {
        _adminState = await cloudAuth.isAdmin()
            ? CloudAdminState.admin
            : CloudAdminState.notAdmin;
      } catch (_) {
        _adminState = CloudAdminState.error;
      }
    }
    notifyListeners();
  }

  Future<void> signIn(String email, String password) async {
    await cloudAuth.signIn(email, password);
    await checkAdmin();
    if (_adminState == CloudAdminState.admin) scheduleSync();
  }

  Future<void> signOut() async {
    await cloudAuth.signOut();
    await checkAdmin();
  }

  Future<List<SyncIssue>> issues() => sync.issues();

  Future<void> keepLocal(SyncIssue i) async {
    await sync.keepLocal(i);
    await onDataChanged();
    await refreshCounts();
  }

  Future<void> keepRemote(SyncIssue i) async {
    await sync.keepRemote(i);
    await onDataChanged();
    await refreshCounts();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _connSub?.cancel();
    _authSub?.cancel();
    super.dispose();
  }
}
