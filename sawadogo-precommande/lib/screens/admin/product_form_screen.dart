import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/media_item.dart';
import '../../models/product.dart';
import '../../providers/catalog_provider.dart';
import '../../providers/sync_provider.dart';
import '../../utils/constants.dart';
import '../../utils/formatters.dart';
import '../../utils/validators.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/media_image.dart';
import '../../widgets/video_player_view.dart';

class ProductFormScreen extends StatefulWidget {
  final String? productId;
  const ProductFormScreen({super.key, this.productId});

  @override
  State<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _SpecRow {
  final TextEditingController label;
  final TextEditingController value;
  _SpecRow(String l, String v)
      : label = TextEditingController(text: l),
        value = TextEditingController(text: v);
  void dispose() {
    label.dispose();
    value.dispose();
  }
}

class _ProductFormScreenState extends State<ProductFormScreen> {
  final _form = GlobalKey<FormState>();
  final _picker = ImagePicker();
  late final CatalogProvider _catalog = context.read<CatalogProvider>();

  Product? _original;
  late final String _id;
  final _name = TextEditingController();
  final _description = TextEditingController();
  final _price = TextEditingController();
  final List<_SpecRow> _specs = [];
  String? _categoryId;
  Availability _availability = Availability.preorder;
  List<MediaItem> _media = [];
  String? _mainMediaId;

  /// Médias ajoutés pendant cette édition (supprimés si on abandonne).
  final Set<String> _added = {};

  /// Médias d'origine retirés (fichiers supprimés à l'enregistrement).
  final List<MediaItem> _removedOriginals = [];

  bool _dirty = false;
  bool _busy = false;
  String? _mediaError;

  @override
  void initState() {
    super.initState();
    final p = widget.productId == null
        ? null
        : _catalog.productById(widget.productId!);
    _original = p;
    _id = p?.id ?? _catalog.newProductId();
    if (p != null) {
      _name.text = p.name;
      _description.text = p.description;
      _price.text = formatFcfa(p.price, withCurrency: false);
      _categoryId = _catalog.categoryById(p.categoryId)?.id;
      _availability = p.availability;
      _media = [...p.media];
      _mainMediaId = p.mainImage?.id;
      _specs.addAll(p.specs.map((s) => _SpecRow(s.label, s.value)));
    }
    for (final c in [_name, _description, _price]) {
      c.addListener(_markDirty);
    }
  }

  void _markDirty() {
    if (!_dirty) setState(() => _dirty = true);
  }

  @override
  void dispose() {
    for (final c in [_name, _description, _price]) {
      c.dispose();
    }
    for (final s in _specs) {
      s.dispose();
    }
    super.dispose();
  }

  bool get _isNew => _original == null;
  List<MediaItem> get _images => _media.where((m) => m.isImage).toList();
  MediaItem? get _video {
    for (final m in _media) {
      if (m.isVideo) return m;
    }
    return null;
  }

  // ------------------------------------------------------------ Médias

