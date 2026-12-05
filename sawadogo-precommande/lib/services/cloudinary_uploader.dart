import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'remote_gateway.dart';

/// Hébergement des photos et vidéos sur Cloudinary (sans carte bancaire),
/// utilisé à la place de Firebase Storage quand il est configuré :
///   CLOUDINARY_CLOUD_NAME / CLOUDINARY_UPLOAD_PRESET dans config/firebase.json
///
/// L'envoi passe par un « upload preset » non signé : aucun secret n'est
/// stocké dans l'APK. Le catalogue reste protégé par les règles Firestore
/// (seul un administrateur peut y référencer une URL).
class CloudinaryUploader {
  static const cloudName = String.fromEnvironment('CLOUDINARY_CLOUD_NAME');
  static const uploadPreset =
      String.fromEnvironment('CLOUDINARY_UPLOAD_PRESET');

  static bool get isConfigured =>
      cloudName.isNotEmpty && uploadPreset.isNotEmpty;

  /// Limites du forfait gratuit Cloudinary (fichier unique).
  static const maxImageBytes = 10 * 1024 * 1024;
  static const maxVideoBytes = 100 * 1024 * 1024;

  final HttpClient Function() _clientFactory;
  final Uri? _endpointOverride;
  final String _preset;

  /// [endpoint] et [preset] ne servent qu'aux tests.
  CloudinaryUploader(
      {HttpClient Function()? clientFactory, Uri? endpoint, String? preset})
      : _clientFactory = clientFactory ?? HttpClient.new,
        _endpointOverride = endpoint,
        _preset = preset ?? uploadPreset;

  /// Envoie [file] et retourne son URL https publique, uniquement après la
  /// réponse positive du serveur Cloudinary.
  Future<String> upload(File file, String contentType) async {
    final isVideo = contentType.startsWith('video/');
    final size = await file.length();
    final max = isVideo ? maxVideoBytes : maxImageBytes;
    if (size > max) {
      throw RemoteException(isVideo
          ? 'Vidéo trop lourde pour l\'hébergement gratuit (100 Mo maximum).'
          : 'Photo trop lourde pour l\'hébergement gratuit (10 Mo maximum).');
    }

    final kind = isVideo ? 'video' : 'image';
    final uri = _endpointOverride?.resolve('$kind/upload') ??
        Uri.https('api.cloudinary.com', '/v1_1/$cloudName/$kind/upload');
    final boundary = '----sawadogo${Random.secure().nextInt(1 << 32)}'
        '${DateTime.now().microsecondsSinceEpoch}';
    final name = file.uri.pathSegments.isEmpty
        ? 'fichier'
        : file.uri.pathSegments.last.replaceAll('"', '');

    final head = utf8.encode('--$boundary\r\n'
        'Content-Disposition: form-data; name="upload_preset"\r\n\r\n'
        '$_preset\r\n'
        '--$boundary\r\n'
        'Content-Disposition: form-data; name="file"; filename="$name"\r\n'
        'Content-Type: $contentType\r\n\r\n');
    final tail = utf8.encode('\r\n--$boundary--\r\n');

    final client = _clientFactory()
      ..connectionTimeout = const Duration(seconds: 30)
      ..idleTimeout = const Duration(seconds: 30);
    try {
      final req = await client.postUrl(uri);
      req.headers.contentType =
          ContentType('multipart', 'form-data', parameters: {'boundary': boundary});
      req.contentLength = head.length + size + tail.length;
      req.add(head);
      await req.addStream(file.openRead());
      req.add(tail);
      final res = await req.close().timeout(const Duration(minutes: 15));
      final body = await res
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(minutes: 2));
      Map<String, dynamic>? json;
      try {
        final d = jsonDecode(body);
        if (d is Map<String, dynamic>) json = d;
      } catch (_) {}

      if (res.statusCode == 200 && json?['secure_url'] is String) {
        return json!['secure_url'] as String;
      }
      final msg = (json?['error'] is Map ? json!['error']['message'] : null)
              as String? ??
          'HTTP ${res.statusCode}';
      throw RemoteException(_explain(res.statusCode, msg),
          permissionDenied: res.statusCode == 401 || res.statusCode == 403);
    } on RemoteException {
      rethrow;
    } on TimeoutException {
      throw const RemoteException(
          'Envoi de la photo trop long. Connexion trop lente ? Réessayez.');
    } on SocketException {
      throw const RemoteException(
          'Hébergement des photos injoignable. Vérifiez la connexion Internet.');
    } on HttpException catch (e) {
      throw RemoteException('Envoi de la photo interrompu : ${e.message}');
    } finally {
      client.close(force: true);
    }
  }

  static String _explain(int status, String msg) {
    final m = msg.toLowerCase();
    if (m.contains('upload preset') && m.contains('not found')) {
      return 'Hébergement des photos : le réglage « $uploadPreset » est '
          'introuvable sur Cloudinary.';
    }
    if (m.contains('unsigned')) {
      return 'Hébergement des photos : le réglage « $uploadPreset » doit être '
          'en mode « Unsigned » sur Cloudinary.';
    }
    if (status == 420 || m.contains('rate limit') || m.contains('quota')) {
      return 'Quota gratuit Cloudinary atteint. Réessayez plus tard.';
    }
    return 'Hébergement des photos (Cloudinary) : $msg';
  }
}
