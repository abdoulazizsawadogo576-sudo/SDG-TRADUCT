/// Valeurs par défaut et constantes de l'application.
class AppConstants {
  AppConstants._();

  static const String appName = 'Sawadogo Précommande';
  static const String flags = '🇨🇳🇧🇫';
  static const String defaultWhatsapp = '+226 54 23 18 37';

  static const String defaultWhatsappMessage =
      'Bonjour, je suis intéressé(e) par ce produit : [NOM DU PRODUIT].\n'
      'Prix affiché : [PRIX] FCFA.\n'
      'Je voudrais avoir plus d\'informations sur la disponibilité et les '
      'conditions de précommande.';

  static const List<String> defaultCategories = [
    'Téléphones et tablettes',
    'Montres connectées',
    'Vêtements',
    'Chaussures',
    'Lunettes',
    'Accessoires',
    'Électronique',
    'Gaming',
    'Maison et décoration',
    'Gadgets',
    'Autres',
  ];

  /// Limites des médias.
  static const int maxImagesPerProduct = 10;
  static const int maxImageBytes = 10 * 1024 * 1024; // 10 Mo après compression
  static const int maxVideoBytes = 100 * 1024 * 1024; // 100 Mo
  static const int imageMaxDimension = 1600;
  static const int imageQuality = 80;

  /// Sécurité du mot de passe local.
  static const int minPasswordLength = 8;
  static const int pbkdf2Iterations = 150000;
  static const int maxFailedAttempts = 5;
}
