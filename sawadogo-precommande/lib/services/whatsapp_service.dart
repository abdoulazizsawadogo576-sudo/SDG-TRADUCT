import 'package:url_launcher/url_launcher.dart';

import '../models/product.dart';
import '../models/shop_settings.dart';
import '../utils/whatsapp_link.dart';

class WhatsappService {
  /// Ouvre WhatsApp avec le message prérempli. Retourne false si aucune
  /// application ne peut ouvrir le lien.
  static Future<bool> contactAboutProduct(
      ShopSettings s, Product product) async {
    final msg = buildWhatsappMessage(s.whatsappMessage,
        productName: product.name, price: product.price);
    return _open(buildWhatsappUri(s.whatsappNumber, msg));
  }

  static Future<bool> contactShop(ShopSettings s) => _open(buildWhatsappUri(
      s.whatsappNumber, 'Bonjour ${s.shopName}, je souhaite des informations.'));

  static Future<bool> _open(Uri uri) async {
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}
