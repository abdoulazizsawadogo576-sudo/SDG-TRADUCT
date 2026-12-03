import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../providers/app_services.dart';
import '../../services/cloud_auth_service.dart';
import '../../utils/validators.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/password_field.dart';

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _localForm = GlobalKey<FormState>();
  final _cloudForm = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  final _cloudCurrent = TextEditingController();
  final _cloudNext = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_current, _next, _confirm, _cloudCurrent, _cloudNext]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _changeLocal() async {
    if (!_localForm.currentState!.validate()) return;
    setState(() => _busy = true);
    final ok = await context
        .read<AppServices>()
        .adminAuth
        .changePassword(_current.text, _next.text);
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      for (final c in [_current, _next, _confirm]) {
        c.clear();
      }
      showMessage(context, 'Mot de passe modifié.');
    } else {
      showMessage(context, 'Mot de passe actuel incorrect (ou accès bloqué).',
          error: true);
    }
  }

  Future<void> _changeCloud() async {
    if (!_cloudForm.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await context
          .read<AppServices>()
          .cloudAuth
          .changePassword(_cloudCurrent.text, _cloudNext.text);
      _cloudCurrent.clear();
      _cloudNext.clear();
      if (mounted) showMessage(context, 'Mot de passe cloud modifié.');
    } catch (e) {
      if (mounted) {
        showMessage(context, CloudAuthService.messageFor(e), error: true);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cloud = context.read<AppServices>().cloudAuth;
    return Scaffold(
      appBar: AppBar(title: const Text('Mot de passe')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Form(
            key: _localForm,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('Mot de passe de l\'application',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 12),
                    PasswordField(
                      controller: _current,
                      label: 'Mot de passe actuel',
                      validator: (v) =>
                          (v == null || v.isEmpty) ? 'Obligatoire.' : null,
                    ),
                    const SizedBox(height: 12),
                    PasswordField(
                      controller: _next,
                      label: 'Nouveau mot de passe',
                      validator: Validators.newPassword,
                    ),
                    const SizedBox(height: 12),
                    PasswordField(
                      controller: _confirm,
                      label: 'Confirmer',
                      validator: (v) => v != _next.text
                          ? 'Les mots de passe ne correspondent pas.'
                          : null,
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _busy ? null : _changeLocal,
                      child: const Text('Modifier'),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (cloud.user != null) ...[
            const SizedBox(height: 16),
            Form(
              key: _cloudForm,
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('Compte cloud (${cloud.user!.email ?? ''})',
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 12),
                      PasswordField(
                        controller: _cloudCurrent,
                        label: 'Mot de passe cloud actuel',
                        validator: (v) =>
                            (v == null || v.isEmpty) ? 'Obligatoire.' : null,
                      ),
                      const SizedBox(height: 12),
                      PasswordField(
                        controller: _cloudNext,
                        label: 'Nouveau mot de passe cloud',
                        validator: Validators.newPassword,
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: _busy ? null : _changeCloud,
                        child: const Text('Modifier le mot de passe cloud'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
