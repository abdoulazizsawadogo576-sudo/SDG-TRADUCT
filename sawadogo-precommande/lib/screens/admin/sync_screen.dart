import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../providers/sync_provider.dart';
import '../../services/cloud_auth_service.dart';
import '../../services/firebase_bootstrap.dart';
import '../../services/sync_service.dart';
import '../../utils/formatters.dart';
import '../../utils/validators.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/password_field.dart';

class SyncScreen extends StatefulWidget {
  const SyncScreen({super.key});

  @override
  State<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends State<SyncScreen> {
  late Future<List<SyncIssue>> _issues = context.read<SyncProvider>().issues();

  void _reloadIssues() =>
      setState(() => _issues = context.read<SyncProvider>().issues());

  Future<void> _sync() async {
    final s = context.read<SyncProvider>();
    final r = await s.syncNow();
    if (!mounted) return;
    _reloadIssues();
    if (r == null) return;
    if (r.pushSkippedNotSignedIn && r.ok) {
      showMessage(context,
          'Catalogue reçu. Connectez le compte administrateur pour envoyer vos modifications.');
    } else {
      showMessage(context, r.ok ? 'Synchronisation réussie : ${r.summary}' : r.summary,
          error: !r.ok);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<SyncProvider>();
    return Scaffold(
      appBar: AppBar(title: const Text('Synchronisation')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (!s.cloudConfigured)
            _NotConfiguredCard()
          else ...[
            _AccountCard(onChanged: _reloadIssues),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _row(Icons.wifi, 'Connexion',
                        s.online ? 'En ligne' : 'Hors ligne'),
                    _row(Icons.cloud_upload_outlined, 'En attente d\'envoi',
                        '${s.counts.pending}'),
                    _row(Icons.error_outline, 'Erreurs', '${s.counts.errors}'),
                    _row(Icons.warning_amber_rounded, 'Conflits',
                        '${s.counts.conflicts}'),
                    _row(
                        Icons.history,
                        'Dernière synchronisation',
                        s.lastSyncAt == null
                            ? 'Jamais'
                            : formatDateTime(s.lastSyncAt!)),
                    if (s.lastSummary != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          s.lastSummary!,
                          style: TextStyle(
                              color: s.lastOk
                                  ? const Color(0xFF1B6B3A)
                                  : const Color(0xFFB3261E)),
                        ),
                      ),
                    const SizedBox(height: 14),
                    FilledButton.icon(
                      onPressed: s.running ? null : _sync,
                      icon: s.running
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.sync),
                      label: Text(s.running
                          ? 'Synchronisation…'
                          : 'Synchroniser maintenant'),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Une modification n\'est marquée « synchronisée » '
                      'qu\'après confirmation par le serveur. Sans Internet, '
                      'elle reste en attente et part automatiquement au '
                      'retour de la connexion.',
                      style: TextStyle(fontSize: 12, color: Color(0xFF7A7466)),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          FutureBuilder<List<SyncIssue>>(
            future: _issues,
            builder: (context, snap) {
              final issues = snap.data ?? const [];
              if (issues.isEmpty) return const SizedBox.shrink();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text('À traiter',
                        style: TextStyle(
                            fontFamily: 'serif',
                            fontSize: 17,
                            fontWeight: FontWeight.w600)),
                  ),
                  for (final i in issues)
                    _IssueCard(issue: i, onResolved: _reloadIssues),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _row(IconData icon, String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            Icon(icon, size: 18, color: const Color(0xFF7A7466)),
            const SizedBox(width: 10),
            Expanded(child: Text(label)),
            Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
          ],
        ),
      );
}

class _NotConfiguredCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final err = FirebaseBootstrap.initError;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(children: [
              Icon(Icons.cloud_off_outlined),
              SizedBox(width: 10),
              Text('Cloud non configuré',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            ]),
            const SizedBox(height: 10),
            Text(
              err != null
                  ? 'Firebase n\'a pas pu démarrer : $err'
                  : 'Cette version de l\'application a été compilée sans '
                      'configuration Firebase. Tout fonctionne sur ce '
                      'téléphone (catalogue, administration, sauvegarde), '
                      'mais rien n\'est publié en ligne.\n\n'
                      'Pour activer la synchronisation et le catalogue web, '
                      'suivez le guide FIREBASE_SETUP.md puis recompilez '
                      'l\'application.',
              style: const TextStyle(height: 1.45),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountCard extends StatefulWidget {
  final VoidCallback onChanged;
  const _AccountCard({required this.onChanged});

  @override
  State<_AccountCard> createState() => _AccountCardState();
}

class _AccountCardState extends State<_AccountCard> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _pwd = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _pwd.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.read<SyncProvider>().signIn(_email.text, _pwd.text);
      _pwd.clear();
      widget.onChanged();
    } catch (e) {
      setState(() => _error = CloudAuthService.messageFor(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reset() async {
    if (Validators.email(_email.text) != null) {
      setState(() => _error = 'Saisissez d\'abord votre e-mail.');
      return;
    }
    try {
      await context.read<SyncProvider>().cloudAuth.sendPasswordReset(_email.text);
      if (mounted) {
        showMessage(context, 'E-mail de réinitialisation envoyé.');
      }
    } catch (e) {
      setState(() => _error = CloudAuthService.messageFor(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<SyncProvider>();
    final state = s.adminState;
    if (state != CloudAdminState.signedOut &&
        state != CloudAdminState.unavailable) {
      final (IconData icon, String text, Color color) = switch (state) {
        CloudAdminState.admin => (
            Icons.verified_user_outlined,
            'Administrateur vérifié par le serveur',
            const Color(0xFF1B6B3A)
          ),
        CloudAdminState.notAdmin => (
            Icons.gpp_bad_outlined,
            'Ce compte n\'est pas déclaré administrateur dans Firestore '
                '(collection « admins »). Lecture seule.',
            const Color(0xFFB3261E)
          ),
        CloudAdminState.checking => (
            Icons.hourglass_empty,
            'Vérification…',
            const Color(0xFF8A6A1F)
          ),
        _ => (
            Icons.error_outline,
            'Vérification impossible (hors ligne ?).',
            const Color(0xFF8A6A1F)
          ),
      };
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Compte administrateur cloud',
                  style: TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              Text(s.cloudEmail ?? ''),
              const SizedBox(height: 8),
              Row(children: [
                Icon(icon, color: color, size: 18),
                const SizedBox(width: 8),
                Expanded(child: Text(text, style: TextStyle(color: color))),
              ]),
              const SizedBox(height: 12),
              Row(
                children: [
                  if (state == CloudAdminState.error ||
                      state == CloudAdminState.notAdmin)
                    TextButton(
                        onPressed: s.checkAdmin,
                        child: const Text('Vérifier à nouveau')),
                  const Spacer(),
                  OutlinedButton(
                    onPressed: () async {
                      final ok = await confirmDialog(context,
                          title: 'Se déconnecter ?',
                          message: 'Les modifications ne seront plus envoyées '
                              'en ligne tant que vous ne serez pas reconnecté.');
                      if (ok) await s.signOut();
                    },
                    child: const Text('Se déconnecter'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Compte administrateur cloud',
                  style: TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              const Text(
                'Connectez-vous pour publier vos produits et paramètres. '
                'Sans connexion, l\'application reçoit le catalogue mais '
                'n\'envoie rien.',
                style: TextStyle(fontSize: 13, color: Color(0xFF5E5849)),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                decoration: const InputDecoration(labelText: 'E-mail'),
                validator: Validators.email,
              ),
              const SizedBox(height: 12),
              PasswordField(
                controller: _pwd,
                label: 'Mot de passe',
                validator: (v) =>
                    (v == null || v.isEmpty) ? 'Obligatoire.' : null,
                onSubmitted: (_) => _signIn(),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!,
                    style: const TextStyle(color: Color(0xFFB3261E))),
              ],
              const SizedBox(height: 14),
              FilledButton(
                onPressed: _busy ? null : _signIn,
                child: Text(_busy ? 'Connexion…' : 'Se connecter'),
              ),
              TextButton(
                  onPressed: _reset,
                  child: const Text('Mot de passe cloud oublié ?')),
            ],
          ),
        ),
      ),
    );
  }
}

class _IssueCard extends StatelessWidget {
  final SyncIssue issue;
  final VoidCallback onResolved;
  const _IssueCard({required this.issue, required this.onResolved});

  @override
  Widget build(BuildContext context) {
    final isConflict = issue.remote != null;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Icon(isConflict ? Icons.warning_amber_rounded : Icons.error_outline,
                  color: const Color(0xFFB3261E), size: 20),
              const SizedBox(width: 8),
              Expanded(
                  child: Text(issue.label,
                      style: const TextStyle(fontWeight: FontWeight.w600))),
            ]),
            const SizedBox(height: 8),
            if (isConflict)
              Text(
                'Cet élément a été modifié ailleurs (autre appareil ou '
                'console) pendant que vous le modifiiez ici.'
                '${issue.remote!['deleted'] == true ? ' Il a été supprimé en ligne.' : ''}'
                '${issue.remote!['name'] is String ? '\nVersion en ligne : « ${issue.remote!['name']} »' : ''}',
                style: const TextStyle(height: 1.4),
              )
            else
              Text(issue.error ?? '', style: const TextStyle(height: 1.4)),
            if (isConflict) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        await context.read<SyncProvider>().keepRemote(issue);
                        onResolved();
                      },
                      child: const Text('Garder la version en ligne'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      onPressed: () async {
                        final s = context.read<SyncProvider>();
                        await s.keepLocal(issue);
                        onResolved();
                        s.scheduleSync(delay: Duration.zero);
                      },
                      child: const Text('Garder ma version'),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
