import 'formatters.dart';

/// Remplace les variables du modèle de message.
String buildWhatsappMessage(
  String template, {
  required String productName,
  required int price,
}) {
  return template
      .replaceAll('[NOM DU PRODUIT]', productName)
      .replaceAll('[PRIX]', formatFcfa(price, withCurrency: false));
}

/// Lien wa.me (fonctionne avec WhatsApp et WhatsApp Business).
Uri buildWhatsappUri(String phone, String message) {
  final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
  return Uri.parse(
      'https://wa.me/$digits?text=${Uri.encodeComponent(message)}');
}
