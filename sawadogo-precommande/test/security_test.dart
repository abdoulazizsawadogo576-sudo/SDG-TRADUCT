import 'package:flutter_test/flutter_test.dart';
import 'package:sawadogo_precommande/services/admin_auth_service.dart';
import 'package:sawadogo_precommande/utils/password_hasher.dart';

String hex(List<int> b) =>
    b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

void main() {
  test('PBKDF2-HMAC-SHA256 : vecteur de test RFC 7914', () {
    final out = PasswordHasher.pbkdf2('passwd', 'salt'.codeUnits,
        iterations: 1, keyLength: 64);
    expect(
        hex(out),
        '55ac046e56e3089fec1691c22544b605f94185216dde0465e68b9d57c20dacbc'
        '49ca9cccf179b645991664b39d77ef317c71b845b1e30bd509112041d3a19783');
  });

  group('mot de passe administrateur', () {
    late MemorySecureStore store;
    late DateTime now;
    late AdminAuthService auth;

    setUp(() {
      store = MemorySecureStore();
      now = DateTime(2026, 1, 1, 12);
      auth = AdminAuthService(store, iterations: 1000, clock: () => now);
    });

    test('aucun mot de passe par défaut', () async {
      expect(await auth.isConfigured(), isFalse);
      expect((await auth.verify('admin')).outcome, LoginOutcome.notConfigured);
    });

    test('création unique puis vérification, jamais stocké en clair', () async {
      expect(await auth.createInitialPassword('Sawadogo2026'), isTrue);
      expect(await auth.createInitialPassword('Autre12345'), isFalse,
          reason: 'la configuration initiale ne peut pas être rejouée');
      expect(store.data.values.join(), isNot(contains('Sawadogo2026')));
      expect((await auth.verify('Sawadogo2026')).outcome, LoginOutcome.success);
      expect((await auth.verify('sawadogo2026')).outcome,
          LoginOutcome.wrongPassword);
    });

    test('blocage progressif après 5 échecs', () async {
      await auth.setPassword('Correct123');
      for (var i = 0; i < 4; i++) {
        final r = await auth.verify('faux');
        expect(r.outcome, LoginOutcome.wrongPassword);
        expect(r.remainingAttempts, 4 - i);
      }
      final locked = await auth.verify('faux');
      expect(locked.outcome, LoginOutcome.locked);
      expect(locked.retryAfter, const Duration(seconds: 30));
      // Même le bon mot de passe est refusé pendant le blocage.
      expect((await auth.verify('Correct123')).outcome, LoginOutcome.locked);
      now = now.add(const Duration(seconds: 31));
      expect((await auth.verify('Correct123')).outcome, LoginOutcome.success);
    });

    test('changement de mot de passe', () async {
      await auth.setPassword('Ancien123');
      expect(await auth.changePassword('mauvais', 'Nouveau123'), isFalse);
      expect(await auth.changePassword('Ancien123', 'Nouveau123'), isTrue);
      expect((await auth.verify('Nouveau123')).outcome, LoginOutcome.success);
      expect((await auth.verify('Ancien123')).outcome,
          LoginOutcome.wrongPassword);
    });
  });
}
