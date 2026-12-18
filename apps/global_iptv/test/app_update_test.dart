import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/app_update.dart';

Map<String, Object?> release(String tag) => {
  'tag_name': tag,
  'body': '- Novidades',
  'html_url': 'https://example.com/r',
  'assets': [
    for (final n in [
      'GLOBAL-IPTV-$tag-telemovel-e-box-64bits.apk',
      'GLOBAL-IPTV-$tag-TV-box-32bits.apk',
      'GLOBAL-IPTV-$tag-emulador-PC.apk',
      'GlobalIPTV-Setup-$tag.exe',
    ])
      {'name': n, 'browser_download_url': 'https://example.com/$n', 'size': 3},
  ],
};

void main() {
  setUpAll(() => HttpOverrides.global = null);

  test('compara versões', () {
    expect(isNewerVersion('0.16.0', '0.15.0'), isTrue);
    expect(isNewerVersion('0.15.1', '0.15.0'), isTrue);
    expect(isNewerVersion('1.0.0', '0.99.9'), isTrue);
    expect(isNewerVersion('0.15.0', '0.15.0'), isFalse);
    expect(isNewerVersion('0.9.0', '0.15.0'), isFalse);
    expect(isNewerVersion('lixo', '0.15.0'), isFalse);
  });

  test('escolhe o ficheiro de cada aparelho', () {
    final r = AppRelease.fromGitHub(release('v0.16.0'))!;
    expect(r.version, '0.16.0');
    expect(
      pickAsset(r.assets, UpdateTarget.android64)!.name,
      contains('64bits'),
    );
    expect(
      pickAsset(r.assets, UpdateTarget.android32)!.name,
      contains('32bits'),
    );
    expect(pickAsset(r.assets, UpdateTarget.windows)!.name, endsWith('.exe'));
    expect(pickAsset(r.assets, UpdateTarget.none), isNull);
  });

  test('check só devolve versões mais novas, uma vez por dia', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    var tag = 'v0.16.0';
    server.listen((req) {
      req.response
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(release(tag)))
        ..close();
    });
    final updater = AppUpdater(
      feedUrl: 'http://127.0.0.1:${server.port}/latest',
      target: UpdateTarget.android64,
    );
    expect((await updater.check('0.15.0'))!.version, '0.16.0');
    expect(await updater.check('0.16.0'), isNull);
    final now = DateTime(2026, 12, 18, 10);
    expect(await updater.checkDaily('0.15.0', now: now), isNotNull);
    expect(
      await updater.checkDaily(
        '0.15.0',
        now: now.add(const Duration(hours: 2)),
      ),
      isNull,
    );
    tag = 'v0.14.0';
    expect(await updater.check('0.15.0'), isNull);
    await server.close(force: true);
  });
}
