import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../database/catalog_repository.dart';
import '../models/category.dart';
import '../models/media_item.dart';
import '../models/product.dart';
import '../models/shop_settings.dart';
import '../models/sync_meta.dart';
import 'media_service.dart';
import 'remote_gateway.dart';

class SyncReport {
  final DateTime at;
  int pulled = 0;
  int pushed = 0;
  int conflicts = 0;
  final List<String> errors = [];
  bool pushSkippedNotSignedIn = false;
  bool aborted = false;

  SyncReport(this.at);

  bool get ok => errors.isEmpty && !aborted;

  String get summary {
    if (aborted && errors.isNotEmpty) return errors.first;
    final parts = <String>[];
    parts.add('$pulled reçu(s)');
    if (!pushSkippedNotSignedIn) parts.add('$pushed envoyé(s)');
    if (conflicts > 0) parts.add('$conflicts conflit(s)');
    if (errors.isNotEmpty) parts.add('${errors.length} erreur(s)');
    return parts.join(' · ');
  }
}

/// Élément en conflit ou en erreur, pour l'écran de synchronisation.
class SyncIssue {
  final String table;
  final String id;
  final String label;
  final String? error;
  final Map<String, dynamic>? remote;
  const SyncIssue(this.table, this.id, this.label, {this.error, this.remote});
}

/// Synchronisation bidirectionnelle SQLite <-> Firestore/Storage.
///
/// Principes :
/// * Réception d'abord : les documents modifiés depuis le dernier curseur
///   serveur sont appliqués s'ils ne sont pas modifiés localement.
/// * Envoi ensuite : transaction conditionnelle sur la révision (`rev`).
///   Si le serveur a changé entre-temps, l'élément passe en conflit et
///   l'administrateur choisit la version à garder.
/// * Un élément n'est marqué synchronisé qu'après confirmation du serveur.
/// * Les identifiants sont générés une seule fois sur l'appareil : renvoyer
///   un élément écrase le même document, il n'y a jamais de doublon.
class SyncService {
  final CatalogRepository repo;
  final RemoteGateway remote;
  final MediaService media;

  SyncService(this.repo, this.remote, this.media);

  static const _pullMarginMs = 2 * 60 * 1000;
  static const collections = (
    categories: 'categories',
    products: 'products',
    config: 'config',
  );

  bool _running = false;
  bool get isRunning => _running;

  Future<SyncReport> run({bool allowPush = true}) async {
    final report = SyncReport(DateTime.now());
    if (!remote.isConfigured) {
      report.errors.add('Cloud non configuré : l\'application fonctionne '
          'en mode local uniquement.');
      report.aborted = true;
      return report;
    }
    if (_running) {
      report.errors.add('Une synchronisation est déjà en cours.');
      report.aborted = true;
      return report;
    }
    _running = true;
    try {
      await _pullAll(report);
      if (allowPush) {
        if (remote.currentUserId == null) {
          report.pushSkippedNotSignedIn = true;
        } else {
          await _pushAll(report);
        }
      }
      report.conflicts = (await repo.syncCounts()).conflicts;
    } on RemoteException catch (e) {
      report.errors.add(e.message);
      report.aborted = true;
    } catch (e, st) {
      debugPrint('Synchronisation : $e\n$st');
      report.errors.add('Erreur inattendue : $e');
      report.aborted = true;
    } finally {
      _running = false;
      await repo.setMeta('last_sync_at', report.at.toIso8601String());
      await repo.setMeta('last_sync_ok', report.ok ? '1' : '0');
      await repo.setMeta('last_sync_summary', report.summary);
    }
    return report;
  }

  // ------------------------------------------------------------- Réception

  Future<void> _pullAll(SyncReport r) async {
    await _pullCollection(collections.categories, r, _applyCategory);
    await _pullCollection(collections.products, r, _applyProduct);
    final shop =
        await remote.fetchDoc(collections.config, ShopSettings.docId);
    if (shop != null && await _applySettings(shop)) r.pulled++;
  }

  Future<void> _pullCollection(String col, SyncReport r,
      Future<bool> Function(RemoteDoc) apply) async {
    final key = 'pull_cursor_$col';
    final since = int.tryParse(await repo.getMeta(key) ?? '') ?? 0;
    final docs = await remote.fetchChanged(
        col, since == 0 ? 0 : since - _pullMarginMs);
    var maxTs = since;
    for (final d in docs) {
      if (await apply(d)) r.pulled++;
      if (d.serverUpdatedAtMs > maxTs) maxTs = d.serverUpdatedAtMs;
    }
    await repo.setMeta(key, maxTs.toString());
  }

