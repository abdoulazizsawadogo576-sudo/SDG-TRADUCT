import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../providers/admin_session_provider.dart';
import '../../providers/app_services.dart';
import '../../utils/validators.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/password_field.dart';

/// Première configuration : création du mot de passe administrateur.
/// Disponible une seule fois ; ensuite il faut l'ancien mot de passe
/// (ou le compte cloud administrateur) pour le changer.
class AdminSetupScreen extends StatefulWidget {
  final VoidCallback onDone;
  const AdminSetupScreen({super.key, required this.onDone});

  @override
  State<AdminSetupScreen> createState() => _AdminSetupScreenState();
}

class _AdminSetupScreenState extends State<AdminSetupScreen> {
  final _form = GlobalKey<FormState>();
  final _pwd = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _pwd.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final auth = context.read<AppServices>().adminAuth;
    final created = await auth.createInitialPassword(_pwd.text);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!created) {
      showMessage(context, 'Un mot de passe existe déjà.', error: true);
      widget.onDone();
      return;
    }
    context.read<AdminSessionProvider>().unlock();
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Configuration administrateur')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Icon(Icons.admin_panel_settings_outlined, size: 48),
            const SizedBox(height: 16),
            const Text(
              'Créez le mot de passe qui protégera l\'espace administrateur '
              'sur ce téléphone.',
              style: TextStyle(fontSize: 16, height: 1.4),
            ),
            const SizedBox(height: 8),
            const Text(
              '• Au moins 8 caractères, avec lettres et chiffres.\n'
              '• Il n\'est jamais enregistré en clair : seule une empreinte '
              'chiffrée est conservée dans le coffre sécurisé d\'Android.\n'
              '• Les modifications publiées en ligne exigent en plus votre '
              'compte administrateur cloud.',
              style: TextStyle(color: Color(0xFF5E5849), height: 1.5),
            ),
            const SizedBox(height: 24),
            PasswordField(
              controller: _pwd,
              label: 'Nouveau mot de passe',
              validator: Validators.newPassword,
            ),
            const SizedBox(height: 14),
            PasswordField(
              controller: _confirm,
              label: 'Confirmer le mot de passe',
              validator: (v) => v != _pwd.text
                  ? 'Les mots de passe ne correspondent pas.'
                  : null,
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : const Text('Créer et accéder à l\'administration'),
            ),
          ],
        ),
      ),
    );
  }
}
