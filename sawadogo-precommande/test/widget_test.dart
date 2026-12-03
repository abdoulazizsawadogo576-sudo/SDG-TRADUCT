import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:sawadogo_precommande/models/product.dart';
import 'package:sawadogo_precommande/providers/admin_session_provider.dart';
import 'package:sawadogo_precommande/providers/app_services.dart';
import 'package:sawadogo_precommande/providers/settings_provider.dart';
import 'package:sawadogo_precommande/providers/sync_provider.dart';
import 'package:sawadogo_precommande/screens/client/product_detail_screen.dart';
import 'package:sawadogo_precommande/screens/client/shop_home_screen.dart';
import 'package:sawadogo_precommande/services/admin_auth_service.dart';
import 'package:sawadogo_precommande/services/cloud_auth_service.dart';
import 'package:sawadogo_precommande/utils/theme.dart';

import 'support/fake_remote_gateway.dart';
import 'support/test_device.dart';

void main() {
  testWidgets('boutique : recherche et ouverture d\'une fiche produit',
      (tester) async {
    await initializeDateFormatting('fr_FR');
    late TestDevice d;
    late SettingsProvider settings;
    late SyncProvider sync;
    await tester.runAsync(() async {
      d = await TestDevice.create(FakeServer());
      final now = DateTime.now().millisecondsSinceEpoch;
      for (final (name, price, cat) in [
        ('iPhone 15 Pro', 650000, 'cat-telephones-et-tablettes'),
        ('Montre GT4', 45000, 'cat-montres-connectees'),
      ]) {
        await d.catalog.saveProduct(Product(
            id: d.catalog.newProductId(),
            name: name,
            price: price,
            categoryId: cat,
            specs: const [Spec('Garantie', '6 mois')],
            createdAt: now,
            updatedAt: now));
      }
      settings = SettingsProvider(d.repo, d.media);
      await settings.load();
      sync = SyncProvider(
          sync: d.sync,
          repo: d.repo,
          cloudAuth: CloudAuthService(),
          onDataChanged: () async {});
    });

    final services = AppServices(
      repo: d.repo,
      media: d.media,
      remote: d.remote,
      sync: d.sync,
      adminAuth: AdminAuthService(MemorySecureStore()),
      cloudAuth: CloudAuthService(),
      backup: d.backup,
    );

    await tester.binding.setSurfaceSize(const Size(400, 900));
    await tester.pumpWidget(MultiProvider(
      providers: [
        Provider<AppServices>.value(value: services),
        ChangeNotifierProvider.value(value: settings),
        ChangeNotifierProvider.value(value: d.catalog),
        ChangeNotifierProvider.value(value: sync),
        ChangeNotifierProvider(create: (_) => AdminSessionProvider()),
      ],
      child: MaterialApp(
        theme: AppTheme.build(settings.settings),
        home: const ShopHomeScreen(),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('SAWADOGO'), findsOneWidget);
    expect(find.text('iPhone 15 Pro'), findsOneWidget);
    expect(find.text('Montre GT4'), findsOneWidget);
    expect(find.text('650 000 FCFA'), findsOneWidget);
    // Seules les catégories non vides sont proposées.
    expect(find.text('Montres connectées', skipOffstage: false),
        findsOneWidget);
    expect(find.text('Gaming'), findsNothing);

    await tester.enterText(find.byType(TextField), 'montre');
    await tester.pumpAndSettle();
    expect(find.text('iPhone 15 Pro'), findsNothing);
    expect(find.text('Montre GT4'), findsOneWidget);

    await tester.tap(find.text('Montre GT4'));
    await tester.pumpAndSettle();
    expect(find.byType(ProductDetailScreen), findsOneWidget);
    expect(find.text('Précommander sur WhatsApp'), findsOneWidget);
    expect(find.text('Garantie'), findsOneWidget);

    await tester.runAsync(d.dispose);
  });
}