  /// Le document serveur est-il notre propre écriture (confirmée par le
  /// serveur mais pas encore enregistrée localement, ex. coupure) ?
  bool _isOwnEcho(Map<String, dynamic>? remoteData, int localUpdatedAt) =>
      remoteData != null &&
      (remoteData['updatedAt'] as num?)?.toInt() == localUpdatedAt &&
      remoteData['updatedBy'] != null &&
      remoteData['updatedBy'] == remote.currentUserId;

  Map<String, dynamic> _withRev(RemoteDoc d) =>
      {...d.data, 'id': d.id, 'rev': d.rev};

  Future<void> _setConflict(String table, String id, Map<String, dynamic> r) =>
      repo.updateSyncColumns(table, id, {'conflict_remote': jsonEncode(r)});

  /// Catégorie par défaut créée à l'installation et jamais modifiée sur cet
  /// appareil : la version en ligne fait toujours foi (pas de conflit).
  static bool _isUntouchedSeed(ShopCategory c) =>
      c.id.startsWith('cat-') &&
      c.sync.remoteRev == 0 &&
      c.sync.localVersion == 1;

  Future<bool> _applyCategory(RemoteDoc d) async {
    final local = await repo.category(d.id);
    final incoming = ShopCategory.fromRemote(_withRev(d));
    if (local == null) {
      if (incoming.deleted) return false;
      await repo.writeCategoryRow(incoming);
      return true;
    }
    if (!local.sync.dirty || _isUntouchedSeed(local)) {
      if (d.rev <= local.sync.remoteRev) return false;
      if (incoming.deleted) {
        await repo.purgeCategory(d.id);
      } else {
        await repo.writeCategoryRow(incoming);
      }
      return true;
    }
    if (d.rev != local.sync.remoteRev) {
      if (_isOwnEcho(d.data, local.updatedAt)) {
        await repo.updateSyncColumns('categories', d.id,
            {'remote_rev': d.rev, 'dirty': 0, 'sync_error': null});
      } else {
        await _setConflict('categories', d.id, _withRev(d));
      }
    }
    return false;
  }

  /// Conserve les copies locales des médias déjà présents sur l'appareil.
  List<MediaItem> _mergeMedia(List<MediaItem> remoteMedia, Product? local) {
    final byId = {for (final m in local?.media ?? <MediaItem>[]) m.id: m};
    return remoteMedia
        .map((m) => byId[m.id]?.localPath != null
            ? m.copyWith(localPath: byId[m.id]!.localPath)
            : m)
        .toList();
  }

  Future<void> _deleteOrphanLocalMedia(Product? old, List<MediaItem> kept) async {
    if (old == null) return;
    final keptIds = kept.map((m) => m.id).toSet();
    for (final m in old.media) {
      if (!keptIds.contains(m.id)) await media.deleteLocal(m);
    }
  }

  Future<bool> _applyProduct(RemoteDoc d) async {
    final local = await repo.product(d.id);
    final incoming = Product.fromRemote(_withRev(d));
    if (local == null) {
      if (incoming.deleted) return false;
      await repo.writeProductRow(incoming);
      return true;
    }
    if (!local.sync.dirty) {
      if (d.rev <= local.sync.remoteRev) return false;
      if (incoming.deleted) {
        await _deleteOrphanLocalMedia(local, const []);
        await repo.purgeProduct(d.id);
      } else {
        final merged = _mergeMedia(incoming.media, local);
        await _deleteOrphanLocalMedia(local, merged);
        await repo.writeProductRow(incoming.copyWith(media: merged));
      }
      return true;
    }
    if (d.rev != local.sync.remoteRev) {
      if (_isOwnEcho(d.data, local.updatedAt)) {
        await repo.updateSyncColumns('products', d.id,
            {'remote_rev': d.rev, 'dirty': 0, 'sync_error': null});
      } else {
        await _setConflict('products', d.id, _withRev(d));
      }
    }
    return false;
  }

