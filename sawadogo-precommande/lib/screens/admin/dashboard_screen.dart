import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../providers/admin_session_provider.dart';
import '../../providers/catalog_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/sync_provider.dart';
import '../../utils/formatters.dart';
import '../../widgets/availability_badge.dart';
import '../../widgets/brand_logo.dart';
import '../../widgets/media_image.dart';
import '../../widgets/sync_status_chip.dart';
import 'backup_screen.dart';
import 'categories_screen.dart';
import 'product_form_screen.dart';
import 'products_screen.dart';
import 'settings_screen.dart';
import 'sync_screen.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  void _go(BuildContext context, Widget page) => Navigator.push(
      context, MaterialPageRoute(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final catalog = context.watch<CatalogProvider>();
    final settings = context.watch<SettingsProvider>().settings;
    final stats = catalog.stats;
    final width = MediaQuery.sizeOf(context).width;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tableau de bord'),
        actions: [
          IconButton(
            tooltip: 'Verrouiller',
            icon: const Icon(Icons.lock_outline),
            onPressed: () => context.read<AdminSessionProvider>().lock(),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'add-product',
        onPressed: () => _go(context, const ProductFormScreen()),
        icon: const Icon(Icons.add),
        label: const Text('Nouveau produit'),
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          final s = context.read<SyncProvider>();
          if (s.cloudConfigured) {
            await s.syncNow();
          } else {
            await catalog.load();
          }
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
          children: [
            Row(
              children: [
                BrandLogo(settings: settings, scale: 0.8,
                    forceTypographic: true),
                const Spacer(),
                SyncStatusChip(
                    onTap: () => _go(context, const SyncScreen())),
              ],
            ),
            const SizedBox(height: 18),
            GridView.count(
              crossAxisCount: width >= 700 ? 5 : 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1.7,
              children: [
                _Stat('Produits', stats.products, Icons.inventory_2_outlined),
                _Stat('Catégories', stats.categories,
                    Icons.category_outlined),
                _Stat('Disponibles', stats.inStock,
                    Icons.check_circle_outline),
                _Stat('Sur précommande', stats.preorder, Icons.schedule),
                _Stat('Indisponibles', stats.unavailable, Icons.block),
              ],
            ),
            const SizedBox(height: 22),
            const _Heading('Accès rapide'),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _Quick('Catalogue', Icons.grid_view_rounded,
                    () => _go(context, const ProductsScreen())),
                _Quick('Catégories', Icons.category_outlined,
                    () => _go(context, const CategoriesScreen())),
                _Quick('Paramètres', Icons.tune,
                    () => _go(context, const SettingsScreen())),
                _Quick('Synchronisation', Icons.cloud_sync_outlined,
                    () => _go(context, const SyncScreen())),
                _Quick('Sauvegarde', Icons.save_alt_outlined,
                    () => _go(context, const BackupScreen())),
                _Quick('Voir la boutique', Icons.storefront_outlined,
                    () => Navigator.of(context).popUntil((r) => r.isFirst)),
              ],
            ),
            const SizedBox(height: 22),
            const _Heading('Derniers produits ajoutés'),
            if (catalog.latest.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Text('Aucun produit. Ajoutez votre premier produit '
                      'avec le bouton « Nouveau produit ».'),
                ),
              )
            else
              Card(
                child: Column(
                  children: [
                    for (final p in catalog.latest)
                      ListTile(
                        leading: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: MediaImage(
                              item: p.mainImage, width: 48, height: 48),
                        ),
                        title: Text(p.name,
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(formatFcfa(p.price)),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AvailabilityBadge(p.availability, compact: true),
                            const SizedBox(width: 6),
                            ItemSyncIcon(p.sync.status),
                          ],
                        ),
                        onTap: () => _go(
                            context, ProductFormScreen(productId: p.id)),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  final String text;
  const _Heading(this.text);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(text,
            style: const TextStyle(
                fontFamily: 'serif',
                fontSize: 17,
                fontWeight: FontWeight.w600)),
      );
}

class _Stat extends StatelessWidget {
  final String label;
  final int value;
  final IconData icon;
  const _Stat(this.label, this.value, this.icon);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Icon(icon, size: 20, color: theme.colorScheme.secondary),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$value',
                    style: const TextStyle(
                        fontSize: 24, fontWeight: FontWeight.w700)),
                Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 12.5, color: Color(0xFF7A7466))),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Quick extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  const _Quick(this.label, this.icon, this.onTap);

  @override
  Widget build(BuildContext context) {
    final w = (MediaQuery.sizeOf(context).width - 32 - 20) / 3;
    return SizedBox(
      width: w.clamp(96, 180).toDouble(),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 6),
            child: Column(
              children: [
                Icon(icon, color: Theme.of(context).colorScheme.primary),
                const SizedBox(height: 8),
                Text(label,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    style: const TextStyle(fontSize: 12.5)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
