import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/channel_library.dart';
import 'package:global_iptv/core/m3u.dart';
import 'package:global_iptv/core/xmltv.dart';
import 'package:global_iptv/core/xtream.dart';
import 'package:global_iptv/tv/epg_grid.dart';
import 'package:global_iptv/tv/guide_repository.dart';
import 'package:global_iptv/tv/tv_navigation.dart';

const _xml = '''<?xml version="1.0" encoding="UTF-8"?>
<tv>
<programme start="20261217200000 +0000" stop="20261217210000 +0000" channel="rtc.cv">
  <title lang="pt">Jornal da Noite</title><desc>Notícias &amp; desporto</desc>
</programme>
<programme start="20261217220000 +0100" stop="20261217230000 +0100" channel="rtc.cv">
  <title><![CDATA[Futebol: Mindelense x Académica]]></title>
</programme>
<programme start="20261217200000 +0000" stop="20261217203000 +0000" channel="outro">
  <title>Fora da lista</title>
</programme>
<programme start="20261216100000 +0000" stop="20261216110000 +0000" channel="rtc.cv">
  <title>Ontem</title>
</programme>
</tv>''';

/// Guia à volta da hora atual (o teste da cache usa o relógio real).
String _xmlAroundNow() {
  String at(Duration d) {
    final t = DateTime.now().toUtc().add(d);
    String two(int v) => v.toString().padLeft(2, '0');
    return '${t.year}${two(t.month)}${two(t.day)}${two(t.hour)}'
        '${two(t.minute)}00 +0000';
  }

  return '<?xml version="1.0" encoding="UTF-8"?><tv>'
      '<programme start="${at(Duration.zero)}" stop="${at(const Duration(hours: 1))}" channel="rtc.cv"><title>A</title></programme>'
      '<programme start="${at(const Duration(hours: 1))}" stop="${at(const Duration(hours: 2))}" channel="rtc.cv"><title>B</title></programme>'
      '</tv>';
}

class _Client extends XtreamClient {
  _Client({this.aroundNow = false})
    : super(
        server: 'http://tv.example.invalid:8080',
        username: 'u',
        password: 'p',
      );
  final bool aroundNow;
  int downloads = 0;
  @override
  Future<String> xmltv() async {
    downloads++;
    return aroundNow ? _xmlAroundNow() : _xml;
  }
}

final _now = DateTime.utc(2026, 12, 17, 20, 10);

Future<XmltvGuide> _syncParse(
  String xml,
  Set<String> ch,
  DateTime f,
  DateTime u,
) async => parseXmltv(xml, channels: ch, from: f, until: u);

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('XMLTV: fusos, CDATA, entidades, filtro de canais e janela', () {
    expect(
      parseXmltvTime('20261217220000 +0100'),
      DateTime.utc(2026, 12, 17, 21),
    );
    expect(parseXmltvTime('20261217220000'), DateTime.utc(2026, 12, 17, 22));
    final guide = parseXmltv(
      _xml,
      channels: {'rtc.cv'},
      from: _now.subtract(const Duration(hours: 2)),
    );
    expect(guide.keys, ['rtc.cv']);
    final list = guide['rtc.cv']!;
    expect(list.map((p) => p.title), [
      'Jornal da Noite',
      'Futebol: Mindelense x Académica',
    ]);
    expect(list.first.description, 'Notícias & desporto');
    expect(list.last.start, DateTime.utc(2026, 12, 17, 21));
    expect(shiftPrograms(list, 60).first.start, DateTime.utc(2026, 12, 17, 21));
  });

  test('cache em disco de 12 h por conta', () async {
    final dir = await Directory.systemTemp.createTemp('epg_test');
    addTearDown(() => dir.delete(recursive: true));
    // Relógio real: a idade da cache vem da data do ficheiro.
    var now = DateTime.now();
    final repo = GuideRepository(
      cacheDir: dir,
      clock: () => now,
      parse: _syncParse,
    );
    final client = _Client(aroundNow: true);
    expect((await repo.load(client, {'rtc.cv'}))['rtc.cv'], hasLength(2));
    await repo.load(client, {'rtc.cv'});
    expect(client.downloads, 1);
    expect(repo.cacheFile(client).path, isNot(contains('p@')));
    now = DateTime.now().add(const Duration(hours: 13));
    await repo.load(client, {'rtc.cv'});
    expect(client.downloads, 2);
    await repo.load(client, {'rtc.cv'}, refresh: true);
    expect(client.downloads, 3);
  });

  testWidgets('a grelha abre com o foco no canal atual, no programa a dar', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    PlaylistEntry ch(String id, String name) => PlaylistEntry(
      title: name,
      url: Uri.parse('http://tv.example.invalid:8080/live/u/p/$id.ts'),
      epgId: id,
    );
    final list = [ch('1', 'Sem guia'), ch('7', 'RTC'), ch('8', 'Outro')];
    final context = GuideContext(
      xmltvIds: {channelKey(list[1]): 'rtc.cv', channelKey(list[2]): 'outro'},
      load: ({bool refresh = false}) async => parseXmltv(_xml),
    );
    final (channels, positions) = context.channelsFor(list);
    expect(positions, [1, 2]);
    int? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: EpgGridScreen(
          channels: channels,
          library: ChannelLibrary(),
          clock: () => _now,
          initialIndex: 0,
          load: context.load,
          onPlay: (_, row) => picked = positions[row],
        ),
      ),
    );
    await tester.pumpAndSettle();
    final focused = FocusManager.instance.primaryFocus!.context!;
    expect(
      find.descendant(
        of: find.byWidget(focused.widget),
        matching: find.text('Jornal da Noite'),
      ),
      findsOneWidget,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ver agora'));
    await tester.pumpAndSettle();
    expect(picked, 1);
  });

  testWidgets('grelha: programas, avançar com a direita e acertar o fuso', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final library = ChannelLibrary();
    final channel = PlaylistEntry(
      title: 'RTC',
      url: Uri.parse('http://tv.example.invalid:8080/live/u/p/7.ts'),
      epgId: '7',
    );
    final played = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => TvNavigation(child: child!),
        home: EpgGridScreen(
          channels: [GuideChannel(channel, 'rtc.cv')],
          library: library,
          clock: () => _now,
          load: ({bool refresh = false}) async =>
              parseXmltv(_xml, channels: {'rtc.cv'}),
          onPlay: (_, i) => played.add(i),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Jornal da Noite'), findsOneWidget);
    expect(find.textContaining('Futebol'), findsOneWidget);

    // Foco no 1.º programa; direita vai ao 2.º e, no último, avança 1 h.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(find.text('Jornal da Noite'), findsNothing);

    // Detalhes do programa: acertar o guia +1 h fica guardado por canal.
    await tester.tap(find.textContaining('Futebol'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guia +1 h'));
    await tester.pumpAndSettle();
    expect(library.epgShiftFor(channel), 60);
  });
}
