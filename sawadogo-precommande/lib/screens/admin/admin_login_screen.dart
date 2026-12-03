import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../providers/admin_session_provider.dart';
import '../../providers/app_services.dart';
import '../../services/admin_auth_service.dart';
import '../../services/cloud_auth_service.dart';
import '../../utils/validators.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/password_field.dart';

class AdminLoginScreen extends StatefulWidget {
  final VoidCallback onPasswordReset;
  const AdminLoginScreen({super.key, required this.onPasswordReset});

  @override
  State<AdminLoginScreen> createState() => _AdminLoginScreenState();
}

class _AdminLoginScreenState extends State<AdminLoginScreen> {
  final _pwd = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _pwd.dispose();
    super.dispose();
  }

  String _duration(Duration d) => d.inMinutes >= 1
      ? '${d.inMinutes} min ${d.inSeconds.remainder(60)} s'
      : '${d.inSeconds} s';

  Future<void> _login() async {
    if (_pwd.text.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final r = await context.read<AppServices>().adminAuth.verify(_pwd.text);
    if (!mounted) return;
    setState(() => _busy = false);
    switch (r.outcome) {
      case LoginOutcome.success:
        _pwd.clear();
        context.read<AdminSessionProvider>().unlock();
      case LoginOutcome.wrongPassword:
        setState(() => _error = 'Mot de passe incorrect. '
            '${r.remainingAttempts} essai(s) avant blocage temporaire.');
      case LoginOutcome.locked:
        setState(() => _error = 'Trop d\'essais. Réessayez dans '
            '${_duration(r.retryAfter ?? Duration.zero)}.');
      case LoginOutcome.notConfigured:
        widget.onPasswordReset();
    }
  }

  Future<void> _forgot() async {
    final services = context.read<AppServices>();
    if (!services.cloudAuth.available) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Mot de passe oublié'),
          content: const Text(
            'La réinitialisation passe par votre compte administrateur '
            'cloud (Firebase), qui n\'est pas configuré dans cette version.\n\n'
            'Sans lui, la seule solution est d\'effacer les données de '
            'l\'application (Paramètres Android › Applications › '
            'Sawadogo Précommande › Stockage › Effacer les données). '
            'Restaurez ensuite votre dernière sauvegarde.',
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Compris')),
          ],
        ),
      );
      return;
    }
    final ok = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const _CloudResetScreen()),
    );
    if (ok == true && mounted) {
      showMessage(context, 'Nouveau mot de passe enregistré.');
      context.read<AdminSessionProvider>().unlock();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Espace administrateur')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 24),
          Icon(Icons.lock_outline,
              size: 52, color: Theme.of(context).colorScheme.secondary),
          const SizedBox(height: 16),
          const Text('Accès réservé',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontFamily: 'serif',
                  fontSize: 22,
                  fontWeight: FontWeight.w600)),
          const SizedBox(height: 28),
          PasswordField(
            controller: _pwd,
            label: 'Mot de passe administrateur',
            autofocus: true,
            onSubmitted: (_) => _login(),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: Color(0xFFB3261E))),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _busy ? null : _login,
            child: _busy
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white))
                : const Text('Se connecter'),
          ),
          const SizedBox(height: 8),
          TextButton(
              onPressed: _forgot, child: const Text('Mot de passe oublié ?')),
        ],
      ),
    );
  }
}

/// Réinitialisation du mot de passe local via le compte cloud
/// administrateur (vérifié par le serveur).
class _CloudResetScreen extends StatefulWidget {
  const _CloudResetScreen();

  @override
  State<_CloudResetScreen> createState() => _CloudResetScreenState();
}

class _CloudResetScreenState extends State<_CloudResetScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _cloudPwd = TextEditingController();
  final _newPwd = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _cloudPwd.dispose();
    _newPwd.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final services = context.read<AppServices>();
    try {
      await services.cloudAuth.reauthenticate(_email.text, _cloudPwd.text);
      if (!await services.cloudAuth.isAdmin()) {
        setState(() => _error = 'Ce compte n\'est pas administrateur.');
        return;
      }
      await services.adminAuth.setPassword(_newPwd.text);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      setState(() => _error = CloudAuthService.messageFor(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Réinitialiser')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text(
              'Confirmez votre identité avec votre compte administrateur '
              'cloud (connexion Internet requise), puis choisissez un '
              'nouveau mot de passe local.',
              style: TextStyle(height: 1.4),
            ),
            const SizedBox(height: 20),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              decoration: const InputDecoration(labelText: 'E-mail du compte'),
              validator: Validators.email,
            ),
            const SizedBox(height: 14),
            PasswordField(
              controller: _cloudPwd,
              label: 'Mot de passe du compte cloud',
              validator: (v) =>
                  (v == null || v.isEmpty) ? 'Obligatoire.' : null,
            ),
            const SizedBox(height: 14),
            PasswordField(
              controller: _newPwd,
              label: 'Nouveau mot de passe local',
              validator: Validators.newPassword,
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: Color(0xFFB3261E))),
            ],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: Text(_busy ? 'Vérification…' : 'Valider'),
            ),
          ],
        ),
      ),
    );
  }
}