  Future<bool> _applySettings(RemoteDoc d) async {
    final local = await repo.settings();
    final incoming = ShopSettings.fromJson(_withRev(d));
    final hasLocalRow = local.updatedAt != 0 || local.sync.remoteRev != 0;
    if (hasLocalRow && local.sync.dirty) {
      if (d.rev != local.sync.remoteRev) {
        if (_isOwnEcho(d.data, local.updatedAt)) {
          await repo.updateSyncColumns('settings', ShopSettings.docId,
              {'remote_rev': d.rev, 'dirty': 0, 'sync_error': null});
        } else {
          await _setConflict('settings', ShopSettings.docId, _withRev(d));
        }
      }
      return false;
    }
    if (hasLocalRow && d.rev <= local.sync.remoteRev) return false;
    await repo.writeSettingsRow(incoming.copyWith(
      logo: _keepLocal(incoming.logo, local.logo),
      banner: _keepLocal(incoming.banner, local.banner),
    ));
    for (final old in [local.logo, local.banner]) {
      if (old != null &&
          old.id != incoming.logo?.id &&
          old.id != incoming.banner?.id) {
        await media.deleteLocal(old);
      }
    }
    return true;
  }

  MediaItem? _keepLocal(MediaItem? remoteItem, MediaItem? localItem) {
    if (remoteItem == null) return null;
    if (localItem != null &&
        localItem.id == remoteItem.id &&
        localItem.localPath != null) {
      return remoteItem.copyWith(localPath: localItem.localPath);
    }
    return remoteItem;
  }

  // ----------------------------------------------------------------- Envoi

  Future<void> _pushAll(SyncReport r) async {
    final cats = await repo.dirtyCategories();
    // 1. Catégories créées/modifiées, 2. produits, 3. catégories supprimées
    //    (après la réaffectation de leurs produits).
    for (final c in cats.where((c) => !c.deleted)) {
      await _guard(r, 'categories', c.id, () => _pushCategory(c, r));
    }
    for (final p in await repo.dirtyProducts()) {
      await _guard(r, 'products', p.id, () => _pushProduct(p, r));
    }
    for (final c in cats.where((c) => c.deleted)) {
      await _guard(r, 'categories', c.id, () => _pushCategory(c, r));
    }
    final s = await repo.settings();
    if (s.sync.dirty && s.sync.conflictRemote == null && s.updatedAt != 0) {
      await _guard(r, 'settings', ShopSettings.docId,
          () => _pushSettings(s, r));
    }
  }

  /// Une erreur sur un élément n'interrompt pas les autres, sauf un refus
  /// d'accès (inutile d'insister).
  Future<void> _guard(SyncReport r, String table, String id,
      Future<void> Function() action) async {
    try {
      await action();
      await repo.updateSyncColumns(table, id, {'sync_error': null});
    } on RemoteException catch (e) {
      await repo.updateSyncColumns(table, id, {'sync_error': e.message});
      r.errors.add(e.message);
      if (e.permissionDenied) rethrow;
    }
  }

  Future<void> _markPushed(
      String table, String id, int newRev, int versionAtPush,
      int currentVersion) async {
    await repo.updateSyncColumns(table, id, {
      'remote_rev': newRev,
      if (currentVersion == versionAtPush) 'dirty': 0,
      'sync_error': null,
      'conflict_remote': null,
    });
  }

  Future<void> _pushCategory(ShopCategory c, SyncReport r,
      {bool retried = false}) async {
    final res = await remote.pushDoc(collections.categories, c.id,
        expectedRev: c.sync.remoteRev,
        data: c.toRemote(),
        deleted: c.deleted);
    switch (res) {
      case PushOk(:final newRev):
        r.pushed++;
        if (c.deleted) {
          await repo.purgeCategory(c.id);
        } else {
          final now = await repo.category(c.id);
          await _markPushed('categories', c.id, newRev, c.sync.localVersion,
              now?.sync.localVersion ?? c.sync.localVersion);
        }
      case PushNothingToDelete():
        await repo.purgeCategory(c.id);
      case PushConflict(:final remote, :final remoteRev):
        if (remote == null && !retried) {
          // Document supprimé côté serveur : on le recrée.
          await repo.updateSyncColumns('categories', c.id, {'remote_rev': 0});
          return _pushCategory(
              c.copyWith(sync: SyncMeta(
                  remoteRev: 0, localVersion: c.sync.localVersion)),
              r,
              retried: true);
        }
        if (remote != null && remote['deleted'] == true && c.deleted) {
          await repo.purgeCategory(c.id);
          return;
        }
        if (_isOwnEcho(remote, c.updatedAt)) {
          await repo.updateSyncColumns('categories', c.id,
              {'remote_rev': remoteRev, 'dirty': 0});
          return;
        }
        await _setConflict('categories', c.id,
            {...?remote, 'id': c.id, 'rev': remoteRev});
    }
  }

