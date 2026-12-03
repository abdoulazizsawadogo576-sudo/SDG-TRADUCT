import 'dart:io';

import 'package:flutter/foundation.dart';

import '../database/catalog_repository.dart';
import '../models/media_item.dart';
import '../models/shop_settings.dart';
import '../services/media_service.dart';

class SettingsProvider extends ChangeNotifier {
  final CatalogRepository repo;
  final MediaService media;

  SettingsProvider(this.repo, this.media);

  ShopSettings _settings = ShopSettings.defaults();
  ShopSettings get settings => _settings;

  Future<void> load() async {
    _settings = await repo.settings();
    notifyListeners();
  }

  /// Enregistre durablement. Les images remplacées sont supprimées de
  /// l'appareil ; [newLogo]/[newBanner] sont des fichiers choisis dans la
  /// galerie.
  Future<void> save(
    ShopSettings updated, {
    File? newLogo,
    File? newBanner,
    bool removeLogo = false,
    bool removeBanner = false,
  }) async {
    var s = updated;
    final old = _settings;
    if (newLogo != null) {
      final m = await media.importFile(newLogo,
          type: MediaType.image, folder: 'branding');
      s = s.copyWith(logo: m);
    } else if (removeLogo) {
      s = s.copyWith(clearLogo: true);
    }
    if (newBanner != null) {
      final m = await media.importFile(newBanner,
          type: MediaType.image, folder: 'branding');
      s = s.copyWith(banner: m);
    } else if (removeBanner) {
      s = s.copyWith(clearBanner: true);
    }
    _settings = await repo.saveSettings(s);
    for (final m in [old.logo, old.banner]) {
      if (m != null && m.id != _settings.logo?.id && m.id != _settings.banner?.id) {
        await media.deleteLocal(m);
      }
    }
    notifyListeners();
  }
}
