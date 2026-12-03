import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sawadogo_precommande/models/media_item.dart';
import 'package:sawadogo_precommande/models/product.dart';
import 'package:sawadogo_precommande/services/backup_service.dart';

import 'support/fake_remote_gateway.dart';
import 'support/test_device.dart';

void main() {
  test('sauvegarde puis restauration complète sur un autre appareil',
      () async {
    final server = FakeServer();
    final a = await TestDevice.create(server);
    final b = await TestDevice.create(server);

    final id = a.catalog.newProductId();
    final img = await a.catalog
        .importMedia(id, await a.fakeImage('x.jpg'), MediaType.image);
    final now = DateTime.now().millisecondsSinceEpoch;
    await a.catalog.saveProduct(Product(
      id: id,
      name: 'Robe',
      price: 15000,
      categoryId: 'cat-vetements',
      specs: const [Spec('Taille', 'M')],
      media: [img],
      createdAt: now,
      updatedAt: now,
    ));
    await a.catalog.deleteCategory('cat-gadgets');

    final zip = await a.backup.createBackup();
    final info = await b.backup.inspect(zip);
    expect(info.products, 1);
    expect(info.categories, 10);

    await b.backup.restore(zip);
    await b.catalog.load();
    final p = b.catalog.products.single;
    expect(p.name, 'Robe');
    expect(p.specs.single.value, 'M');
    expect(b.media.localFile(p.media.single), isNotNull,
        reason: 'la photo est restaurée');
    expect(b.catalog.categories, hasLength(10));

    await a.dispose();
    await b.dispose();
  });

  test('refuse un fichier qui n\'est pas une sauvegarde', () async {
    final d = await TestDevice.create(FakeServer());
    final f = File('${d.dir.path}/autre.zip');
    final enc = ZipFileEncoder()..create(f.path);
    enc.addArchiveFile(ArchiveFile.string('hello.txt', 'bonjour'));
    await enc.close();
    expect(() => d.backup.inspect(f), throwsA(isA<BackupException>()));
    await d.dispose();
  });

  test('protège contre les chemins malveillants (zip slip)', () async {
    final d = await TestDevice.create(FakeServer());
    expect(() => d.media.resolve('../../etc/passwd'), throwsArgumentError);
    await d.dispose();
  });
}
