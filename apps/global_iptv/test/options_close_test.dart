// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/tv/player_options.dart';

void main() {
  testWidgets('clicar fora do painel de opções fecha-o', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var closed = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PlayerOptionsPanel(
            audio: const [],
            audioSelected: -1,
            onAudio: (_) {},
            subtitles: const [],
            subtitleSelected: -1,
            onSubtitle: (_) {},
            aspect: AspectMode.values.first,
            onAspect: (_) {},
            onClose: () => closed++,
          ),
        ),
      ),
    );
    // Dentro do painel não fecha.
    await tester.tapAt(const Offset(1200, 300));
    expect(closed, 0);
    // Fora (lado esquerdo, sobre o vídeo) fecha.
    await tester.tapAt(const Offset(200, 300));
    expect(closed, 1);
  });
}
