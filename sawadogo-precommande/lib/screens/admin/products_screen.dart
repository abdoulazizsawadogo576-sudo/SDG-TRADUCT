import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/product.dart';
import '../../providers/catalog_provider.dart';
import '../../utils/formatters.dart';
import '../../widgets/availability_badge.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/media_image.dart';
import '../../widgets/sync_status_chip.dart';
import 'product_form_screen.dart';

class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key});

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  String _query = '';
  String? _categoryId;
  Availability? _availability;

  @override
  Widget build(BuildContext context) {
    final catalog = context.watch<CatalogProvider>();
    var list = catalog.filter(query: _query, categoryId: _categoryId);
    if (_availability != null) {
      list = list.where((p) => p.availability == _availability).toList();
    }
    if (_categoryId != null && catalog.categoryById(_categoryId) == null) {
      _categoryId = null;
    }

    return Scaffold(
      appBar: AppBar(title: Text('Catalogue (${catalog.products.length})')),
      floatingActionButton: FloatingActionButton(
        heroTag: 'add-product-list',
        tooltip: 'Ajouter un produit',
        onPressed: () => Navigator.push(context,
            MaterialPageRoute(builder: (_) => const ProductFormScreen())),
        child: const Icon(Icons.add),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: const InputDecoration(
                hintText: 'Rechercher…',
                prefixIcon: Icon(Icons.search),
              ),
            ),
          ),
          SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              children: [
                _Filter<String?>(
                  label: _categoryId == null
                      ? 'Toutes catégories'
                      : catalog.categoryById(_categoryId)!.name,
                  active: _categoryId != null,
                  options: {
                    null: 'Toutes catégories',
                    for (final c in catalog.categories) c.id: c.name,
                  },
                  onSelected: (v) => setState(() => _categoryId = v),
                ),
                const SizedBox(width: 8),
                _Filter<Availability?>(
                  label: _availability?.label ?? 'Toutes disponibilités',
                  active: _availability != null,
                  options: {
                    null: 'Toutes disponibilités',
                    for (final a in Availability.values) a: a.label,
                  },
                  onSelected: (v) => setState(() => _availability = v),
                ),
              ],
            ),
          ),
          Expanded(
            child: list.isEmpty
                ? EmptyState(
                    icon: Icons.inventory_2_outlined,
                    title: catalog.products.isEmpty
                        ? 'Aucun produit'
                        : 'Aucun résultat',
                    message: catalog.products.isEmpty
                        ? 'Appuyez sur + pour ajouter votre premier produit.'
                        : null,
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                    itemCount: list.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      final p = list[i];
                      return Card(
                        clipBehavior: Clip.antiAlias,
                        child: ListTile(
                          contentPadding:
                              const EdgeInsets.fromLTRB(10, 6, 12, 6),
                          leading: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: MediaImage(
                                item: p.mainImage, width: 56, height: 56),
                          ),
                          title: Text(p.name,
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Row(
                              children: [
                                Text(formatFcfa(p.price),
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w600)),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: AvailabilityBadge(p.availability,
                                      compact: true),
                                ),
                              ],
                            ),
                          ),
                          trailing: ItemSyncIcon(p.sync.status),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) =>
                                    ProductFormScreen(productId: p.id)),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _Filter<T> extends StatelessWidget {
  final String label;
  final bool active;
  final Map<T, String> options;
  final ValueChanged<T> onSelected;

  const _Filter({
    required this.label,
    required this.active,
    required this.options,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<T>(
      onSelected: onSelected,
      itemBuilder: (_) => [
        for (final e in options.entries)
          PopupMenuItem<T>(value: e.key, child: Text(e.value)),
      ],
      child: Chip(
        label: Text(label,
            style: TextStyle(color: active ? Colors.white : null)),
        backgroundColor:
            active ? Theme.of(context).colorScheme.primary : Colors.white,
        deleteIcon: Icon(Icons.arrow_drop_down,
            color: active ? Colors.white : null),
        onDeleted: null,
        avatar: Icon(Icons.filter_list,
            size: 16, color: active ? Colors.white : null),
      ),
    );
  }
}
