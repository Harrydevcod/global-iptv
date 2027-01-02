// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/tv/player_options.dart';
import 'package:global_iptv/tv/player_stats.dart';

void main() {
  test('linhas legíveis a partir das propriedades do mpv', () {
    final lines = Map.fromEntries(
      statsLines({
        'video-codec': 'h264 (H.264 / AVC)',
        'width': '1920',
        'height': '1080',
        'estimated-vf-fps': '25.000',
        'video-bitrate': '6500000',
        'audio-codec-name': 'aac',
        'hwdec-current': 'd3d11va',
        'frame-drop-count': '2',
        'decoder-frame-drop-count': '1',
        'demuxer-cache-duration': '12.34',
        'cache-speed': '1250000',
      }, firstFrame: const Duration(milliseconds: 850)).map(
        (l) => MapEntry(l.$1, l.$2),
      ),
    );
    expect(lines['Resolução'], '1920×1080');
    expect(lines['Vídeo'], 'h264   25 fps');
    expect(lines['Descodificação'], 'por hardware (d3d11va)');
    expect(lines['Débito do vídeo'], '6.5 Mbit/s');
    expect(lines['A receber'], '10.0 Mbit/s');
    expect(lines['Reserva'], '12.3 s de vídeo');
    expect(lines['Imagens perdidas'], '3 (descodificador 1, ecrã 2)');
    expect(lines['1.ª imagem'], '850 ms');
  });

  test('sem propriedades mostra só o essencial', () {
    final lines = statsLines(const {});
    expect(lines.map((l) => l.$1), ['Descodificação', 'Imagens perdidas']);
    expect(lines.first.$2, 'por software (CPU)');
  });

  testWidgets('caixa de estatísticas mostra e fecha', (tester) async {
    var closed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PlayerStatsOverlay(
            read: () async => {'width': '1280', 'height': '720'},
            firstFrame: const Duration(seconds: 2),
            onClose: () => closed = true,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Resolução: 1280×720'), findsOneWidget);
    expect(find.text('1.ª imagem: 2.0 s'), findsOneWidget);
    await tester.tap(find.byTooltip('Fechar estatísticas'));
    expect(closed, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('opção Estatísticas no painel do leitor', (tester) async {
    var opened = false;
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
            aspect: AspectMode.fit,
            onAspect: (_) {},
            onClose: () {},
            onStats: () => opened = true,
          ),
        ),
      ),
    );
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('opcao-estatisticas')),
      200,
    );
    await tester.tap(find.byKey(const ValueKey('opcao-estatisticas')));
    expect(opened, isTrue);
  });

  test('imagens perdidas por minuto só depois de 20 s', () {
    expect(dropRateText(3, const Duration(seconds: 10)), isNull);
    expect(dropRateText(0, const Duration(minutes: 1)), '0.0 por minuto (bom)');
    expect(
      dropRateText(30, const Duration(minutes: 2)),
      '15.0 por minuto (a perder imagens)',
    );
  });

  test('débito irreal e leitor vindo da pré-visualização', () {
    final lines = Map.fromEntries(
      statsLines(const {
        'video-bitrate': '100000',
      }, fromPreview: true).map((l) => MapEntry(l.$1, l.$2)),
    );
    expect(lines.containsKey('Débito do vídeo'), isFalse);
    expect(lines['1.ª imagem'], 'já vinha a tocar da pré-visualização');
  });

  testWidgets('botão troca para CPU e volta', (tester) async {
    final calls = <bool>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PlayerStatsOverlay(
            read: () async => const {},
            onSwitchDecoder: calls.add,
            onClose: () {},
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Testar descodificação por CPU'));
    await tester.pump();
    expect(find.text('Voltar à placa gráfica'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('trocar-descodificacao')));
    await tester.pump();
    expect(calls, [true, false]);
    await tester.pumpWidget(const SizedBox());
  });
}