  Future<void> _addImages() async {
    final remaining = AppConstants.maxImagesPerProduct - _images.length;
    if (remaining <= 0) {
      showMessage(context,
          'Maximum ${AppConstants.maxImagesPerProduct} photos par produit.');
      return;
    }
    try {
      final picked = await _picker.pickMultiImage(
        maxWidth: AppConstants.imageMaxDimension.toDouble(),
        maxHeight: AppConstants.imageMaxDimension.toDouble(),
        imageQuality: AppConstants.imageQuality,
        limit: remaining > 1 ? remaining : null,
      );
      if (picked.isEmpty) return;
      setState(() => _busy = true);
      var skipped = 0;
      for (final x in picked.take(remaining)) {
        final f = File(x.path);
        if (await f.length() > AppConstants.maxImageBytes) {
          skipped++;
          continue;
        }
        final m = await _catalog.importMedia(_id, f, MediaType.image);
        _added.add(m.id);
        _media.add(m);
      }
      _mainMediaId ??= _images.isEmpty ? null : _images.first.id;
      _dirty = true;
      if (skipped > 0 && mounted) {
        showMessage(context, '$skipped photo(s) trop lourde(s) ignorée(s).',
            error: true);
      }
    } on PlatformException catch (e) {
      if (mounted) {
        showMessage(context, 'Accès à la galerie impossible : ${e.message}',
            error: true);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickVideo() async {
    try {
      final x = await _picker.pickVideo(
        source: ImageSource.gallery,
        maxDuration: const Duration(minutes: 3),
      );
      if (x == null) return;
      final f = File(x.path);
      final size = await f.length();
      if (size > AppConstants.maxVideoBytes) {
        setState(() => _mediaError =
            'Vidéo trop lourde (${(size / 1048576).toStringAsFixed(0)} Mo). '
            'Maximum ${AppConstants.maxVideoBytes ~/ 1048576} Mo : '
            'raccourcissez-la ou filmez en 720p.');
        return;
      }
      setState(() {
        _busy = true;
        _mediaError = null;
      });
      final m = await _catalog.importMedia(_id, f, MediaType.video);
      final old = _video;
      if (old != null) _removeMedia(old, notify: false);
      _added.add(m.id);
      _media.add(m);
      _dirty = true;
    } on PlatformException catch (e) {
      if (mounted) {
        showMessage(context, 'Accès à la galerie impossible : ${e.message}',
            error: true);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _removeMedia(MediaItem m, {bool notify = true}) {
    _media.removeWhere((x) => x.id == m.id);
    if (_added.remove(m.id)) {
      _catalog.media.deleteLocal(m);
    } else {
      _removedOriginals.add(m);
    }
    if (_mainMediaId == m.id) {
      _mainMediaId = _images.isEmpty ? null : _images.first.id;
    }
    _dirty = true;
    if (notify) setState(() {});
  }

  // ------------------------------------------------------ Enregistrement

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_images.isEmpty) {
      final go = await confirmDialog(context,
          title: 'Aucune photo',
          message: 'Un produit sans photo est moins attractif. '
              'Enregistrer quand même ?',
          confirmLabel: 'Enregistrer');
      if (!go || !mounted) return;
    }
    setState(() => _busy = true);
    final now = DateTime.now().millisecondsSinceEpoch;
    final specs = _specs
        .where((s) => s.label.text.trim().isNotEmpty || s.value.text.trim().isNotEmpty)
        .map((s) => Spec(s.label.text.trim(), s.value.text.trim()))
        .toList();
    final base = _original ??
        Product(id: _id, name: '', price: 0, createdAt: now, updatedAt: now);
    final product = base.copyWith(
      name: _name.text.trim(),
      description: _description.text.trim(),
      price: parseFcfa(_price.text),
      categoryId: _categoryId,
      clearCategory: _categoryId == null,
      availability: _availability,
      specs: specs,
      media: _media,
      mainMediaId: _mainMediaId,
    );
    await _catalog.saveProduct(product, discardedMedia: _removedOriginals);
    if (!mounted) return;
    _added.clear();
    _dirty = false;
    context.read<SyncProvider>()
      ..refreshCounts()
      ..scheduleSync();
    showMessage(context, _isNew ? 'Produit ajouté.' : 'Modifications enregistrées.');
    Navigator.pop(context);
  }

  Future<void> _delete() async {
    final ok = await confirmDialog(
      context,
      title: 'Supprimer ce produit ?',
      message: '« ${_original!.name} » sera retiré du catalogue, ainsi que '
          'ses photos et sa vidéo. Cette action est définitive.',
      confirmLabel: 'Supprimer',
      destructive: true,
    );
    if (!ok || !mounted) return;
    await _catalog.deleteProduct(_original!);
    if (!mounted) return;
    context.read<SyncProvider>()
      ..refreshCounts()
      ..scheduleSync();
    _dirty = false;
    showMessage(context, 'Produit supprimé.');
    Navigator.pop(context);
  }

  Future<void> _discardNewMedia() async {
    for (final m in _media.where((m) => _added.contains(m.id))) {
      await _catalog.media.deleteLocal(m);
    }
    _added.clear();
  }

  Future<void> _onPop(bool didPop, Object? result) async {
    if (didPop) return;
    final leave = await confirmDialog(context,
        title: 'Abandonner les modifications ?',
        message: 'Les changements non enregistrés seront perdus.',
        confirmLabel: 'Abandonner',
        destructive: true);
    if (!leave || !mounted) return;
    await _discardNewMedia();
    if (!mounted) return;
    setState(() => _dirty = false);
    Navigator.pop(context);
  }

  // ---------------------------------------------------------------- UI

  @override
  Widget build(BuildContext context) {
    final cats = context.watch<CatalogProvider>().categories;
    if (_categoryId != null && !cats.any((c) => c.id == _categoryId)) {
      _categoryId = null;
    }
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: _onPop,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_isNew ? 'Nouveau produit' : 'Modifier le produit'),
          actions: [
            if (!_isNew)
              IconButton(
                tooltip: 'Supprimer',
                icon: const Icon(Icons.delete_outline),
                onPressed: _busy ? null : _delete,
              ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            onPressed: _busy ? null : _save,
            icon: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.check),
            label: const Text('Enregistrer'),
          ),
        ),
        body: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              _section('Photos (${_images.length}/${AppConstants.maxImagesPerProduct})'),
              _photosGrid(),
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  'Touchez l\'étoile pour choisir l\'image principale. '
                  'Les photos sont compressées automatiquement.',
                  style: TextStyle(fontSize: 12, color: Color(0xFF7A7466)),
                ),
              ),
              _section('Vidéo'),
              _videoBlock(),
              _section('Informations'),
              TextFormField(
                controller: _name,
                textCapitalization: TextCapitalization.sentences,
                maxLength: 120,
                decoration: const InputDecoration(labelText: 'Nom du produit *'),
                validator: Validators.productName,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _price,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9 ]')),
                ],
                decoration: const InputDecoration(
                  labelText: 'Prix *',
                  suffixText: 'FCFA',
                ),
                validator: Validators.price,
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String?>(
                initialValue: _categoryId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Catégorie'),
                items: [
                  const DropdownMenuItem<String?>(
                      value: null, child: Text('Sans catégorie')),
                  for (final c in cats)
                    DropdownMenuItem<String?>(value: c.id, child: Text(c.name)),
                ],
                onChanged: (v) => setState(() {
                  _categoryId = v;
                  _dirty = true;
                }),
              ),
              const SizedBox(height: 14),
              const Text('Disponibilité',
                  style: TextStyle(fontWeight: FontWeight.w500)),
              const SizedBox(height: 8),
              SegmentedButton<Availability>(
                segments: const [
                  ButtonSegment(
                      value: Availability.inStock, label: Text('Disponible')),
                  ButtonSegment(
                      value: Availability.preorder,
                      label: Text('Précommande')),
                  ButtonSegment(
                      value: Availability.unavailable,
                      label: Text('Indisponible')),
                ],
                selected: {_availability},
                showSelectedIcon: false,
                onSelectionChanged: (s) => setState(() {
                  _availability = s.first;
                  _dirty = true;
                }),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _description,
                minLines: 4,
                maxLines: 12,
                maxLength: 5000,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Description',
                  alignLabelWithHint: true,
                ),
              ),
              _section('Caractéristiques techniques'),
              for (var i = 0; i < _specs.length; i++) _specRow(i),
              OutlinedButton.icon(
                onPressed: _specs.length >= 50
                    ? null
                    : () => setState(() {
                  _specs.add(_SpecRow('', ''));
                  _dirty = true;
                }),
                icon: const Icon(Icons.add),
                label: const Text('Ajouter une caractéristique'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _section(String t) => Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 10),
        child: Text(t,
            style: const TextStyle(
                fontFamily: 'serif', fontSize: 17, fontWeight: FontWeight.w600)),
      );

