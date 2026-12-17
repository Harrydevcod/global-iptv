// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/subtitles/subtitle_import.dart';
import 'package:global_iptv/tv/player_options.dart';

Widget _panel({
  required int selected,
  double delay = 0,
  ValueChanged<double>? onDelay,
  VoidCallback? onImport,
}) => MaterialApp(
  home: Scaffold(
    body: PlayerOptionsPanel(
      audio: const [],
      audioSelected: -1,
      onAudio: (_) {},
      subtitles: const ['filme.pt.srt'],
      subtitleSelected: selected,
      onSubtitle: (_) {},
      aspect: AspectMode.fit,
      onAspect: (_) {},
      onClose: () {},
      onImportSubtitle: onImport,
      subtitleDelay: delay,
      onSubtitleDelay: onDelay,
    ),
  ),
);

void main() {
  testWidgets('importar e sincronizar a legenda no painel', (tester) async {
    var imported = 0;
    final delays = <double>[];
    await tester.pumpWidget(
      _panel(selected: -1, onImport: () => imported++, onDelay: delays.add),
    );
    // Sem legenda ativa não há sincronização.
    expect(find.text('Sincronizar legenda'), findsNothing);
    await tester.tap(find.text('Importar ficheiro (.srt, .vtt)'));
    expect(imported, 1);

    await tester.pumpWidget(
      _panel(selected: 0, delay: 0.2, onDelay: delays.add),
    );
    expect(find.text('Mostrada 0,2 s mais tarde'), findsOneWidget);
    await tester.ensureVisible(find.text('+0,1 s'));
    await tester.tap(find.text('+0,1 s'));
    await tester.tap(find.text('−0,5 s'));
    await tester.tap(find.text('Repor'));
    expect(delays, [0.3, -0.3, 0]);
  });

  test('idioma pelo nome do ficheiro', () {
    expect(languageFromName('Filme.2024.pt.srt'), 'pt');
    expect(languageFromName('filme.pt-br.vtt'), 'pt-br');
    expect(languageFromName('filme.srt'), '');
    expect(languageFromName('Filme.1080p.srt'), '');
  });
}