  Future<Product?> _uploadProductMedia(Product p) async {
    for (final m in p.media.where((m) => !m.isUploaded)) {
      final file = media.localFile(m);
      if (file == null) {
        throw RemoteException(
            'Fichier introuvable pour « ${p.name} ». Retirez ce média.');
      }
      final path = MediaService.productStoragePath(p.id, m);
      final url = await remote.uploadFile(
          file, path, MediaService.contentTypeFor(file.path));
      // Enregistrer immédiatement : en cas de coupure, le fichier ne sera
      // pas renvoyé.
      final fresh = await repo.product(p.id);
      if (fresh == null) return null;
      await repo.writeProductRow(fresh.copyWith(
        media: fresh.media
            .map((x) =>
                x.id == m.id ? x.copyWith(remoteUrl: url, storagePath: path) : x)
            .toList(),
      ));
    }
    return repo.product(p.id);
  }

  Future<void> _deleteRemovedFiles(
      Map<String, dynamic>? previous, Set<String> keep) async {
    final paths = <String>{};
    for (final key in ['media']) {
      for (final m in (previous?[key] as List?) ?? const []) {
        final sp = (m as Map)['storagePath'];
        if (sp is String) paths.add(sp);
      }
    }
    for (final key in ['logo', 'banner']) {
      final m = previous?[key];
      if (m is Map && m['storagePath'] is String) {
        paths.add(m['storagePath'] as String);
      }
    }
    for (final sp in paths.difference(keep)) {
      try {
        await remote.deleteFile(sp);
      } catch (e) {
        // Fichier orphelin sans conséquence pour les clients.
        debugPrint('Suppression distante ignorée ($sp) : $e');
      }
    }
  }

  Future<void> _pushProduct(Product p, SyncReport r,
      {bool retried = false}) async {
    final current = p.deleted ? p : await _uploadProductMedia(p);
    if (current == null) return;
    final res = await remote.pushDoc(collections.products, current.id,
        expectedRev: current.sync.remoteRev,
        data: current.toRemote(),
        deleted: current.deleted);
    switch (res) {
      case PushOk(:final newRev, :final previous):
        r.pushed++;
        await _deleteRemovedFiles(previous,
            current.media.map((m) => m.storagePath).whereType<String>().toSet());
        if (current.deleted) {
          await repo.purgeProduct(current.id);
        } else {
          final now = await repo.product(current.id);
          await _markPushed('products', current.id, newRev,
              current.sync.localVersion,
              now?.sync.localVersion ?? current.sync.localVersion);
        }
      case PushNothingToDelete():
        await repo.purgeProduct(current.id);
      case PushConflict(:final remote, :final remoteRev):
        if (remote == null && !retried) {
          await repo.updateSyncColumns('products', current.id, {'remote_rev': 0});
          return _pushProduct(
              current.copyWith(sync: SyncMeta(
                  remoteRev: 0, localVersion: current.sync.localVersion)),
              r,
              retried: true);
        }
        if (remote != null && remote['deleted'] == true && current.deleted) {
          await repo.purgeProduct(current.id);
          return;
        }
        if (_isOwnEcho(remote, current.updatedAt)) {
          await repo.updateSyncColumns('products', current.id,
              {'remote_rev': remoteRev, 'dirty': 0});
          return;
        }
        await _setConflict('products', current.id,
            {...?remote, 'id': current.id, 'rev': remoteRev});
    }
  }

  Future<MediaItem?> _uploadBranding(String name, MediaItem? m) async {
    if (m == null || m.isUploaded) return m;
    final file = media.localFile(m);
    if (file == null) {
      throw RemoteException('Fichier du $name introuvable. Choisissez-le à '
          'nouveau dans les paramètres.');
    }
    final path = MediaService.brandingStoragePath(name, m);
    final url = await remote.uploadFile(
        file, path, MediaService.contentTypeFor(file.path));
    return m.copyWith(remoteUrl: url, storagePath: path);
  }

