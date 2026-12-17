// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/m3u.dart';
import 'package:global_iptv/core/xtream.dart';
import 'package:global_iptv/tv/live_playback.dart';
import 'package:global_iptv/tv/tv_player_keys.dart';
import 'package:global_iptv/xtream_screen.dart';

class _LiveClient extends XtreamClient {
  _LiveClient()
    : super(
        server: 'https://example.invalid',
        username: 'user',
        password: 'pass',
      );

  @override
  Future<void> authenticate() async {}

  @override
  Future<List<XtreamCategory>> categories(XtreamKind kind) async => [];

  @override
  Future<List<XtreamItem>> load(XtreamKind kind, {String? categoryId}) async =>
      [
        XtreamItem(id: '10', name: 'RTC', kind: kind),
        XtreamItem(id: '11', name: 'TCV', kind: kind),
        XtreamItem(id: '12', name: 'Record', kind: kind),
      ];
}

void main() {
  test('vigia de bloqueio e religação de filmes', () {
    expect(stallLimit(live: true), const Duration(seconds: 12));
    expect(stallLimit(live: false), const Duration(seconds: 25));
    expect(vodReconnect.delayFor(1), const Duration(seconds: 2));
    expect(vodReconnect.delayFor(3), const Duration(seconds: 8));
    expect(vodReconnect.delayFor(4), isNull);
  });
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('religação espera 2, 4, 8, 16, 16 segundos e desiste', () {
    const policy = ReconnectPolicy();
    expect(
      [for (var i = 1; i <= 5; i++) policy.delayFor(i)!.inSeconds],
      [2, 4, 8, 16, 16],
    );
    expect(policy.delayFor(6), isNull);
    expect(policy.delayFor(0), isNull);
  });

  test('troca de canal dá a volta à lista', () {
    expect(wrapChannel(0, -1, 3), 2);
    expect(wrapChannel(2, 1, 3), 0);
    expect(wrapChannel(1, 1, 3), 2);
    expect(wrapChannel(0, 1, 0), 0);
  });

  testWidgets('cima/baixo e CH+/CH− mudam de canal no leitor', (tester) async {
    var up = 0, down = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: TvPlayerKeys(
          onToggle: () {},
          onChannelUp: () => up++,
          onChannelDown: () => down++,
          child: const SizedBox.expand(),
        ),
      ),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.sendKeyEvent(LogicalKeyboardKey.channelUp);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    expect(up, 2);
    expect(down, 1);
  });

  testWidgets('TV em direto Xtream abre o leitor com a lista de canais', (
    tester,
  ) async {
    List<PlaylistEntry>? channels;
    int? start;
    await tester.pumpWidget(
      MaterialApp(
        home: XtreamScreen(
          onPlay: (_, _, _) => fail('devia usar a lista de canais'),
          onPlayLive: (_, list, index, _) {
            channels = list;
            start = index;
          },
          clientFactory: (_, _, _) => _LiveClient(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField).at(1),
      'https://example.invalid',
    );
    await tester.enterText(find.byType(TextField).at(2), 'user');
    await tester.enterText(find.byType(TextField).at(3), 'pass');
    await tester.ensureVisible(find.text('Ligar'));
    await tester.tap(find.text('Ligar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('TV em direto'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('TCV'));
    await tester.pumpAndSettle();
    expect(channels?.map((c) => c.title), ['RTC', 'TCV', 'Record']);
    expect(start, 1);
    expect(channels![1].url.path, '/live/user/pass/11.ts');
    expect(channels![1].epgId, '11');
  });
}
