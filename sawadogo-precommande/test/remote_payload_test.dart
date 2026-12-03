import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sawadogo_precommande/models/category.dart';
import 'package:sawadogo_precommande/models/media_item.dart';
import 'package:sawadogo_precommande/models/product.dart';
import 'package:sawadogo_precommande/models/shop_settings.dart';

/// Exporte les données exactement telles que l'application les publie,
/// pour que firebase/tests/rules.test.mjs les soumette aux règles réelles.
void main() {
  test('exporte les charges utiles publiées', () async {
    const media = MediaItem(
      id: 'm1',
      type: MediaType.image,
      localPath: 'media/products/p1/m1.jpg',
      remoteUrl: 'https://example.com/m1.jpg',
      storagePath: 'products/p1/m1.jpg',
    );
    const notUploaded = MediaItem(
        id: 'm2', type: MediaType.video, localPath: 'media/products/p1/m2.mp4');
    final p = Product(
      id: 'p1',
      name: 'iPhone 15 Pro',
      description: 'Neuf, sous blister.',
      specs: const [Spec('Mémoire', '256 Go')],
      price: 650000,
      categoryId: 'cat-telephones-et-tablettes',
      media: const [media, notUploaded],
      mainMediaId: 'm1',
      createdAt: 1,
      updatedAt: 2,
    );
    final payloads = {
      'product': p.toRemote(),
      'productNoCategory': p.copyWith(clearCategory: true).toRemote(),
      'productDeleted':
          p.copyWith(deleted: true, media: const []).toRemote(),
      'category': const ShopCategory(
              id: 'cat-gaming', name: 'Gaming', position: 7, updatedAt: 3)
          .toRemote(),
      'settings': ShopSettings.defaults()
          .copyWith(logo: media, updatedAt: 4)
          .toRemote(),
    };
    final remoteMedia = (payloads['product']!['media'] as List);
    expect(remoteMedia, hasLength(1), reason: 'médias non envoyés exclus');
    expect(jsonEncode(payloads), isNot(contains('localPath')));
    final f = File('firebase/tests/fixtures/payloads.json');
    await f.create(recursive: true);
    await f.writeAsString(const JsonEncoder.withIndent('  ').convert(payloads));
  });
}
