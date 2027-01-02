import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/player_factory.dart';
import 'package:global_iptv/core/profile_scope.dart';
import 'package:global_iptv/core/start_prefs.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    privateMode = false;
    kidsProfileActive = false;
    activeProfileId = 'default';
  });

  test(
    'abrir no último canal: desligado por omissão, guardado por perfil',
    () async {
      final p = StartPrefs();
      await p.load();
      expect(p.openLastChannel, isFalse);
      await p.setOpenLastChannel(true);
      final again = StartPrefs();
      await again.load();
      expect(again.openLastChannel, isTrue);
      activeProfileId = 'p2';
      final other = StartPrefs();
      await other.load();
      expect(other.openLastChannel, isFalse);
    },
  );

  test('só abre com canal recente, fora do anónimo e do perfil Crianças', () {
    expect(shouldOpenLastChannel(enabled: true, hasLastChannel: true), isTrue);
    expect(
      shouldOpenLastChannel(enabled: false, hasLastChannel: true),
      isFalse,
    );
    expect(
      shouldOpenLastChannel(enabled: true, hasLastChannel: false),
      isFalse,
    );
    privateMode = true;
    expect(shouldOpenLastChannel(enabled: true, hasLastChannel: true), isFalse);
    privateMode = false;
    kidsProfileActive = true;
    expect(shouldOpenLastChannel(enabled: true, hasLastChannel: true), isFalse);
  });

  test('direto guarda o que passou para recuar; baixa latência não', () {
    final live = mpvTuning(vod: false, bufferBytes: 1 << 25);
    expect(live['force-seekable'], 'yes');
    expect(live['demuxer-max-back-bytes'], '32MiB');
    final quick = mpvTuning(vod: false, bufferBytes: 1 << 25, lowLatency: true);
    expect(quick.containsKey('force-seekable'), isFalse);
    expect(
      mpvTuning(vod: true, bufferBytes: 1 << 25)['force-seekable'],
      isNull,
    );
  });
}