  Widget _photosGrid() {
    final accent = Theme.of(context).colorScheme.secondary;
    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      children: [
        for (final m in _images)
          Stack(
            fit: StackFit.expand,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: MediaImage(item: m),
              ),
              if (m.id == _mainMediaId)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Container(
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: const BorderRadius.vertical(
                          bottom: Radius.circular(10)),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: const Text('Principale',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white, fontSize: 11)),
                  ),
                ),
              Positioned(
                top: 2,
                left: 2,
                child: _roundIcon(
                  m.id == _mainMediaId ? Icons.star : Icons.star_border,
                  m.id == _mainMediaId ? accent : Colors.white,
                  'Image principale',
                  () => setState(() {
                    _mainMediaId = m.id;
                    _dirty = true;
                  }),
                ),
              ),
              Positioned(
                top: 2,
                right: 2,
                child: _roundIcon(Icons.close, Colors.white, 'Retirer',
                    () => _removeMedia(m)),
              ),
            ],
          ),
        if (_images.length < AppConstants.maxImagesPerProduct)
          InkWell(
            onTap: _busy ? null : _addImages,
            borderRadius: BorderRadius.circular(10),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFD9D4C7)),
                color: Colors.white,
              ),
              child: const Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.add_photo_alternate_outlined),
                  SizedBox(height: 4),
                  Text('Ajouter', style: TextStyle(fontSize: 12)),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _roundIcon(
          IconData icon, Color color, String tip, VoidCallback onTap) =>
      Material(
        color: Colors.black45,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Tooltip(
            message: tip,
            child: Padding(
              padding: const EdgeInsets.all(5),
              child: Icon(icon, size: 18, color: color),
            ),
          ),
        ),
      );

  Widget _videoBlock() {
    final v = _video;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (v != null) ...[
          VideoPlayerView(key: ValueKey(v.id), video: v),
          const SizedBox(height: 8),
        ],
        if (_mediaError != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(_mediaError!,
                style: const TextStyle(color: Color(0xFFB3261E))),
          ),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _busy ? null : _pickVideo,
                icon: const Icon(Icons.video_library_outlined),
                label: Text(v == null ? 'Ajouter une vidéo' : 'Remplacer'),
              ),
            ),
            if (v != null) ...[
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _removeMedia(v),
                icon: const Icon(Icons.delete_outline),
                label: const Text('Retirer'),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _specRow(int i) {
    final s = _specs[i];
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: TextFormField(
              controller: s.label,
              onChanged: (_) => _markDirty(),
              decoration: const InputDecoration(hintText: 'Ex. Mémoire'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 3,
            child: TextFormField(
              controller: s.value,
              onChanged: (_) => _markDirty(),
              decoration: const InputDecoration(hintText: 'Ex. 256 Go'),
            ),
          ),
          IconButton(
            tooltip: 'Retirer',
            icon: const Icon(Icons.remove_circle_outline),
            onPressed: () => setState(() {
              _specs.removeAt(i).dispose();
              _dirty = true;
            }),
          ),
        ],
      ),
    );
  }
}