  Future<void> _pushSettings(ShopSettings s, SyncReport r) async {
    final logo = await _uploadBranding('logo', s.logo);
    final banner = await _uploadBranding('banner', s.banner);
    final fresh = await repo.settings();
    // Enregistrer les URLs obtenues sans perdre une modification récente.
    var current = fresh;
    if (fresh.logo?.id == logo?.id && logo != null) {
      current = current.copyWith(logo: logo);
    }
    if (fresh.banner?.id == banner?.id && banner != null) {
      current = current.copyWith(banner: banner);
    }
    await repo.writeSettingsRow(current);

    final res = await remote.pushDoc(collections.config, ShopSettings.docId,
        expectedRev: current.sync.remoteRev,
        data: current.toRemote(),
        deleted: false);
    switch (res) {
      case PushOk(:final newRev, :final previous):
        r.pushed++;
        await _deleteRemovedFiles(previous, {
          if (current.logo?.storagePath != null) current.logo!.storagePath!,
          if (current.banner?.storagePath != null)
            current.banner!.storagePath!,
        });
        final now = await repo.settings();
        await _markPushed('settings', ShopSettings.docId, newRev,
            current.sync.localVersion, now.sync.localVersion);
      case PushNothingToDelete():
        break;
      case PushConflict(:final remote, :final remoteRev):
        if (remote == null) {
          await repo.updateSyncColumns(
              'settings', ShopSettings.docId, {'remote_rev': 0});
          return;
        }
        if (_isOwnEcho(remote, current.updatedAt)) {
          await repo.updateSyncColumns('settings', ShopSettings.docId,
              {'remote_rev': remoteRev, 'dirty': 0});
          return;
        }
        await _setConflict('settings', ShopSettings.docId,
            {...remote, 'rev': remoteRev});
    }
  }

  // ------------------------------------------------- Conflits et erreurs

  Future<List<SyncIssue>> issues() async {
    final out = <SyncIssue>[];
    for (final c in await repo.categories(includeDeleted: true)) {
      if (c.sync.conflictRemote != null || c.sync.syncError != null) {
        out.add(SyncIssue('categories', c.id, 'Catégorie « ${c.name} »',
            error: c.sync.syncError, remote: c.sync.conflictRemote));
      }
    }
    for (final p in await repo.products(includeDeleted: true)) {
      if (p.sync.conflictRemote != null || p.sync.syncError != null) {
        out.add(SyncIssue('products', p.id,
            'Produit « ${p.name} »${p.deleted ? ' (supprimé)' : ''}',
            error: p.sync.syncError, remote: p.sync.conflictRemote));
      }
    }
    final s = await repo.settings();
    if (s.sync.conflictRemote != null || s.sync.syncError != null) {
      out.add(SyncIssue('settings', ShopSettings.docId,
          'Paramètres de la boutique',
          error: s.sync.syncError, remote: s.sync.conflictRemote));
    }
    return out;
  }

  /// Garder la version de cet appareil : elle sera envoyée à la prochaine
  /// synchronisation, en remplaçant celle du serveur.
  Future<void> keepLocal(SyncIssue issue) async {
    final rev = (issue.remote?['rev'] as num?)?.toInt() ?? 0;
    await repo.updateSyncColumns(issue.table, issue.id, {
      'remote_rev': rev,
      'conflict_remote': null,
      'sync_error': null,
      'dirty': 1,
    });
  }

  /// Garder la version du serveur : la modification locale est abandonnée.
  Future<void> keepRemote(SyncIssue issue) async {
    final data = issue.remote;
    if (data == null) return;
    final rev = (data['rev'] as num?)?.toInt() ?? 0;
    final doc = RemoteDoc(
        id: issue.id, data: data, rev: rev, serverUpdatedAtMs: 0);
    // On rend l'élément « propre » pour que l'application l'écrase.
    await repo.updateSyncColumns(issue.table, issue.id, {
      'dirty': 0,
      'remote_rev': rev - 1,
      'conflict_remote': null,
      'sync_error': null,
    });
    switch (issue.table) {
      case 'categories':
        await _applyCategory(doc);
      case 'products':
        await _applyProduct(doc);
      case 'settings':
        await _applySettings(doc);
    }
  }
}
