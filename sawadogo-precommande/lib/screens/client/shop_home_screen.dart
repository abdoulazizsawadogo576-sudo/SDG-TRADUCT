import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/shop_settings.dart';
import '../../providers/catalog_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/sync_provider.dart';
import '../../services/whatsapp_service.dart';
import '../../utils/constants.dart';
import '../../utils/formatters.dart';
import '../../utils/theme.dart';
import '../../widgets/brand_logo.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/media_image.dart';
import '../../widgets/product_card.dart';
import '../admin/admin_gate.dart';
import 'product_detail_screen.dart';
import 'shop_info_screen.dart';

class ShopHomeScreen extends StatefulWidget {
  const ShopHomeScreen({super.key});

  @override
  State<ShopHomeScreen> createState() => _ShopHomeScreenState();
}

class _ShopHomeScreenState extends State<ShopHomeScreen> {
  final _search = TextEditingController();
  String _query = '';
  String? _categoryId;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final sync = context.read<SyncProvider>();
    if (!sync.cloudConfigured) {
      await context.read<CatalogProvider>().load();
      return;
    }
    final r = await sync.syncNow();
    if (!mounted || r == null) return;
    if (!r.ok) {
      showMessage(context, 'Mise à jour impossible : ${r.errors.first}',
          error: true);
    }
  }

  Future<void> _contact(ShopSettings s) async {
    final ok = await WhatsappService.contactShop(s);
    if (!ok && mounted) {
      showMessage(context, 'WhatsApp est introuvable sur cet appareil.',
          error: true);
    }
  }

  void _openAdmin() => Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => const AdminGate()));

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>().settings;
    final catalog = context.watch<CatalogProvider>();
    final sync = context.watch<SyncProvider>();
    final cats = catalog.nonEmptyCategories;
    if (_categoryId != null && !cats.any((c) => c.id == _categoryId)) {
      _categoryId = null;
    }
    final products = catalog.filter(query: _query, categoryId: _categoryId);
    final width = MediaQuery.sizeOf(context).width;
    final columns = width >= 1000 ? 4 : (width >= 640 ? 3 : 2);

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _refresh,
        color: Theme.of(context).colorScheme.secondary,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverAppBar(
              floating: true,
              snap: true,
              toolbarHeight: 68,
              centerTitle: true,
              title: BrandLogo(settings: settings, scale: 0.95),
              leading: IconButton(
                tooltip: 'Livraison et conditions',
                icon: const Icon(Icons.info_outline),
                onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const ShopInfoScreen())),
              ),
              actions: [
                PopupMenuButton<String>(
                  tooltip: 'Menu',
                  onSelected: (v) {
                    if (v == 'admin') _openAdmin();
                    if (v == 'contact') _contact(settings);
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'contact',
                      child: ListTile(
                        leading: Icon(Icons.chat_outlined),
                        title: Text('Nous contacter'),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                    PopupMenuItem(
                      value: 'admin',
                      child: ListTile(
                        leading: Icon(Icons.lock_outline),
                        title: Text('Espace administrateur'),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            SliverToBoxAdapter(child: _Banner(settings: settings)),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: TextField(
                  controller: _search,
                  textInputAction: TextInputAction.search,
                  onChanged: (v) => setState(() => _query = v),
                  decoration: InputDecoration(
                    hintText: 'Rechercher un produit…',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Effacer',
                            icon: const Icon(Icons.close),
                            onPressed: () {
                              _search.clear();
                              setState(() => _query = '');
                            },
                          ),
                  ),
                ),
              ),
            ),
            if (cats.isNotEmpty)
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 50,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 6),
                    children: [
                      _CatChip(
                        label: 'Tout',
                        selected: _categoryId == null,
                        onTap: () => setState(() => _categoryId = null),
                      ),
                      for (final c in cats)
                        _CatChip(
                          label: c.name,
                          selected: _categoryId == c.id,
                          onTap: () => setState(() => _categoryId =
                              _categoryId == c.id ? null : c.id),
                        ),
                    ],
                  ),
                ),
              ),
            if (!catalog.loaded)
              const SliverFillRemaining(
                  child: Center(child: CircularProgressIndicator()))
            else if (products.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: EmptyState(
                  icon: Icons.inventory_2_outlined,
                  title: catalog.products.isEmpty
                      ? 'Le catalogue arrive bientôt'
                      : 'Aucun produit trouvé',
                  message: catalog.products.isEmpty
                      ? (sync.cloudConfigured
                          ? 'Tirez vers le bas pour actualiser.'
                          : 'Aucun produit pour le moment.')
                      : 'Essayez un autre mot ou une autre catégorie.',
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                sliver: SliverGrid(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    mainAxisExtent: (width - 32 - 12 * (columns - 1)) /
                            columns +
                        96,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (context, i) {
                      final p = products[i];
                      return ProductCard(
                        product: p,
                        categoryName: catalog.categoryById(p.categoryId)?.name,
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) =>
                                  ProductDetailScreen(productId: p.id)),
                        ),
                      );
                    },
                    childCount: products.length,
                  ),
                ),
              ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                child: Column(
                  children: [
                    if (sync.cloudConfigured && sync.lastSyncAt != null)
                      Text(
                        'Catalogue mis à jour le '
                        '${formatDateTime(sync.lastSyncAt!)}',
                        style: const TextStyle(
                            fontSize: 12, color: Color(0xFF8C8577)),
                      ),
                    const SizedBox(height: 4),
                    Text(
                      '${settings.shopName} ${AppConstants.flags}',
                      style: const TextStyle(
                          fontSize: 12, color: Color(0xFF8C8577)),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'wa-shop',
        backgroundColor: AppTheme.whatsappGreen,
        foregroundColor: Colors.white,
        onPressed: () => _contact(settings),
        icon: const Icon(Icons.chat),
        label: const Text('WhatsApp'),
      ),
    );
  }
}

class _CatChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _CatChip(
      {required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        showCheckmark: false,
        onSelected: (_) => onTap(),
        labelStyle: TextStyle(
          color: selected ? Colors.white : primary,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
        ),
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  final ShopSettings settings;
  const _Banner({required this.settings});

  @override
  Widget build(BuildContext context) {
    final accent = Color(settings.accentColor);
    if (settings.banner != null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: AspectRatio(
            aspectRatio: 16 / 7,
            child: MediaImage(item: settings.banner),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
        decoration: BoxDecoration(
          color: Color(settings.primaryColor),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'IMPORTÉ DE CHINE 🇨🇳 · LIVRÉ AU BURKINA 🇧🇫',
              style: TextStyle(
                color: accent,
                fontSize: 10.5,
                letterSpacing: 1.6,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              settings.description,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontFamily: 'serif',
                fontSize: 17,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 12),
            Container(width: 40, height: 1.5, color: accent),
          ],
        ),
      ),
    );
  }
}
