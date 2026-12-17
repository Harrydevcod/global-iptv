// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/player_factory.dart';

void main() {
  final movie = Uri.parse('http://exemplo.test/movie/u/p/1.mkv');
  final other = Uri.parse('http://exemplo.test/movie/u/p/2.mkv');

  test('filmes leem muito mais à frente do que canais em direto', () {
    final vod = bufferBytesFor(vod: true, platform: TargetPlatform.windows);
    final tv = bufferBytesFor(vod: true, platform: TargetPlatform.android);
    final live = bufferBytesFor(vod: false, platform: TargetPlatform.windows);
    expect(vod, 256 * 1024 * 1024);
    expect(tv, 96 * 1024 * 1024);
    expect(live, lessThan(tv));

    final tuning = mpvTuning(vod: true, bufferBytes: vod);
    expect(tuning['demuxer-max-bytes'], '256MiB');
    expect(tuning['demuxer-readahead-secs'], '600');
    expect(tuning['cache-pause-wait'], '3');
    expect(tuning['stream-lavf-o'], contains('reconnect=1'));
    expect(mpvTuning(vod: false, bufferBytes: live)['cache-secs'], '20');
  });

  group('passagem da pré-visualização para o ecrã inteiro', () {
    test('só entrega quando se pediu para maximizar esse vídeo', () {
      final released = <String>[];
      final handoff = PlayerHandoff<String>(release: released.add);
      expect(handoff.wants(movie), isFalse);

      handoff.request(movie);
      expect(handoff.wants(movie), isTrue);
      expect(handoff.wants(other), isFalse);

      handoff.offer(movie, 'leitor');
      expect(handoff.take(other), isNull);
      expect(handoff.take(movie), 'leitor');
      // Levado: já não fica nada para fechar.
      expect(handoff.take(movie), isNull);
      expect(released, isEmpty);
    });

    test('ao voltar do ecrã inteiro a lista é avisada do vídeo', () {
      final handoff = PlayerHandoff<String>(release: (_) {});
      Uri? announced;
      handoff.onOffered = (url) {
        announced = url;
        // A lista reabre a pré-visualização, que leva o leitor.
        expect(handoff.take(url), 'leitor');
      };
      handoff.offer(other, 'leitor');
      expect(announced, other);
      expect(handoff.take(other), isNull);
    });

    testWidgets('se ninguém levar o leitor, é fechado', (tester) async {
      final released = <String>[];
      final handoff = PlayerHandoff<String>(
        release: released.add,
        timeout: const Duration(seconds: 2),
      );
      handoff
        ..request(movie)
        ..offer(movie, 'leitor');
      await tester.pump(const Duration(seconds: 3));
      expect(released, ['leitor']);
      expect(handoff.take(movie), isNull);
    });
  });
}
