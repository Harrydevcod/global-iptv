import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/m3u.dart';
import 'package:global_iptv/core/player_factory.dart';
import 'package:global_iptv/core/stream_quality.dart';

PlaylistEntry ch(String title, int id) =>
    PlaylistEntry(title: title, url: Uri.parse('http://x/live/u/p/$id.ts'));

void main() {
  test('qualidade pelo nome', () {
    expect(tierOf('PT| SPORT TV 1 FHD'), VideoTier.fhd);
    expect(tierOf('TVI 4K'), VideoTier.uhd);
    expect(tierOf('RTP 1 HD'), VideoTier.hd);
    expect(tierOf('SIC (SD)'), VideoTier.sd);
    expect(tierOf('Canal 1080p'), VideoTier.fhd);
    expect(tierOf('RTC'), isNull);
    expect(tierOf('Hollywood'), isNull);
  });

  test('nome-base junta versões do mesmo canal', () {
    expect(
      channelBaseName('PT| SPORT TV 1 FHD'),
      channelBaseName('PT| Sport TV 1 HD'),
    );
    expect(channelBaseName('TVI 4K HEVC'), channelBaseName('TVI'));
    expect(
      channelBaseName('Sport TV 1 HD') == channelBaseName('Sport TV 2 HD'),
      isFalse,
    );
  });

  final list = [
    ch('PT| Sport TV 1 HD', 1),
    ch('PT| Sport TV 2 HD', 2),
    ch('PT| Sport TV 1 4K', 3),
    ch('PT| Sport TV 1 SD', 4),
    ch('PT| Sport TV 1 FHD', 5),
  ];

  test('versões ordenadas da melhor para a pior', () {
    final v = versionsOf(list[0], list);
    expect(v.map((e) => e.title), [
      'PT| Sport TV 1 4K',
      'PT| Sport TV 1 FHD',
      'PT| Sport TV 1 HD',
      'PT| Sport TV 1 SD',
    ]);
    expect(versionsOf(list[1], list), [list[1]]);
  });

  test('escolha conforme o modo', () {
    expect(pickVersion(list[0], list, QualityMode.auto).title, contains('4K'));
    expect(pickVersion(list[0], list, QualityMode.chosen), list[0]);
    expect(pickVersion(list[2], list, QualityMode.saver), list[0]);
    expect(pickVersion(list[1], list, QualityMode.auto), list[1]);
  });

  test('rede fraca desce uma versão de cada vez', () {
    final chosen = list[0];
    var playing = pickVersion(chosen, list, QualityMode.auto);
    final steps = <String>[];
    PlaylistEntry? next;
    while ((next = lowerVersion(playing, chosen, list)) != null) {
      playing = next!;
      steps.add(tierOf(playing.title)!.label);
    }
    expect(steps, ['FHD', 'HD', 'SD']);
  });

  test('HLS pede a melhor variante (ou a mais leve a poupar)', () {
    expect(mpvTuning(vod: false, bufferBytes: 1 << 25)['hls-bitrate'], 'max');
    expect(
      mpvTuning(
        vod: false,
        bufferBytes: 1 << 25,
        hlsBitrate: 'min',
      )['hls-bitrate'],
      'min',
    );
  });

  test('selo mostra a versão que vai tocar', () {
    final names = list.map((e) => e.title);
    final best = bestTiers(names);
    expect(
      playbackTier('PT| Sport TV 1 HD', best, QualityMode.auto),
      VideoTier.uhd,
    );
    expect(
      playbackTier('PT| Sport TV 1 HD', best, QualityMode.chosen),
      VideoTier.hd,
    );
    expect(
      playbackTier('PT| Sport TV 1 4K', best, QualityMode.saver),
      VideoTier.hd,
    );
    expect(
      playbackTier('PT| Sport TV 2 HD', best, QualityMode.auto),
      VideoTier.hd,
    );
    expect(playbackTier('RTC', best, QualityMode.auto), isNull);
  });

  test('PC melhora a imagem; Android não', () {
    expect(sharpenImage(platform: TargetPlatform.windows), isTrue);
    expect(sharpenImage(platform: TargetPlatform.android), isFalse);
    final tuned = mpvTuning(vod: true, bufferBytes: 1 << 25, sharpen: true);
    expect(tuned['scale'], 'spline36');
    expect(tuned['deband'], 'yes');
    expect(
      mpvTuning(vod: true, bufferBytes: 1 << 25).containsKey('scale'),
      isFalse,
    );
  });

  test(
    'baixa latência: acelera até ~3 s de reserva e salta se ficar longe',
    () {
      expect(latencyStep(2.5, 1.05).rate, 1.0);
      expect(latencyStep(8, 1.0).rate, 1.05);
      expect(latencyStep(4, 1.05).rate, 1.05); // ainda a apanhar
      expect(latencyStep(4, 1.0).rate, 1.0);
      expect(latencyStep(20, 1.0).jump, isTrue);
      // Automático: alvo 10 s, acelera 3 % acima de 15 s, salta a 45 s.
      expect(latencyStep(12, 1.0, auto: true).rate, 1.0);
      expect(latencyStep(20, 1.0, auto: true).rate, 1.03);
      expect(latencyStep(20, 1.0, auto: true).jump, isFalse);
      expect(latencyStep(50, 1.0, auto: true).jump, isTrue);
    },
  );

  test('baixa latência só mexe no direto', () {
    final live = mpvTuning(vod: false, bufferBytes: 1 << 25, lowLatency: true);
    expect(live['cache-secs'], '5');
    expect(live['demuxer-lavf-o'], 'live_start_index=-1');
    final vod = mpvTuning(vod: true, bufferBytes: 1 << 25, lowLatency: true);
    expect(vod['cache-secs'], '600');
    expect(vod.containsKey('demuxer-lavf-o'), isFalse);
    expect(mpvTuning(vod: false, bufferBytes: 1 << 25)['cache-secs'], '20');
  });
}
