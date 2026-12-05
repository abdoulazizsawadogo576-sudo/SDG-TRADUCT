import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sawadogo_precommande/services/cloudinary_uploader.dart';
import 'package:sawadogo_precommande/services/remote_gateway.dart';

void main() {
  late HttpServer server;
  late Directory tmp;
  final received = <Map<String, Object?>>[];
  (int, Map<String, Object?>) Function(HttpRequest) reply =
      (_) => (200, {'secure_url': 'https://res.example/x.jpg'});

  setUp(() async {
    received.clear();
    tmp = await Directory.systemTemp.createTemp('cld');
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) async {
      final bytes = await req.fold<List<int>>([], (a, b) => a..addAll(b));
      received.add({
        'path': req.uri.path,
        'type': req.headers.contentType?.mimeType,
        'length': req.headers.contentLength,
        'body': latin1.decode(bytes),
        'bytes': bytes.length,
      });
      final (code, json) = reply(req);
      req.response
        ..statusCode = code
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(json));
      await req.response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
    await tmp.delete(recursive: true);
  });

  CloudinaryUploader uploader() => CloudinaryUploader(
      endpoint: Uri.parse('http://127.0.0.1:${server.port}/v1_1/demo/'),
      preset: 'sawadogo_catalogue');

  test('envoi multipart : preset, fichier complet, URL retournée', () async {
    final f = File('${tmp.path}/photo.jpg')
      ..writeAsBytesSync(List.generate(5000, (i) => i % 256));
    final url = await uploader().upload(f, 'image/jpeg');
    expect(url, 'https://res.example/x.jpg');
    final r = received.single;
    expect(r['path'], '/v1_1/demo/image/upload');
    expect(r['type'], 'multipart/form-data');
    expect(r['length'], r['bytes']);
    final body = r['body'] as String;
    expect(body, contains('name="upload_preset"\r\n\r\nsawadogo_catalogue\r\n'));
    expect(body, contains('filename="photo.jpg"'));
    expect(body, contains('Content-Type: image/jpeg'));
    expect(body, contains(latin1.decode(f.readAsBytesSync())));
  });

  test('les vidéos vont vers le point d\'envoi vidéo', () async {
    final f = File('${tmp.path}/v.mp4')..writeAsBytesSync([1, 2, 3]);
    await uploader().upload(f, 'video/mp4');
    expect(received.single['path'], '/v1_1/demo/video/upload');
  });

  test('erreur du serveur traduite, aucune URL considérée comme envoyée', () async {
    reply = (_) => (400, {'error': {'message': 'Upload preset not found'}});
    final f = File('${tmp.path}/p.jpg')..writeAsBytesSync([1]);
    await expectLater(
        uploader().upload(f, 'image/jpeg'),
        throwsA(isA<RemoteException>().having(
            (e) => e.message, 'message', contains('introuvable'))));
    reply = (_) => (200, {'secure_url': 'https://res.example/x.jpg'});
  });

  test('réponse 200 sans URL = échec', () async {
    reply = (_) => (200, {'unexpected': true});
    final f = File('${tmp.path}/p.jpg')..writeAsBytesSync([1]);
    await expectLater(uploader().upload(f, 'image/jpeg'),
        throwsA(isA<RemoteException>()));
    reply = (_) => (200, {'secure_url': 'https://res.example/x.jpg'});
  });

  test('photo trop lourde refusée avant envoi', () async {
    final f = File('${tmp.path}/big.jpg');
    final raf = f.openSync(mode: FileMode.write)
      ..setPositionSync(CloudinaryUploader.maxImageBytes + 1)
      ..writeByteSync(0);
    raf.closeSync();
    await expectLater(uploader().upload(f, 'image/jpeg'),
        throwsA(isA<RemoteException>()));
    expect(received, isEmpty);
  });

  test('serveur injoignable', () async {
    final dead = CloudinaryUploader(
        endpoint: Uri.parse('http://127.0.0.1:1/v1_1/demo/'), preset: 'p');
    final f = File('${tmp.path}/p.jpg')..writeAsBytesSync([1]);
    await expectLater(dead.upload(f, 'image/jpeg'),
        throwsA(isA<RemoteException>()));
  });
}
