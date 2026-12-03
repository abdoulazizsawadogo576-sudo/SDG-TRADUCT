import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sawadogo_precommande/utils/constants.dart';
import 'package:sawadogo_precommande/utils/formatters.dart';
import 'package:sawadogo_precommande/utils/validators.dart';
import 'package:sawadogo_precommande/utils/whatsapp_link.dart';

void main() {
  setUpAll(() => initializeDateFormatting('fr_FR'));

  test('format FCFA', () {
    expect(formatFcfa(125000), '125 000 FCFA');
    expect(formatFcfa(1500, withCurrency: false), '1 500');
    expect(parseFcfa('125 000'), 125000);
    expect(parseFcfa('abc'), isNull);
  });

  test('recherche insensible aux accents', () {
    expect(normalizeForSearch('Téléphone Électronique'),
        'telephone electronique');
  });

  test('message WhatsApp par défaut', () {
    final msg = buildWhatsappMessage(AppConstants.defaultWhatsappMessage,
        productName: 'iPhone 15', price: 650000);
    expect(
        msg,
        'Bonjour, je suis intéressé(e) par ce produit : iPhone 15.\n'
        'Prix affiché : 650 000 FCFA.\n'
        'Je voudrais avoir plus d\'informations sur la disponibilité et les '
        'conditions de précommande.');
    final uri = buildWhatsappUri('+226 54 23 18 37', msg);
    expect(uri.toString(), startsWith('https://wa.me/22654231837?text='));
    expect(Uri.decodeComponent(uri.query.substring(5)), msg);
  });

  test('validations', () {
    expect(Validators.whatsapp('+226 54 23 18 37'), isNull);
    expect(Validators.whatsapp('123'), isNotNull);
    expect(Validators.price('0'), isNotNull);
    expect(Validators.price('15 000'), isNull);
    expect(Validators.newPassword('court1'), isNotNull);
    expect(Validators.newPassword('motdepasse'), isNotNull);
    expect(Validators.newPassword('motdepasse1'), isNull);
    expect(Validators.hexColor('#B8963E'), isNull);
    expect(Validators.hexColor('doré'), isNotNull);
    expect(Validators.productName(''), isNotNull);
  });
}
