import 'package:flutter_test/flutter_test.dart';
import 'package:sawadogo_precommande/database/app_database.dart';
import 'package:sawadogo_precommande/models/media_item.dart';
import 'package:sawadogo_precommande/models/product.dart';
import 'package:sawadogo_precommande/models/sync_meta.dart';

import 'support/fake_remote_gateway.dart';
import 'support/test_device.dart';

Future<Product> addProduct(TestDevice d, String name,
    {int price = 10000, String? categoryId, bool withImage = true}) async {
  final id = d.catalog.newProductId();
  final media = <MediaItem>[];
  if (withImage) {
    media.add(await d.catalog.importMedia(
        id, await d.fakeImage('$name.jpg'), MediaType.image));
  }
  final now = DateTime.now().millisecondsSinceEpoch;
  return d.catalog.saveProduct(Product(
    id: id,
    name: name,
    price: price,
    categoryId: categoryId,
    media: media,
    mainMediaId: media.isEmpty ? null : media.first.id,
    createdAt: now,
    updatedAt: now,
  ));
}

void main() {
  late FakeServer server;
  late TestDevice admin;
  late TestDevice client;

  setUp(() async {
    server = FakeServer()..admins.add('admin-uid');
    admin = await TestDevice.create(server, user: 'admin-uid');
    client = await TestDevice.create(server);
  });

  tearDown(() async {
    await admin.dispose();
    await client.dispose();
  });

  test('les 11 catégories par défaut ont des identifiants stables', () async {
    final cats = await admin.repo.categories();
    expect(cats, hasLength(11));
    expect(cats.first.name, 'Téléphones et tablettes');
    expect(cats.first.id, 'cat-telephones-et-tablettes');
    expect(AppDatabase.defaultCategoryId('Électronique'), 'cat-electronique');
  });

  test('envoi : médias puis document, marqué synchronisé après confirmation',
      () async {
    final p = await addProduct(admin, 'iPhone 15',
        categoryId: 'cat-telephones-et-tablettes');
    expect(p.sync.status, SyncStatus.pending);

    final r = await admin.sync.run();
    expect(r.ok, isTrue, reason: r.errors.join());
    // 11 catégories + 1 produit.
    expect(r.pushed, 12);

    final doc = server.doc('products', p.id)!;
    expect(doc['name'], 'iPhone 15');
    expect(doc['rev'], 1);
    expect(doc['updatedBy'], 'admin-uid');
    final media = (doc['media'] as List).single as Map;
    expect(media['url'], startsWith('https://storage.example/products/'));
    expect(media.containsKey('localPath'), isFalse,
        reason: 'aucun chemin local ne doit être publié');
    expect(server.files.keys.single, 'products/${p.id}/${media['id']}.jpg');

    final local = await admin.repo.product(p.id);
    expect(local!.sync.status, SyncStatus.synced);
    expect(local.sync.remoteRev, 1);
    expect(local.media.single.localPath, isNotNull,
        reason: 'la copie locale est conservée pour le hors-ligne');
    expect((await admin.repo.syncCounts()).pending, 0);
  });

  test('un client reçoit le catalogue mais ne peut rien envoyer', () async {
    await addProduct(admin, 'Montre GT4', price: 45000);
    await admin.sync.run();

    final r = await client.sync.run();
    expect(r.ok, isTrue);
    expect(r.pushSkippedNotSignedIn, isTrue);
    await client.catalog.load();
    expect(client.catalog.products.single.name, 'Montre GT4');
    expect(client.catalog.products.single.mainImage!.remoteUrl, isNotNull);
    expect(server.collections['products'], hasLength(1));
  });

  test('un compte non administrateur est refusé par le serveur', () async {
    final intruder = await TestDevice.create(server, user: 'not-admin');
    await addProduct(intruder, 'Faux produit');
    final r = await intruder.sync.run();
    expect(r.ok, isFalse);
    expect(server.collections['products'], isNull);
    final p = (await intruder.repo.products()).single;
    expect(p.sync.dirty, isTrue, reason: 'jamais marqué synchronisé');
    expect(r.errors.first, contains('refusé'));
    await intruder.dispose();
  });

  test('échec réseau : rien n\'est marqué synchronisé, nouvel essai OK',
      () async {
    final p = await addProduct(admin, 'Casque', withImage: false);
    await admin.sync.run(); // catégories + produit
    await admin.catalog.saveProduct(
        (await admin.repo.product(p.id))!.copyWith(price: 20000));

    admin.remote.failNextPush = true;
    final r1 = await admin.sync.run();
    expect(r1.ok, isFalse);
    var local = await admin.repo.product(p.id);
    expect(local!.sync.dirty, isTrue);
    expect(local.sync.status, SyncStatus.error);
    expect(server.doc('products', p.id)!['price'], 10000);

    final r2 = await admin.sync.run();
    expect(r2.ok, isTrue);
    local = await admin.repo.product(p.id);
    expect(local!.sync.status, SyncStatus.synced);
    expect(server.doc('products', p.id)!['price'], 20000);
    expect(server.doc('products', p.id)!['rev'], 2);
  });

  test('pas de doublon si la confirmation du serveur est perdue', () async {
    final p = await addProduct(admin, 'Lunettes', withImage: false);
    await admin.sync.run();
    await admin.catalog.saveProduct(
        (await admin.repo.product(p.id))!.copyWith(name: 'Lunettes Ray'));
    admin.remote.loseNextPushResponse = true;
    await admin.sync.run(); // écrit côté serveur, mais réponse perdue
    expect((await admin.repo.product(p.id))!.sync.dirty, isTrue);

    final r = await admin.sync.run();
    expect(r.ok, isTrue);
    final local = (await admin.repo.product(p.id))!;
    expect(local.sync.status, SyncStatus.synced);
    expect(local.sync.remoteRev, 2);
    expect(server.collections['products'], hasLength(1));
    expect(server.doc('products', p.id)!['rev'], 2);
  });

  test('conflit entre deux appareils, puis résolution', () async {
    final admin2 = await TestDevice.create(server, user: 'admin-uid');
    final p = await addProduct(admin, 'Sac', withImage: false);
    await admin.sync.run();
    await admin2.sync.run();

    // Les deux modifient le même produit hors ligne.
    await admin.catalog.saveProduct(
        (await admin.repo.product(p.id))!.copyWith(price: 11111));
    await admin2.catalog.saveProduct(
        (await admin2.repo.product(p.id))!.copyWith(price: 22222));

    await admin.sync.run();
    expect(server.doc('products', p.id)!['price'], 11111);

    final r = await admin2.sync.run();
    expect(r.conflicts, 1);
    expect(server.doc('products', p.id)!['price'], 11111,
        reason: 'la version serveur n\'est pas écrasée silencieusement');
    final issues = await admin2.sync.issues();
    expect(issues.single.remote!['price'], 11111);

    // Choix : garder la version de cet appareil.
    await admin2.sync.keepLocal(issues.single);
    await admin2.sync.run();
    expect(server.doc('products', p.id)!['price'], 22222);
    expect(server.doc('products', p.id)!['rev'], 3);

    // L'autre appareil reçoit la version retenue.
    await admin.sync.run();
    expect((await admin.repo.product(p.id))!.price, 22222);
    await admin2.dispose();
  });

  test('conflit résolu en gardant la version en ligne', () async {
    final admin2 = await TestDevice.create(server, user: 'admin-uid');
    final p = await addProduct(admin, 'Tablette', withImage: false);
    await admin.sync.run();
    await admin2.sync.run();
    await admin.catalog.saveProduct(
        (await admin.repo.product(p.id))!.copyWith(name: 'Tablette A'));
    await admin2.catalog.saveProduct(
        (await admin2.repo.product(p.id))!.copyWith(name: 'Tablette B'));
    await admin.sync.run();
    await admin2.sync.run();
    final issue = (await admin2.sync.issues()).single;
    await admin2.sync.keepRemote(issue);
    final local = (await admin2.repo.product(p.id))!;
    expect(local.name, 'Tablette A');
    expect(local.sync.status, SyncStatus.synced);
    await admin2.sync.run();
    expect(server.doc('products', p.id)!['name'], 'Tablette A');
    await admin2.dispose();
  });

  test('suppression propagée : document marqué supprimé, fichiers effacés',
      () async {
    final p = await addProduct(admin, 'Chaussures');
    await admin.sync.run();
    await client.sync.run();
    expect(server.files, hasLength(1));

    await admin.catalog.deleteProduct((await admin.repo.product(p.id))!);
    expect(admin.catalog.products, isEmpty);
    await admin.sync.run();
    expect(server.doc('products', p.id)!['deleted'], isTrue);
    expect(server.files, isEmpty);
    expect(await admin.repo.product(p.id), isNull,
        reason: 'purgé localement après confirmation');

    await client.sync.run();
    expect(await client.repo.product(p.id), isNull);
  });

  test('produit supprimé avant tout envoi : rien n\'est créé en ligne',
      () async {
    await admin.sync.run();
    final p = await addProduct(admin, 'Brouillon', withImage: false);
    await admin.catalog.deleteProduct(p);
    await admin.sync.run();
    expect(server.collections['products']?[p.id], isNull);
    expect(await admin.repo.product(p.id), isNull);
  });

  test('supprimer une catégorie réaffecte ses produits sans les supprimer',
      () async {
    const gaming = 'cat-gaming';
    const autres = 'cat-autres';
    final a = await addProduct(admin, 'Manette', categoryId: gaming);
    final b = await addProduct(admin, 'Casque VR', categoryId: gaming);
    await admin.sync.run();

    await admin.catalog.deleteCategory(gaming, reassignTo: autres);
    expect(admin.catalog.products, hasLength(2));
    expect(admin.catalog.products.every((p) => p.categoryId == autres), isTrue);
    expect(admin.catalog.categoryById(gaming), isNull);

    final r = await admin.sync.run();
    expect(r.ok, isTrue);
    expect(server.doc('products', a.id)!['categoryId'], autres);
    expect(server.doc('products', b.id)!['categoryId'], autres);
    expect(server.doc('categories', gaming)!['deleted'], isTrue);

    await client.sync.run();
    await client.catalog.load();
    expect(client.catalog.products, hasLength(2));
    expect(client.catalog.categoryById(gaming), isNull);
  });

  test('réorganisation et renommage des catégories synchronisés', () async {
    await admin.sync.run();
    await admin.catalog.reorderCategories(10, 0); // « Autres » en premier
    await admin.catalog.renameCategory('cat-autres', 'Divers');
    await admin.sync.run();
    await client.sync.run();
    final cats = await client.repo.categories();
    expect(cats.first.name, 'Divers');
    expect(cats, hasLength(11), reason: 'pas de doublon des catégories');
  });

  test('paramètres : envoi du logo et réception par les clients', () async {
    final logo = await admin.media
        .importFile(await admin.fakeImage('logo.png'),
            type: MediaType.image, folder: 'branding');
    final s = await admin.repo.settings();
    await admin.repo.saveSettings(s.copyWith(
        whatsappNumber: '+226 70 00 00 00', logo: logo, shopName: 'Test'));
    final r = await admin.sync.run();
    expect(r.ok, isTrue, reason: r.errors.join());
    final doc = server.doc('config', 'shop')!;
    expect(doc['whatsappNumber'], '+226 70 00 00 00');
    expect((doc['logo'] as Map)['storagePath'], startsWith('branding/logo-'));

    await client.sync.run();
    final cs = await client.repo.settings();
    expect(cs.shopName, 'Test');
    expect(cs.logo!.remoteUrl, isNotNull);
    expect(cs.sync.dirty, isFalse);
  });

  test('les valeurs par défaut d\'un client ne sont jamais envoyées', () async {
    final r = await admin.sync.run();
    expect(r.ok, isTrue);
    expect(server.doc('config', 'shop'), isNull);
  });

  test('hors ligne : erreur claire, données intactes', () async {
    await addProduct(admin, 'Gadget', withImage: false);
    admin.remote.online = false;
    final r = await admin.sync.run();
    expect(r.ok, isFalse);
    expect(r.errors.first, contains('connexion'));
    expect((await admin.repo.syncCounts()).pending, greaterThan(0));
  });
}
