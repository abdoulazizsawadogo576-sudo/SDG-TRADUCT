import 'package:material_ui/material_ui.dart';

import '../models/shop_settings.dart';
import '../utils/constants.dart';
import 'media_image.dart';

/// Logo typographique : SAWADOGO / filet doré / PRÉCOMMANDE 🇨🇳🇧🇫.
/// Si l'administrateur a choisi un logo image, il est affiché à la place.
class BrandLogo extends StatelessWidget {
  final ShopSettings settings;
  final double scale;
  final bool onDark;
  final bool forceTypographic;

  const BrandLogo({
    super.key,
    required this.settings,
    this.scale = 1,
    this.onDark = false,
    this.forceTypographic = false,
  });

  @override
  Widget build(BuildContext context) {
    final logo = settings.logo;
    if (logo != null && !forceTypographic) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8 * scale),
        child: SizedBox(
          height: 44 * scale,
          child: MediaImage(item: logo, fit: BoxFit.contain),
        ),
      );
    }
    return TypographicLogo(
      name: settings.shopName,
      scale: scale,
      color: onDark ? Colors.white : Color(settings.primaryColor),
      accent: Color(settings.accentColor),
    );
  }
}

class TypographicLogo extends StatelessWidget {
  final String name;
  final double scale;
  final Color color;
  final Color accent;

  const TypographicLogo({
    super.key,
    required this.name,
    this.scale = 1,
    required this.color,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    // « SAWADOGO PRÉCOMMANDE » -> ligne 1 « SAWADOGO », ligne 2 le reste.
    final words = name.trim().toUpperCase().split(RegExp(r'\s+'));
    final first = words.isEmpty ? '' : words.first;
    final rest = words.length > 1 ? words.sublist(1).join(' ') : '';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          first,
          maxLines: 1,
          style: TextStyle(
            fontFamily: 'serif',
            fontSize: 22 * scale,
            fontWeight: FontWeight.w700,
            letterSpacing: 5 * scale,
            color: color,
            height: 1.05,
          ),
        ),
        SizedBox(height: 4 * scale),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 18 * scale, height: 1, color: accent),
            SizedBox(width: 6 * scale),
            Text(
              rest.isEmpty ? AppConstants.flags : rest,
              maxLines: 1,
              style: TextStyle(
                fontSize: 9.5 * scale,
                fontWeight: FontWeight.w600,
                letterSpacing: 3.2 * scale,
                color: accent,
              ),
            ),
            if (rest.isNotEmpty) ...[
              SizedBox(width: 5 * scale),
              Text(AppConstants.flags,
                  style: TextStyle(fontSize: 10 * scale)),
            ],
            SizedBox(width: 6 * scale),
            Container(width: 18 * scale, height: 1, color: accent),
          ],
        ),
      ],
    );
  }
}
