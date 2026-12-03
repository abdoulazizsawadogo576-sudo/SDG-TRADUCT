import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/media_item.dart';
import '../../models/shop_settings.dart';
import '../../providers/settings_provider.dart';
import '../../providers/sync_provider.dart';
import '../../utils/constants.dart';
import '../../utils/validators.dart';
import '../../utils/whatsapp_link.dart';
import '../../widgets/brand_logo.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/media_image.dart';
import 'change_password_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _form = GlobalKey<FormState>();
  late ShopSettings _initial;
  late final Map<String, TextEditingController> _c;
  late int _primary, _accent, _background;
  File? _newLogo, _newBanner;
  bool _removeLogo = false, _removeBanner = false;
  bool _busy = false;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    _initial = context.read<SettingsProvider>().settings;
    final s = _initial;
    _c = {
      'shopName': TextEditingController(text: s.shopName),
      'description': TextEditingController(text: s.description),
      'whatsappNumber': TextEditingController(text: s.whatsappNumber),
      'whatsappMessage': TextEditingController(text: s.whatsappMessage),
      'deliveryInfo': TextEditingController(text: s.deliveryInfo),
      'air': TextEditingController(text: s.airFreightDelay),
      'sea': TextEditingController(text: s.seaFreightDelay),
      'terms': TextEditingController(text: s.preorderTerms),
    };
    for (final c in _c.values) {
      c.addListener(() {
        if (!_dirty) setState(() => _dirty = true);
      });
    }
    _primary = s.primaryColor;
    _accent = s.accentColor;
    _background = s.backgroundColor;
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<File?> _pickImage({required double maxW, required double maxH}) async {
    try {
      final x = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: maxW,
        maxHeight: maxH,
        imageQuality: 85,
      );
      return x == null ? null : File(x.path);
    } on PlatformException catch (e) {
      if (mounted) {
        showMessage(context, 'Galerie inaccessible : ${e.message}', error: true);
      }
      return null;
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final updated = _initial.copyWith(
      shopName: _c['shopName']!.text.trim(),
      description: _c['description']!.text.trim(),
      whatsappNumber: _c['whatsappNumber']!.text.trim(),
      whatsappMessage: _c['whatsappMessage']!.text.trim(),
      deliveryInfo: _c['deliveryInfo']!.text.trim(),
      airFreightDelay: _c['air']!.text.trim(),
      seaFreightDelay: _c['sea']!.text.trim(),
      preorderTerms: _c['terms']!.text.trim(),
      primaryColor: _primary,
      accentColor: _accent,
      backgroundColor: _background,
    );
    try {
      await context.read<SettingsProvider>().save(
            updated,
            newLogo: _newLogo,
            newBanner: _newBanner,
            removeLogo: _removeLogo,
            removeBanner: _removeBanner,
          );
      if (!mounted) return;
      context.read<SyncProvider>()
        ..refreshCounts()
        ..scheduleSync();
      setState(() => _dirty = false);
      showMessage(context, 'Paramètres enregistrés.');
      Navigator.pop(context);
    } catch (e) {
      if (mounted) showMessage(context, 'Erreur : $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _onPop(bool didPop, Object? _) async {
    if (didPop) return;
    final leave = await confirmDialog(context,
        title: 'Quitter sans enregistrer ?',
        message: 'Les modifications seront perdues.',
        confirmLabel: 'Quitter',
        destructive: true);
    if (leave && mounted) {
      setState(() => _dirty = false);
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final preview = buildWhatsappMessage(
      _c['whatsappMessage']!.text,
      productName: 'iPhone 15 Pro 256 Go',
      price: 650000,
    );
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: _onPop,
      child: Scaffold(
        appBar: AppBar(title: const Text('Paramètres')),
        bottomNavigationBar: SafeArea(
          minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            onPressed: _busy ? null : _save,
            icon: const Icon(Icons.check),
            label: Text(_busy ? 'Enregistrement…' : 'Enregistrer'),
          ),
        ),
        body: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              _title('Identité'),
              TextFormField(
                controller: _c['shopName'],
                maxLength: 60,
                decoration:
                    const InputDecoration(labelText: 'Nom de la boutique'),
                validator: (v) => Validators.required(v, field: 'Le nom'),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _c['description'],
                minLines: 2,
                maxLines: 6,
                maxLength: 600,
                decoration: const InputDecoration(
                    labelText: 'Description de la boutique',
                    alignLabelWithHint: true),
              ),
              const SizedBox(height: 8),
              _imagePicker(
                label: 'Logo',
                current: _removeLogo ? null : _initial.logo,
                picked: _newLogo,
                aspect: 1,
                fallback: TypographicLogo(
                  name: _c['shopName']!.text,
                  color: Color(_primary),
                  accent: Color(_accent),
                  scale: 0.7,
                ),
                onPick: () async {
                  final f = await _pickImage(maxW: 600, maxH: 600);
                  if (f != null) {
                    setState(() {
                      _newLogo = f;
                      _removeLogo = false;
                      _dirty = true;
                    });
                  }
                },
                onRemove: () => setState(() {
                  _newLogo = null;
                  _removeLogo = true;
                  _dirty = true;
                }),
              ),
              const SizedBox(height: 12),
              _imagePicker(
                label: 'Bannière (format large 16:7)',
                current: _removeBanner ? null : _initial.banner,
                picked: _newBanner,
                aspect: 16 / 7,
                fallback: const Text('Bannière noire avec la description',
                    style: TextStyle(color: Color(0xFF7A7466))),
                onPick: () async {
                  final f = await _pickImage(maxW: 1600, maxH: 1000);
                  if (f != null) {
                    setState(() {
                      _newBanner = f;
                      _removeBanner = false;
                      _dirty = true;
                    });
                  }
                },
                onRemove: () => setState(() {
                  _newBanner = null;
                  _removeBanner = true;
                  _dirty = true;
                }),
              ),
              _title('Couleurs'),
              _ColorField(
                label: 'Couleur principale',
                value: _primary,
                presets: const [0xFF111111, 0xFF1C2B3A, 0xFF2E2A24, 0xFF0F3D2E, 0xFF4A1C1C],
                onChanged: (v) => setState(() {
                  _primary = v;
                  _dirty = true;
                }),
              ),
              _ColorField(
                label: 'Accent (doré)',
                value: _accent,
                presets: const [0xFFB8963E, 0xFFC9A227, 0xFFA67C52, 0xFF8C7853, 0xFF9E8A5E],
                onChanged: (v) => setState(() {
                  _accent = v;
                  _dirty = true;
                }),
              ),
              _ColorField(
                label: 'Fond',
                value: _background,
                presets: const [0xFFFAF8F4, 0xFFFFFFFF, 0xFFF5F5F5, 0xFFF7F3EA, 0xFFF4F1EC],
                onChanged: (v) => setState(() {
                  _background = v;
                  _dirty = true;
                }),
              ),
              TextButton.icon(
                onPressed: () {
                  final d = ShopSettings.defaults();
                  setState(() {
                    _primary = d.primaryColor;
                    _accent = d.accentColor;
                    _background = d.backgroundColor;
                    _dirty = true;
                  });
                },
                icon: const Icon(Icons.restart_alt),
                label: const Text('Couleurs d\'origine'),
              ),
              _title('WhatsApp'),
              TextFormField(
                controller: _c['whatsappNumber'],
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Numéro WhatsApp (avec indicatif)',
                  hintText: AppConstants.defaultWhatsapp,
                ),
                validator: Validators.whatsapp,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _c['whatsappMessage'],
                minLines: 3,
                maxLines: 8,
                maxLength: 1000,
                decoration: const InputDecoration(
                  labelText: 'Message automatique',
                  alignLabelWithHint: true,
                  helperText: 'Variables : [NOM DU PRODUIT] et [PRIX]',
                ),
                validator: (v) => Validators.required(v, field: 'Le message'),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => setState(() =>
                      _c['whatsappMessage']!.text =
                          AppConstants.defaultWhatsappMessage),
                  child: const Text('Rétablir le message par défaut'),
                ),
              ),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFE7F7EC),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Aperçu',
                        style: TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Text(preview),
                  ],
                ),
              ),
              _title('Livraison et précommande'),
              TextFormField(
                controller: _c['deliveryInfo'],
                minLines: 2,
                maxLines: 6,
                maxLength: 1000,
                decoration: const InputDecoration(
                    labelText: 'Informations de livraison',
                    alignLabelWithHint: true),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _c['air'],
                maxLength: 80,
                decoration: const InputDecoration(
                    labelText: 'Délai transport aérien',
                    prefixIcon: Icon(Icons.flight_takeoff)),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _c['sea'],
                maxLength: 80,
                decoration: const InputDecoration(
                    labelText: 'Délai transport maritime',
                    prefixIcon: Icon(Icons.directions_boat_outlined)),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _c['terms'],
                minLines: 2,
                maxLines: 8,
                maxLength: 1500,
                decoration: const InputDecoration(
                    labelText: 'Conditions de précommande',
                    alignLabelWithHint: true),
              ),
              _title('Sécurité'),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.password),
                  title: const Text('Mot de passe administrateur'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const ChangePasswordScreen())),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _title(String t) => Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 12),
        child: Text(t,
            style: const TextStyle(
                fontFamily: 'serif', fontSize: 17, fontWeight: FontWeight.w600)),
      );

  Widget _imagePicker({
    required String label,
    required MediaItem? current,
    required File? picked,
    required double aspect,
    required Widget fallback,
    required VoidCallback onPick,
    required VoidCallback onRemove,
  }) {
    Widget preview;
    if (picked != null) {
      preview = Image.file(picked, fit: BoxFit.contain);
    } else if (current != null) {
      preview = MediaImage(item: current, fit: BoxFit.contain);
    } else {
      preview = Center(child: fallback);
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(label, style: const TextStyle(fontWeight: FontWeight.w500)),
            const SizedBox(height: 10),
            SizedBox(
              height: aspect >= 1.5 ? 130 : 100,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Container(
                    color: const Color(0xFFF6F4EF), child: preview),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onPick,
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('Choisir'),
                  ),
                ),
                if (picked != null || current != null) ...[
                  const SizedBox(width: 8),
                  OutlinedButton(
                      onPressed: onRemove, child: const Text('Retirer')),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ColorField extends StatelessWidget {
  final String label;
  final int value;
  final List<int> presets;
  final ValueChanged<int> onChanged;

  const _ColorField({
    required this.label,
    required this.value,
    required this.presets,
    required this.onChanged,
  });

  String get _hex =>
      '#${(value & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

  Future<void> _custom(BuildContext context) async {
    final v = await textInputDialog(context,
        title: label,
        label: 'Code couleur (#RRGGBB)',
        initial: _hex,
        validator: Validators.hexColor);
    if (v == null) return;
    onChanged(0xFF000000 | int.parse(v.replaceFirst('#', ''), radix: 16));
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$label  ·  $_hex', style: const TextStyle(fontSize: 13)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final p in presets)
                GestureDetector(
                  onTap: () => onChanged(p),
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: Color(p),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: p == value
                            ? Theme.of(context).colorScheme.secondary
                            : const Color(0xFFD9D4C7),
                        width: p == value ? 3 : 1,
                      ),
                    ),
                  ),
                ),
              ActionChip(
                avatar: const Icon(Icons.colorize, size: 16),
                label: const Text('Autre'),
                onPressed: () => _custom(context),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
