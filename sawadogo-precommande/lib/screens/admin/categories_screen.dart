import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/category.dart';
import '../../providers/catalog_provider.dart';
import '../../providers/sync_provider.dart';
import '../../utils/validators.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/sync_status_chip.dart';

class CategoriesScreen extends StatelessWidget {
  const CategoriesScreen({super.key});

  void _changed(BuildContext context) => context.read<SyncProvider>()
    ..refreshCounts()
    ..scheduleSync();

  Future<void> _add(BuildContext context) async {
    final name = await textInputDialog(context,
        title: 'Nouvelle catégorie',
        confirmLabel: 'Créer',
        validator: Validators.categoryName);
    if (name == null || !context.mounted) return;
    final err = await context.read<CatalogProvider>().createCategory(name);
    if (!context.mounted) return;
    if (err != null) {
      showMessage(context, err, error: true);
    } else {
      _changed(context);
    }
  }

  Future<void> _rename(BuildContext context, ShopCategory c) async {
    final name = await textInputDialog(context,
        title: 'Renommer la catégorie',
        initial: c.name,
        validator: Validators.categoryName);
    if (name == null || name == c.name || !context.mounted) return;
    final err = await context.read<CatalogProvider>().renameCategory(c.id, name);
    if (!context.mounted) return;
    if (err != null) {
      showMessage(context, err, error: true);
    } else {
      _changed(context);
    }
  }

  Future<void> _delete(BuildContext context, ShopCategory c) async {
    final catalog = context.read<CatalogProvider>();
    final count = catalog.productCount(c.id);
    final result = await showDialog<_DeleteChoice>(
      context: context,
      builder: (_) => _DeleteCategoryDialog(
        category: c,
        productCount: count,
        targets: catalog.categories.where((x) => x.id != c.id).toList(),
      ),
    );
    if (result == null || !context.mounted) return;
    await catalog.deleteCategory(c.id, reassignTo: result.targetId);
    if (!context.mounted) return;
    _changed(context);
    showMessage(
        context,
        count == 0
            ? 'Catégorie supprimée.'
            : 'Catégorie supprimée, $count produit(s) réaffecté(s).');
  }

  @override
  Widget build(BuildContext context) {
    final catalog = context.watch<CatalogProvider>();
    final cats = catalog.categories;
    return Scaffold(
      appBar: AppBar(title: const Text('Catégories')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'add-cat',
        onPressed: () => _add(context),
        icon: const Icon(Icons.add),
        label: const Text('Ajouter'),
      ),
      body: Column(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Text(
              'Maintenez la poignée ≡ et faites glisser pour réorganiser. '
              'Cet ordre est celui de la boutique.',
              style: TextStyle(color: Color(0xFF7A7466), fontSize: 13),
            ),
          ),
          Expanded(
            child: ReorderableListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
              buildDefaultDragHandles: false,
              itemCount: cats.length,
              onReorderItem: (a, b) async {
                await catalog.reorderCategories(a, b);
                if (context.mounted) _changed(context);
              },
              itemBuilder: (context, i) {
                final c = cats[i];
                final n = catalog.productCount(c.id);
                return Card(
                  key: ValueKey(c.id),
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: ReorderableDragStartListener(
                      index: i,
                      child: const Icon(Icons.drag_handle),
                    ),
                    title: Text(c.name),
                    subtitle: Text('$n produit(s)'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ItemSyncIcon(c.sync.status),
                        PopupMenuButton<String>(
                          onSelected: (v) => v == 'rename'
                              ? _rename(context, c)
                              : _delete(context, c),
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                                value: 'rename', child: Text('Renommer')),
                            PopupMenuItem(
                                value: 'delete', child: Text('Supprimer')),
                          ],
                        ),
                      ],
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

class _DeleteChoice {
  final String? targetId;
  const _DeleteChoice(this.targetId);
}

/// Confirmation de suppression. Les produits ne sont jamais supprimés :
/// l'administrateur choisit leur nouvelle catégorie.
class _DeleteCategoryDialog extends StatefulWidget {
  final ShopCategory category;
  final int productCount;
  final List<ShopCategory> targets;
  const _DeleteCategoryDialog({
    required this.category,
    required this.productCount,
    required this.targets,
  });

  @override
  State<_DeleteCategoryDialog> createState() => _DeleteCategoryDialogState();
}

class _DeleteCategoryDialogState extends State<_DeleteCategoryDialog> {
  String? _target;

  @override
  void initState() {
    super.initState();
    for (final c in widget.targets) {
      if (c.name.toLowerCase() == 'autres') _target = c.id;
    }
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.productCount;
    return AlertDialog(
      title: Text('Supprimer « ${widget.category.name} » ?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(n == 0
              ? 'Cette catégorie ne contient aucun produit.'
              : 'Elle contient $n produit(s). Ils ne seront PAS supprimés : '
                  'choisissez où les déplacer.'),
          if (n > 0) ...[
            const SizedBox(height: 16),
            DropdownButtonFormField<String?>(
              initialValue: _target,
              isExpanded: true,
              decoration:
                  const InputDecoration(labelText: 'Déplacer les produits vers'),
              items: [
                const DropdownMenuItem<String?>(
                    value: null, child: Text('Sans catégorie')),
                for (final c in widget.targets)
                  DropdownMenuItem<String?>(value: c.id, child: Text(c.name)),
              ],
              onChanged: (v) => setState(() => _target = v),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annuler')),
        FilledButton(
          style:
              FilledButton.styleFrom(backgroundColor: const Color(0xFFB3261E)),
          onPressed: () => Navigator.pop(context, _DeleteChoice(_target)),
          child: const Text('Supprimer'),
        ),
      ],
    );
  }
}
