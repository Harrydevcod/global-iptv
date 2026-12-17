// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/pip.dart';
import 'package:global_iptv/tv/player_options.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('global_iptv/pip_test');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];

  setUp(calls.clear);
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  void mockNative({required bool supported}) {
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return switch (call.method) {
        'isSupported' => supported,
        'enter' => true,
        _ => null,
      };
    });
  }

  test('fora do Android não chama o lado nativo', () async {
    mockNative(supported: true);
    final pip = PictureInPicture(channel: channel, android: false);
    expect(await pip.isSupported(), isFalse);
    await pip.setAutoEnter(true);
    expect(await pip.enter(), isFalse);
    expect(calls, isEmpty);
  });

  test('aparelho sem PiP: só pergunta uma vez e não liga nada', () async {
    mockNative(supported: false);
    final pip = PictureInPicture(channel: channel, android: true);
    await pip.setAutoEnter(true);
    expect(await pip.enter(), isFalse);
    expect(calls.map((c) => c.method), ['isSupported']);
  });

  test('com PiP envia a proporção do vídeo e entra', () async {
    mockNative(supported: true);
    final pip = PictureInPicture(channel: channel, android: true);
    await pip.setAutoEnter(true, width: 1920, height: 800);
    expect(await pip.enter(), isTrue);
    final auto = calls.firstWhere((c) => c.method == 'setAutoEnter');
    expect(auto.arguments, {'enabled': true, 'width': 1920, 'height': 800});
  });

  test('o Android avisa quando entra e sai da janela pequena', () async {
    mockNative(supported: true);
    final pip = PictureInPicture(channel: channel, android: true);
    Future<void> send(bool value) => messenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(MethodCall('changed', value)),
      (_) {},
    );
    await send(true);
    expect(pip.inPip.value, isTrue);
    await send(false);
    expect(pip.inPip.value, isFalse);
  });

  Widget panel({VoidCallback? onPip}) => MaterialApp(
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
        onClose: () {},
        onPictureInPicture: onPip,
      ),
    ),
  );

  testWidgets('opção "Imagem sobre imagem" só aparece quando há PiP', (
    tester,
  ) async {
    await tester.pumpWidget(panel());
    expect(find.text('Imagem sobre imagem'), findsNothing);

    var entered = false;
    await tester.pumpWidget(panel(onPip: () => entered = true));
    await tester.scrollUntilVisible(find.text('Imagem sobre imagem'), 100);
    await tester.tap(find.text('Imagem sobre imagem'));
    expect(entered, isTrue);
  });
}
