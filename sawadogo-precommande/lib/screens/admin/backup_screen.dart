import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../providers/app_services.dart';
import '../../providers/catalog_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/sync_provider.dart';
import '../../services/backup_service.dart';
import '../../utils/formatters.dart';
import '../../widgets/dialogs.dart';

class BackupScreen extends StatefulWidget {
  const BackupScreen({super.key});

  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  bool _busy = false;
  String? _status;

  static const _maxSaveBytes = 300 * 1024 * 1024;

  Future<File?> _create() async {
    setState(() {
      _busy = true;
      _status = 'Préparation de la sauvegarde…';
    });
    try {
      return await context.read<AppServices>().backup.createBackup();
    } catch (e) {
      if (mounted) showMessage(context, 'Échec : $e', error: true);
      return null;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _size(int b) => b > 1048576
      ? '${(b / 1048576).toStringAsFixed(1)} Mo'
      : '${(b / 1024).toStringAsFixed(0)} Ko';

  Future<void> _saveToDevice() async {
    final f = await _create();
    if (f == null || !mounted) return;
    final len = await f.length();
    if (len > _maxSaveBytes) {
      setState(() => _status = 'Sauvegarde trop volumineuse (${_size(len)}) '
          'pour l\'enregistrement direct : utilisez « Partager ».');
      return;
    }
    try {
      final uri = await FilePicker.saveFile(
        fileName: f.uri.pathSegments.last,
        bytes: await f.readAsBytes(),
        mimeType: 'application/zip',
        dialogTitle: 'Enregistrer la sauvegarde',
      );
      if (!mounted) return;
      setState(() => _status = uri == null
          ? 'Enregistrement annulé.'
          : 'Sauvegarde enregistrée (${_size(len)}).');
    } catch (e) {
      if (mounted) showMessage(context, 'Échec : $e', error: true);
    }
  }

  Future<void> _share() async {
    final f = await _create();
    if (f == null || !mounted) return;
    final len = await f.length();
    setState(() => _status = 'Sauvegarde prête (${_size(len)}).');
    await SharePlus.instance.share(ShareParams(
      files: [XFile(f.path, mimeType: 'application/zip')],
      subject: 'Sauvegarde Sawadogo Précommande',
    ));
  }

  Future<void> _restore() async {
    final services = context.read<AppServices>();
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['zip'],
      dialogTitle: 'Choisir une sauvegarde',
    );
    if (picked.isEmpty || picked.first.path == null || !mounted) return;
    final file = File(picked.first.path!);
    setState(() {
      _busy = true;
      _status = 'Lecture du fichier…';
    });
    try {
      final info = await services.backup.inspect(file);
      if (!mounted) return;
      setState(() => _busy = false);
      final ok = await confirmDialog(
        context,
        title: 'Restaurer cette sauvegarde ?',
        message: 'Sauvegarde du ${formatDateTime(info.createdAt)} : '
            '${info.products} produit(s), ${info.categories} catégorie(s).\n\n'
            'Toutes les données actuelles de ce téléphone seront remplacées.',
        confirmLabel: 'Restaurer',
        destructive: true,
      );
      if (!ok || !mounted) return;
      setState(() {
        _busy = true;
        _status = 'Restauration…';
      });
      await services.backup.restore(file);
      if (!mounted) return;
      await context.read<CatalogProvider>().load();
      if (!mounted) return;
      await context.read<SettingsProvider>().load();
      if (!mounted) return;
      await context.read<SyncProvider>().refreshCounts();
      setState(() => _status = 'Restauration terminée.');
      if (mounted) showMessage(context, 'Données restaurées.');
    } on BackupException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } catch (e) {
      if (mounted) showMessage(context, 'Échec : $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sauvegarde')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'La sauvegarde contient tous les produits, catégories, '
            'paramètres, photos et vidéos présents sur ce téléphone, dans un '
            'seul fichier .zip. Conservez-la hors du téléphone (Google Drive, '
            'ordinateur, WhatsApp à vous-même…).',
            style: TextStyle(height: 1.45),
          ),
          const SizedBox(height: 16),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.save_alt),
                  title: const Text('Enregistrer sur le téléphone'),
                  subtitle: const Text('Choisir un dossier'),
                  onTap: _busy ? null : _saveToDevice,
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.share_outlined),
                  title: const Text('Partager / envoyer'),
                  subtitle: const Text('Drive, e-mail, WhatsApp…'),
                  onTap: _busy ? null : _share,
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.restore),
                  title: const Text('Restaurer une sauvegarde'),
                  subtitle: const Text('Remplace les données actuelles'),
                  onTap: _busy ? null : _restore,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (_busy) const LinearProgressIndicator(),
          if (_status != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(_status!),
            ),
          const SizedBox(height: 16),
          const Text(
            'Après une restauration, les éléments sont renvoyés au cloud à la '
            'prochaine synchronisation. En cas de modifications plus récentes '
            'en ligne, un conflit vous sera proposé.',
            style: TextStyle(fontSize: 12, color: Color(0xFF7A7466)),
          ),
        ],
      ),
    );
  }
}
