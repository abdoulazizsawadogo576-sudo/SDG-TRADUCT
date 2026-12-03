import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/media_item.dart';
import '../providers/app_services.dart';

/// Affiche une image : fichier local s'il existe, sinon l'URL distante
/// (mise en cache sur l'appareil pour la consultation hors ligne).
class MediaImage extends StatelessWidget {
  final MediaItem? item;
  final BoxFit fit;
  final double? width;
  final double? height;

  const MediaImage({
    super.key,
    required this.item,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
  });

  @override
  Widget build(BuildContext context) {
    final m = item;
    if (m == null) return _placeholder(context);
    final file = context.read<AppServices>().media.localFile(m);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final cacheW = width != null ? (width! * dpr).round() : null;
    if (file != null) {
      return Image.file(
        file,
        fit: fit,
        width: width,
        height: height,
        cacheWidth: cacheW,
        errorBuilder: (_, _, _) => _placeholder(context, broken: true),
      );
    }
    if (m.remoteUrl != null) {
      return CachedNetworkImage(
        imageUrl: m.remoteUrl!,
        fit: fit,
        width: width,
        height: height,
        memCacheWidth: cacheW,
        fadeInDuration: const Duration(milliseconds: 200),
        placeholder: (_, _) => Container(color: const Color(0xFFF1EEE7)),
        errorWidget: (_, _, _) => _placeholder(context, broken: true),
      );
    }
    return _placeholder(context, broken: true);
  }

  Widget _placeholder(BuildContext context, {bool broken = false}) =>
      Container(
        width: width,
        height: height,
        color: const Color(0xFFF1EEE7),
        alignment: Alignment.center,
        child: Icon(
          broken ? Icons.image_not_supported_outlined : Icons.photo_outlined,
          color: const Color(0xFFBDB6A6),
          size: 32,
        ),
      );
}
