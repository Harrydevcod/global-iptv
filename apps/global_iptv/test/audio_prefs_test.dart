// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/audio_prefs.dart';
import 'package:global_iptv/tv/sound_settings.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('filtros do mpv', () {
    expect(soundFilter(bass: 0, treble: 0), '');
    final f = soundFilter(bass: 7, treble: 1);
    expect(f, startsWith('lavfi=['));
    expect(f, contains('bass=g=7.0:f=100'));
    expect(f, contains('treble=g=1.0'));
    // Com reforço, o limitador vem sempre no fim.
    expect(
      f,
      endsWith('alimiter=limit=0.97:attack=5:release=50:level=disabled]'),
    );
    final night = soundFilter(bass: 0, treble: 0, night: true, loud: true);
    expect(night, contains('acompressor'));
    expect(night, contains('dynaudnorm'));
    expect(
      soundProperties('')['audio-swresample-o'],
      startsWith('lfe_mix_level=1,'),
    );
  });

  test('predefinições, ajuste à mão e guardar', () async {
    final p = AudioPrefs();
    expect(p.preset, SoundPreset.enhanced);
    expect(p.bass, 4);
    p.choose(SoundPreset.bassMax);
    expect(p.bass, 11);
    p.set(bass: 30); // limita
    expect(p.bass, 12);
    expect(p.preset, SoundPreset.custom);
    p.choose(SoundPreset.night);
    expect(p.night, isTrue);
    p.set(treble: -2);
    await Future<void>.delayed(Duration.zero);

    final again = AudioPrefs();
    await again.load();
    expect(again.preset, SoundPreset.custom);
    expect(again.treble, -2);
    expect(again.night, isTrue);
    expect(again.filter, contains('acompressor'));
  });

  testWidgets('painel do som', (tester) async {
    final p = AudioPrefs();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: SoundPanel(prefs: p)),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('som-bass')));
    await tester.pump();
    expect(p.preset, SoundPreset.bass);
    expect(p.bass, 7);
    await tester.tap(find.byKey(const Key('som-noite')));
    await tester.pump();
    expect(p.night, isTrue);
    expect(find.byKey(const ValueKey('som-custom')), findsOneWidget);
  });

  test('equalizador da música', () async {
    final p = AudioPrefs();
    expect(p.musicFilter, isNot(contains('equalizer')));
    p.chooseEq(MusicEq.rock);
    expect(p.bands, MusicEq.rock.gains);
    expect(p.musicFilter, contains('equalizer=f=400:t=o:w=1:g=-2.0'));
    // O equalizador só vai para o leitor de música.
    expect(p.filter, isNot(contains('equalizer')));
    p.setBand(3, 20);
    expect(p.bands[3], 12);
    expect(p.musicEq, MusicEq.custom);
    p.setMusic(normalize: false, exclusive: true);
    await Future<void>.delayed(Duration.zero);
    final again = AudioPrefs();
    await again.load();
    expect(again.musicEq, MusicEq.custom);
    expect(again.bands[3], 12);
    expect(again.normalize, isFalse);
    expect(again.exclusive, isTrue);

    final props = soundProperties('', music: true, normalize: true);
    expect(props['replaygain'], 'album');
    expect(props['audio-exclusive'], 'no');
    expect(soundProperties('').containsKey('replaygain'), isFalse);
    expect(eqBandLabel(2400), '2,4 kHz');
    expect(eqBandLabel(60), '60 Hz');
  });

  testWidgets('painel do equalizador', (tester) async {
    final p = AudioPrefs();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: MusicSoundPanel(prefs: p, windows: true),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('eq-hipHop')));
    await tester.pump();
    expect(p.musicEq, MusicEq.hipHop);
    expect(find.byKey(const Key('som-exclusivo')), findsOneWidget);
    await tester.tap(find.byKey(const Key('som-normalizar')));
    await tester.pump();
    expect(p.normalize, isFalse);
  });
}
