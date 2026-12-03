import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/media_item.dart';
import '../../models/product.dart';
import '../../models/shop_settings.dart';
import '../../providers/catalog_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/whatsapp_service.dart';
import '../../utils/formatters.dart';
import '../../utils/theme.dart';
import '../../widgets/availability_badge.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/media_image.dart';
import '../../widgets/video_player_view.dart';

class ProductDetailScreen extends StatefulWidget {
  final String productId;
  const ProductDetailScreen({super.key, required this.productId});

  @override
  State<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

class _ProductDetailScreenState extends State<ProductDetailScreen> {
  final _pager = PageController();
  int _page = 0;

  @override
  void dispose() {
    _pager.dispose();
    super.dispose();
  }

  Future<void> _whatsapp(ShopSettings s, Product p) async {
    final ok = await WhatsappService.contactAboutProduct(s, p);
    if (!ok && mounted) {
      showMessage(context,
          'Impossible d\'ouvrir WhatsApp. Numéro : ${s.whatsappNumber}',
          error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final catalog = context.watch<CatalogProvider>();
    final settings = context.watch<SettingsProvider>().settings;
    final p = catalog.productById(widget.productId);
    if (p == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyState(
          icon: Icons.inventory_2_outlined,
          title: 'Produit introuvable',
          message: 'Il a peut-être été retiré du catalogue.',
        ),
      );
    }
    final images = p.orderedImages;
    final category = catalog.categoryById(p.categoryId);
    final theme = Theme.of(context);
    final width = MediaQuery.sizeOf(context).width;

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            expandedHeight: width.clamp(0, 520).toDouble(),
            backgroundColor: theme.scaffoldBackgroundColor,
            flexibleSpace: FlexibleSpaceBar(
              background: images.isEmpty
                  ? const MediaImage(item: null)
                  : Stack(
                      fit: StackFit.expand,
                      children: [
                        PageView.builder(
                          controller: _pager,
                          itemCount: images.length,
                          onPageChanged: (i) => setState(() => _page = i),
                          itemBuilder: (_, i) {
                            final img = MediaImage(item: images[i]);
                            return GestureDetector(
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => _FullscreenGallery(
                                      images: images, initial: i),
                                ),
                              ),
                              child: i == 0
                                  ? Hero(tag: 'product-${p.id}', child: img)
                                  : img,
                            );
                          },
                        ),
                        if (images.length > 1)
                          Positioned(
                            bottom: 14,
                            left: 0,
                            right: 0,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: List.generate(
                                images.length,
                                (i) => AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  margin:
                                      const EdgeInsets.symmetric(horizontal: 3),
                                  width: i == _page ? 18 : 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    color: i == _page
                                        ? Colors.white
                                        : Colors.white54,
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 120),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (images.length > 1) ...[
                    SizedBox(
                      height: 60,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: images.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (_, i) => GestureDetector(
                          onTap: () => _pager.animateToPage(i,
                              duration: const Duration(milliseconds: 250),
                              curve: Curves.easeOut),
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: i == _page
                                    ? theme.colorScheme.secondary
                                    : Colors.transparent,
                                width: 2,
                              ),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: MediaImage(
                                  item: images[i], width: 56, height: 56),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                  ],
                  if (category != null)
                    Text(
                      category.name.toUpperCase(),
                      style: TextStyle(
                        color: theme.colorScheme.secondary,
                        fontSize: 11,
                        letterSpacing: 1.4,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  const SizedBox(height: 6),
                  Text(p.name, style: theme.textTheme.headlineSmall),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          formatFcfa(p.price),
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ),
                      AvailabilityBadge(p.availability),
                    ],
                  ),
                  if (p.availability != Availability.inStock) ...[
                    const SizedBox(height: 16),
                    _PreorderBox(settings: settings),
                  ],
                  if (p.description.trim().isNotEmpty) ...[
                    const _SectionTitle('Description'),
                    Text(p.description,
                        style: const TextStyle(fontSize: 15, height: 1.5)),
                  ],
                  if (p.specs.isNotEmpty) ...[
                    const _SectionTitle('Caractéristiques'),
                    _SpecsTable(specs: p.specs),
                  ],
                  if (p.video != null) ...[
                    const _SectionTitle('Vidéo'),
                    VideoPlayerView(video: p.video!),
                  ],
                  const _SectionTitle('Livraison'),
                  Text(settings.deliveryInfo,
                      style: const TextStyle(fontSize: 14, height: 1.5)),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: AppTheme.whatsappGreen,
            minimumSize: const Size.fromHeight(54),
          ),
          onPressed: () => _whatsapp(settings, p),
          icon: const Icon(Icons.chat),
          label: Text(p.availability == Availability.inStock
              ? 'Commander sur WhatsApp'
              : 'Précommander sur WhatsApp'),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 26, bottom: 10),
        child: Row(
          children: [
            Text(text,
                style: const TextStyle(
                    fontFamily: 'serif',
                    fontSize: 18,
                    fontWeight: FontWeight.w600)),
            const SizedBox(width: 10),
            Expanded(
              child: Container(
                  height: 1,
                  color: Theme.of(context)
                      .colorScheme
                      .secondary
                      .withValues(alpha: 0.35)),
            ),
          ],
        ),
      );
}

class _SpecsTable extends StatelessWidget {
  final List<Spec> specs;
  const _SpecsTable({required this.specs});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFECE8DE)),
      ),
      child: Column(
        children: [
          for (var i = 0; i < specs.length; i++)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                border: i == 0
                    ? null
                    : const Border(top: BorderSide(color: Color(0xFFF1EEE7))),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 2,
                    child: Text(specs[i].label,
                        style: const TextStyle(color: Color(0xFF7A7466))),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 3,
                    child: Text(specs[i].value,
                        style: const TextStyle(fontWeight: FontWeight.w500)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _PreorderBox extends StatelessWidget {
  final ShopSettings settings;
  const _PreorderBox({required this.settings});

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.secondary;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFBF7EE),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(Icons.flight_takeoff, size: 18, color: accent),
            const SizedBox(width: 8),
            Expanded(
                child: Text('Transport aérien : ${settings.airFreightDelay}')),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Icon(Icons.directions_boat_outlined, size: 18, color: accent),
            const SizedBox(width: 8),
            Expanded(
                child:
                    Text('Transport maritime : ${settings.seaFreightDelay}')),
          ]),
          const SizedBox(height: 10),
          Text(settings.preorderTerms,
              style: const TextStyle(
                  fontSize: 13, color: Color(0xFF5E5849), height: 1.4)),
        ],
      ),
    );
  }
}

class _FullscreenGallery extends StatefulWidget {
  final List<MediaItem> images;
  final int initial;
  const _FullscreenGallery({required this.images, required this.initial});

  @override
  State<_FullscreenGallery> createState() => _FullscreenGalleryState();
}

class _FullscreenGalleryState extends State<_FullscreenGallery> {
  late final PageController _c = PageController(initialPage: widget.initial);
  late int _i = widget.initial;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text('${_i + 1} / ${widget.images.length}',
            style: const TextStyle(color: Colors.white, fontSize: 16)),
      ),
      body: PageView.builder(
        controller: _c,
        itemCount: widget.images.length,
        onPageChanged: (i) => setState(() => _i = i),
        itemBuilder: (_, i) => InteractiveViewer(
          maxScale: 4,
          child: Center(
              child: MediaImage(item: widget.images[i], fit: BoxFit.contain)),
        ),
      ),
    );
  }
}
