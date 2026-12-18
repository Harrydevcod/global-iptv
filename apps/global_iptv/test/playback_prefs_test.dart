import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/m3u.dart';
import 'package:global_iptv/core/playback_prefs.dart';

void main() {
  final movie = PlaylistEntry(
    title: 'Filme',
    url: Uri.parse('http://srv:8080/movie/ana/segredo/77.mkv'),
  );

  test('reconhece a faixa pelo idioma e nome, não pela posição', () {
    const tracks = [('eng', 'English'), ('por', 'Português'), ('por', 'AD')];
    expect(
      matchTrack(tracks, const TrackChoice(language: 'por', title: 'AD')),
      2,
    );
    // Mesmo idioma com outro nome: usa o idioma.
    expect(
      matchTrack(tracks, const TrackChoice(language: 'POR', title: 'x')),
      1,
    );
    expect(matchTrack(tracks, const TrackChoice(language: 'fra')), isNull);
    // Faixas sem idioma nem nome: só a posição.
    expect(
      matchTrack(const [
        (null, null),
        (null, null),
      ], const TrackChoice(index: 1)),
      1,
    );
  });

  test('guarda por título, sem palavra-passe, e lembra o idioma', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final dir = await Directory.systemTemp.createTemp('gi_prefs');
    addTearDown(() => dir.delete(recursive: true));
    final prefs = PlaybackPrefs(subtitlesDir: dir);
    await prefs.setAudio(
      movie,
      const TrackChoice(language: 'por', title: 'Português', index: 1),
      live: false,
    );
    await prefs.setSubDelay(movie, 1.5, live: false);
    await prefs.setExternal(
      movie,
      '1\n00:00:01,000 --> 00:00:02,000\nOlá\n',
      'filme.pt.srt',
      live: false,
    );
    await prefs.setVolume(140);

    // Outra sessão lê o mesmo.
    final again = PlaybackPrefs(subtitlesDir: dir);
    await again.load();
    final saved = again.forTitle(movie, live: false)!;
    expect(saved.audio?.language, 'por');
    expect(saved.subDelay, 1.5);
    expect(saved.externalLabel, 'filme.pt.srt');
    expect(await again.externalText(saved), contains('Olá'));
    expect(again.audioLanguage, 'por');
    expect(again.volume, 100);
    expect(
      PlaybackPrefs.keyFor(movie, live: false),
      isNot(contains('segredo')),
    );

    // Escolher legenda interna (ou desligar) esquece a externa.
    await again.setSubtitle(movie, null, live: false);
    final off = again.forTitle(movie, live: false)!;
    expect(off.subtitlesOff, isTrue);
    expect(off.externalFile, isNull);
    expect(again.subtitlesOffByDefault, isTrue);

    await again.clearAll();
    expect(again.forTitle(movie, live: false), isNull);
  });
}
