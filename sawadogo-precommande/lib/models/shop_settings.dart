import '../utils/constants.dart';
import 'media_item.dart';
import 'sync_meta.dart';

/// Paramètres de la boutique (un seul enregistrement, id « shop »).
class ShopSettings {
  static const String docId = 'shop';

  final String shopName;
  final String description;
  final String whatsappNumber;
  final String whatsappMessage;
  final String deliveryInfo;
  final String airFreightDelay;
  final String seaFreightDelay;
  final String preorderTerms;
  final int primaryColor;
  final int accentColor;
  final int backgroundColor;
  final MediaItem? logo;
  final MediaItem? banner;
  final int updatedAt;
  final SyncMeta sync;

  const ShopSettings({
    required this.shopName,
    required this.description,
    required this.whatsappNumber,
    required this.whatsappMessage,
    required this.deliveryInfo,
    required this.airFreightDelay,
    required this.seaFreightDelay,
    required this.preorderTerms,
    required this.primaryColor,
    required this.accentColor,
    required this.backgroundColor,
    this.logo,
    this.banner,
    required this.updatedAt,
    this.sync = const SyncMeta(),
  });

  factory ShopSettings.defaults() => const ShopSettings(
        shopName: 'SAWADOGO PRÉCOMMANDE',
        description:
            'Vos articles importés de Chine, livrés au Burkina Faso. '
            'Téléphones, montres, mode, électronique et bien plus, '
            'sur commande ou en précommande.',
        whatsappNumber: AppConstants.defaultWhatsapp,
        whatsappMessage: AppConstants.defaultWhatsappMessage,
        deliveryInfo: 'Livraison à Ouagadougou et envoi dans les autres '
            'villes du Burkina Faso. Contactez-nous sur WhatsApp pour '
            'connaître les frais.',
        airFreightDelay: '10 à 21 jours',
        seaFreightDelay: '45 à 75 jours',
        preorderTerms: 'Un acompte est demandé pour valider la précommande. '
            'Le solde est réglé à la réception du produit.',
        primaryColor: 0xFF111111,
        accentColor: 0xFFB8963E,
        backgroundColor: 0xFFFAF8F4,
        updatedAt: 0,
        // Les valeurs par défaut ne sont jamais envoyées tant que
        // l'administrateur ne les a pas enregistrées.
        sync: SyncMeta(dirty: false),
      );

  ShopSettings copyWith({
    String? shopName,
    String? description,
    String? whatsappNumber,
    String? whatsappMessage,
    String? deliveryInfo,
    String? airFreightDelay,
    String? seaFreightDelay,
    String? preorderTerms,
    int? primaryColor,
    int? accentColor,
    int? backgroundColor,
    MediaItem? logo,
    bool clearLogo = false,
    MediaItem? banner,
    bool clearBanner = false,
    int? updatedAt,
    SyncMeta? sync,
  }) =>
      ShopSettings(
        shopName: shopName ?? this.shopName,
        description: description ?? this.description,
        whatsappNumber: whatsappNumber ?? this.whatsappNumber,
        whatsappMessage: whatsappMessage ?? this.whatsappMessage,
        deliveryInfo: deliveryInfo ?? this.deliveryInfo,
        airFreightDelay: airFreightDelay ?? this.airFreightDelay,
        seaFreightDelay: seaFreightDelay ?? this.seaFreightDelay,
        preorderTerms: preorderTerms ?? this.preorderTerms,
        primaryColor: primaryColor ?? this.primaryColor,
        accentColor: accentColor ?? this.accentColor,
        backgroundColor: backgroundColor ?? this.backgroundColor,
        logo: clearLogo ? null : (logo ?? this.logo),
        banner: clearBanner ? null : (banner ?? this.banner),
        updatedAt: updatedAt ?? this.updatedAt,
        sync: sync ?? this.sync,
      );

  Map<String, dynamic> _fields({required bool remote}) => {
        'shopName': shopName,
        'description': description,
        'whatsappNumber': whatsappNumber,
        'whatsappMessage': whatsappMessage,
        'deliveryInfo': deliveryInfo,
        'airFreightDelay': airFreightDelay,
        'seaFreightDelay': seaFreightDelay,
        'preorderTerms': preorderTerms,
        'primaryColor': primaryColor,
        'accentColor': accentColor,
        'backgroundColor': backgroundColor,
        'logo': logo == null
            ? null
            : (remote
                ? (logo!.isUploaded ? logo!.toRemote() : null)
                : logo!.toJson()),
        'banner': banner == null
            ? null
            : (remote
                ? (banner!.isUploaded ? banner!.toRemote() : null)
                : banner!.toJson()),
        'updatedAt': updatedAt,
      };

  Map<String, dynamic> toJson() => _fields(remote: false);
  Map<String, dynamic> toRemote() => _fields(remote: true);

  factory ShopSettings.fromJson(Map<String, dynamic> j, {SyncMeta? sync}) {
    final d = ShopSettings.defaults();
    MediaItem? media(Object? v) => v is Map
        ? MediaItem.fromJson(Map<String, dynamic>.from(v))
        : null;
    int color(Object? v, int fallback) => (v as num?)?.toInt() ?? fallback;
    String text(Object? v, String fallback) =>
        v is String && v.trim().isNotEmpty ? v : fallback;
    return ShopSettings(
      shopName: text(j['shopName'], d.shopName),
      description: text(j['description'], d.description),
      whatsappNumber: text(j['whatsappNumber'], d.whatsappNumber),
      whatsappMessage: text(j['whatsappMessage'], d.whatsappMessage),
      deliveryInfo: text(j['deliveryInfo'], d.deliveryInfo),
      airFreightDelay: text(j['airFreightDelay'], d.airFreightDelay),
      seaFreightDelay: text(j['seaFreightDelay'], d.seaFreightDelay),
      preorderTerms: text(j['preorderTerms'], d.preorderTerms),
      primaryColor: color(j['primaryColor'], d.primaryColor),
      accentColor: color(j['accentColor'], d.accentColor),
      backgroundColor: color(j['backgroundColor'], d.backgroundColor),
      logo: media(j['logo']),
      banner: media(j['banner']),
      updatedAt: (j['updatedAt'] as num?)?.toInt() ?? 0,
      sync: sync ??
          SyncMeta.clean((j['rev'] as num?)?.toInt() ?? 0),
    );
  }
}
