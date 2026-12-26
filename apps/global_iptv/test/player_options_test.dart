// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/channel_library.dart';
import 'package:global_iptv/core/m3u.dart';
import 'package:global_iptv/tv/player_options.dart';
import 'package:global_iptv/tv/tv_navigation.dart';
import 'package:global_iptv/tv/tv_player_keys.dart';

PlaylistEntry _xt(String id, {String pass = 'p'}) => PlaylistEntry(
  title: 'Canal $id',
  url: Uri.parse('https://tv.example.invalid:8080/live/u/$pass/$id.ts'),
);

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('proporção: nomes desconhecidos voltam a Ajustar', () {
    expect(AspectMode.fromName('fill'), AspectMode.fill);
    expect(AspectMode.fromName(null), AspectMode.fit);
    expect(AspectMode.fromName('xpto'), AspectMode.fit);
    expect(AspectMode.wide.ratio, 16 / 9);
  });

  test('nome das faixas', () {
    expect(trackLabel('Português', 'por', 0), 'Português (por)');
    expect(trackLabel(null, 'eng', 1), 'eng');
    expect(trackLabel('', '', 2), 'Faixa 3');
    expect(trackLabel('ENG', 'eng', 0), 'ENG');
  });

  test(
    'proporção fica guardada por canal (mesma chave dos favoritos)',
    () async {
      final library = ChannelLibrary();
      await library.setAspect(_xt('7'), AspectMode.classic.name);
      await library.setAspect(_xt('8'), AspectMode.fill.name);
      await library.setAspect(_xt('8'), null);

      final reopened = ChannelLibrary();
      await reopened.load();
      // Outra palavra-passe, mesmo canal: continua 4:3.
      expect(reopened.aspectFor(_xt('7', pass: 'nova')), 'classic');
      expect(reopened.aspectFor(_xt('8')), isNull);
    },
  );

  testWidgets('botão Legendas da barra mostra só as legendas', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PlayerOptionsPanel(
            only: OptionsSection.subtitles,
            audio: const ['PT', 'EN'],
            audioSelected: 0,
            onAudio: (_) {},
            subtitles: const ['Português'],
            subtitleSelected: -1,
            onSubtitle: (_) {},
            aspect: AspectMode.fit,
            onAspect: (_) {},
            onClose: () {},
          ),
        ),
      ),
    );
    expect(find.text('Legendas'), findsOneWidget);
    expect(find.text('Português'), findsOneWidget);
    expect(find.text('Áudio'), findsNothing);
    expect(find.text('Proporção'), findsNothing);
  });

  testWidgets('seta direita abre o painel; setas movem o foco; voltar fecha', (
    tester,
  ) async {
    var channelChanges = 0;
    final picked = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => TvNavigation(child: child!),
        home: _Harness(
          onChannelDown: () => channelChanges++,
          onPick: picked.add,
        ),
      ),
    );
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(find.text('Proporção'), findsOneWidget);
    // Foco abre na primeira opção (1.ª faixa de áudio).
    expect(
      FocusManager.instance.primaryFocus?.context
          ?.findAncestorWidgetOfExactType<ListTile>()
          ?.title,
      isA<Text>().having((t) => t.data, 'texto', 'Português'),
    );

    // Com o painel aberto, baixo move o foco e não muda de canal.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(channelChanges, 0);
    expect(picked, ['audio:1']);

    await tester.tap(find.text('4:3'));
    await tester.pumpAndSettle();
    expect(picked.last, 'aspect:classic');

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Proporção'), findsNothing);
    expect(find.byType(_Harness), findsOneWidget);

    // Painel fechado: baixo volta a mudar de canal.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(channelChanges, 1);
  });
}

class _Harness extends StatefulWidget {
  const _Harness({required this.onChannelDown, required this.onPick});
  final VoidCallback onChannelDown;
  final ValueChanged<String> onPick;
  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  bool open = false;
  AspectMode aspect = AspectMode.fit;
  final keys = FocusNode();

  @override
  void dispose() {
    keys.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: TvPlayerKeys(
      focusNode: keys,
      enabled: !open,
      onToggle: () {},
      onChannelDown: widget.onChannelDown,
      onOptions: () => setState(() => open = true),
      child: Stack(
        children: [
          const SizedBox.expand(),
          if (open)
            Positioned.fill(
              child: PlayerOptionsPanel(
                audio: const ['Português', 'English'],
                audioSelected: 0,
                onAudio: (i) => widget.onPick('audio:$i'),
                subtitles: const ['Português'],
                subtitleSelected: -1,
                onSubtitle: (i) => widget.onPick('sub:$i'),
                aspect: aspect,
                onAspect: (m) {
                  widget.onPick('aspect:${m.name}');
                  setState(() => aspect = m);
                },
                isFavorite: false,
                onFavorite: () => widget.onPick('fav'),
                onClose: () {
                  setState(() => open = false);
                  WidgetsBinding.instance.addPostFrameCallback(
                    (_) => keys.requestFocus(),
                  );
                },
              ),
            ),
        ],
      ),
    ),
  );
}
