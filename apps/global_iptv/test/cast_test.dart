import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/cast/cast_dialog.dart';
import 'package:global_iptv/cast/cast_target.dart';
import 'package:global_iptv/cast/chromecast.dart';
import 'package:global_iptv/cast/dlna.dart';
import 'package:global_iptv/cast/dlna_relay.dart';

const description = '''<?xml version="1.0"?>
<root xmlns="urn:schemas-upnp-org:device-1-0">
  <device>
    <deviceType>urn:schemas-upnp-org:device:MediaRenderer:1</deviceType>
    <friendlyName>[TV] Samsung Sala</friendlyName>
    <serviceList>
      <service>
        <serviceType>urn:schemas-upnp-org:service:RenderingControl:1</serviceType>
        <controlURL>/rc</controlURL>
      </service>
      <service>
        <serviceType>urn:schemas-upnp-org:service:AVTransport:1</serviceType>
        <controlURL>/upnp/control/AVTransport1</controlURL>
      </service>
    </serviceList>
  </device>
</root>''';

class FakeTarget extends CastTarget {
  FakeTarget(String name) : super(name: name);
  @override
  String get kind => 'DLNA';
  @override
  String get id => name;
  @override
  Future<void> play(Uri media, {String title = '', bool live = false}) async {}
  @override
  Future<void> stop() async {}
}

void main() {
  test('resposta SSDP dá o endereço da descrição', () {
    const reply =
        'HTTP/1.1 200 OK\r\nCACHE-CONTROL: max-age=1800\r\n'
        'Location: http://192.168.1.40:9197/dmr\r\nST: x\r\n\r\n';
    expect(ssdpLocation(reply), Uri.parse('http://192.168.1.40:9197/dmr'));
    expect(ssdpLocation('HTTP/1.1 200 OK\r\n\r\n'), isNull);
    expect(ssdpSearch(), contains('MediaRenderer:1'));
  });

  test('descrição da TV: nome e endereço de controlo', () {
    final tv = parseRendererDescription(
      description,
      Uri.parse('http://192.168.1.40:9197/dmr'),
    )!;
    expect(tv.name, '[TV] Samsung Sala');
    expect(
      tv.control,
      Uri.parse('http://192.168.1.40:9197/upnp/control/AVTransport1'),
    );
    expect(parseRendererDescription('<lixo', Uri.parse('http://x/')), isNull);
  });

  test('metadados e tipo do vídeo', () {
    final media = Uri.parse('http://srv:8080/live/u/p/12.ts');
    expect(mimeFor(media), 'video/mp2t');
    expect(mimeFor(Uri.parse('http://s/movie/u/p/1.mp4')), 'video/mp4');
    final didl = didlFor(media, 'Sport & TV');
    expect(didl, contains('Sport &amp; TV'));
    expect(didl, contains('http-get:*:video/mp2t:DLNA.ORG_OP=00'));
    final soap = soapEnvelope(
      'urn:schemas-upnp-org:service:AVTransport:1',
      'SetAVTransportURI',
      {'CurrentURIMetaData': didl},
    );
    // O DIDL vai escapado dentro do SOAP.
    expect(soap, contains('&lt;DIDL-Lite'));
  });

  test('envia para a TV DLNA: Stop, SetAVTransportURI e Play', () async {
    HttpOverrides.global = null;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final actions = <String>[];
    String? sentUri;
    server.listen((request) async {
      final body = await utf8.decoder.bind(request).join();
      actions.add(request.headers.value('SOAPACTION')!.split('#').last);
      if (body.contains('<CurrentURI>')) {
        sentUri = RegExp(
          r'<CurrentURI>(.*?)</CurrentURI>',
        ).firstMatch(body)![1];
      }
      request.response.statusCode = 200;
      await request.response.close();
    });
    // Fornecedor falso: redireciona (como muitos Xtream) e envia o vídeo.
    final source = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    source.listen((request) async {
      if (request.uri.path.startsWith('/live/')) {
        await request.response.redirect(Uri.parse('/stream/1.ts'));
        return;
      }
      request.response.headers.contentType = ContentType.binary;
      request.response.add(List.filled(1000, 7));
      await request.response.close();
    });
    final tv = DlnaRenderer(
      name: 'TV',
      control: Uri.parse('http://127.0.0.1:${server.port}/ctl'),
    );
    await tv.play(
      Uri.parse('http://127.0.0.1:${source.port}/live/u/p/1.ts'),
      title: 'RTC',
    );
    expect(actions, ['Stop"', 'SetAVTransportURI"', 'Play"']);
    // A TV recebe o endereço da app (sem credenciais), não o do fornecedor.
    final relayed = Uri.parse(sentUri!);
    expect(relayed.path, startsWith('/m/'));
    expect(relayed.path, endsWith('.ts'));
    expect(sentUri, isNot(contains('/u/p/')));
    final client = HttpClient();
    final head = await (await client.headUrl(relayed)).close();
    expect(head.headers.contentType?.mimeType, 'video/mp2t');
    expect(head.headers.value('transferMode.dlna.org'), 'Streaming');
    await head.drain<void>();
    final reply = await (await client.getUrl(relayed)).close();
    final bytes = await reply.fold<int>(0, (n, chunk) => n + chunk.length);
    expect(bytes, 1000);
    // Endereço desconhecido: 404.
    final missing = await (await client.getUrl(
      relayed.replace(path: '/m/nada.ts'),
    )).close();
    expect(missing.statusCode, 404);
    await missing.drain<void>();
    client.close(force: true);
    await tv.stop();
    await source.close(force: true);
    await server.close(force: true);
  });

  test(
    'Samsung recusa o 1.º formato: tenta o seguinte e no fim o HLS',
    () async {
      HttpOverrides.global = null;
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final uris = <String>[];
      server.listen((request) async {
        final body = await utf8.decoder.bind(request).join();
        final action = request.headers.value('SOAPACTION')!;
        if (action.contains('SetAVTransportURI')) {
          final uri = RegExp(
            r'<CurrentURI>(.*?)</CurrentURI>',
          ).firstMatch(body)![1]!;
          uris.add(uri);
          // Só aceita a versão .m3u8 (como algumas Samsung no direto).
          if (!uri.endsWith('.m3u8')) {
            request.response.statusCode = 500;
            request.response.write(
              '<s:Envelope><s:Body><s:Fault><detail><UPnPError>'
              '<errorCode>714</errorCode></UPnPError></detail></s:Fault>'
              '</s:Body></s:Envelope>',
            );
          }
        }
        await request.response.close();
      });
      final tv = DlnaRenderer(
        name: 'TV',
        control: Uri.parse('http://127.0.0.1:${server.port}/ctl'),
        useRelay: false,
      );
      await tv.play(Uri.parse('http://srv/live/u/p/1.ts'), live: true);
      expect(uris.last, 'http://srv/live/u/p/1.m3u8');
      expect(uris.length, 4);
      await server.close(force: true);
    },
  );

  test('erro da TV diz o código UPnP mas não o endereço', () async {
    HttpOverrides.global = null;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((r) async {
      await r.drain<void>();
      r.response.statusCode = 500;
      r.response.write('<errorCode>716</errorCode>');
      await r.response.close();
    });
    final tv = DlnaRenderer(
      name: 'TV',
      control: Uri.parse('http://127.0.0.1:${server.port}/ctl'),
    );
    await expectLater(
      tv.play(Uri.parse('http://srv/movie/utilizador/segredo/1.mkv')),
      throwsA(
        isA<CastException>()
            .having((e) => e.message, 'message', contains('716'))
            .having((e) => e.message, 'message', isNot(contains('segredo'))),
      ),
    );
    await server.close(force: true);
  });

  test('erro da TV não mostra o endereço (tem credenciais)', () async {
    HttpOverrides.global = null;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((r) async {
      await r.drain<void>();
      r.response.statusCode = 500;
      await r.response.close();
    });
    final tv = DlnaRenderer(
      name: 'TV',
      control: Uri.parse('http://127.0.0.1:${server.port}/ctl'),
    );
    await expectLater(
      tv.play(Uri.parse('http://srv/live/utilizador/segredo/1.ts')),
      throwsA(
        isA<CastException>().having(
          (e) => e.message,
          'message',
          isNot(contains('segredo')),
        ),
      ),
    );
    await server.close(force: true);
  });

  test('Chromecast: direto .ts passa a .m3u8; mensagem Cast ida e volta', () {
    expect(
      castableUrl(Uri.parse('http://s:8080/live/u/p/7.ts')).toString(),
      'http://s:8080/live/u/p/7.m3u8',
    );
    expect(
      castableUrl(Uri.parse('http://s/movie/u/p/7.mp4')).path,
      '/movie/u/p/7.mp4',
    );
    final bytes = encodeCastMessage(
      source: 'sender-0',
      destination: 'receiver-0',
      namespace: 'urn:x-cast:com.google.cast.receiver',
      payload: '{"type":"LAUNCH","appId":"CC1AD845"}',
    );
    final len = ByteData.sublistView(bytes, 0, 4).getUint32(0);
    expect(len, bytes.length - 4);
    final msg = decodeCastMessage(Uint8List.sublistView(bytes, 4))!;
    expect(msg.namespace, 'urn:x-cast:com.google.cast.receiver');
    expect(jsonDecode(msg.payload)['appId'], 'CC1AD845');
  });

  testWidgets('lista as TVs encontradas e devolve a escolhida', (tester) async {
    final found = StreamController<CastTarget>();
    CastTarget? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => picked = await pickCastTarget(
              context,
              discover: () => found.stream,
            ),
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pump();
    expect(find.byKey(const ValueKey('tv-a-procurar')), findsOneWidget);
    found.add(FakeTarget('Samsung Sala'));
    await tester.pump();
    expect(find.text('Samsung Sala'), findsOneWidget);
    expect(find.byKey(const ValueKey('espelhar-ecra')), findsOneWidget);
    await found.close();
    await tester.pump();
    expect(find.byKey(const ValueKey('tv-a-procurar')), findsNothing);
    await tester.tap(find.text('Samsung Sala'));
    await tester.pumpAndSettle();
    expect(picked?.name, 'Samsung Sala');
  });

  testWidgets('sem TVs: explica o que fazer', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () =>
                pickCastTarget(context, discover: () => const Stream.empty()),
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tv-nenhuma')), findsOneWidget);
    expect(find.byKey(const ValueKey('tv-procurar')), findsOneWidget);
  });

  test('Samsung: escolhe o tipo que a TV anuncia em GetProtocolInfo', () {
    const body =
        '<s:Envelope><s:Body><u:GetProtocolInfoResponse>'
        '<Source></Source><Sink>http-get:*:video/mpeg:*,'
        'http-get:*:video/vnd.dlna.mpeg-tts:DLNA.ORG_PN=MPEG_TS_HD_NA,'
        'http-get:*:video/x-mkv:*,http-get:*:video/mp4:*</Sink>'
        '</u:GetProtocolInfoResponse></s:Body></s:Envelope>';
    final accepted = parseSinkMimes(body);
    expect(accepted, contains('video/mpeg'));
    expect(accepted, isNot(contains('video/mp2t')));
    expect(
      mimeFor(Uri.parse('http://x:8080/live/1.ts'), accepted: accepted),
      'video/mpeg',
    );
    expect(
      mimeFor(Uri.parse('http://x:8080/movie/1.mkv'), accepted: accepted),
      'video/x-mkv',
    );
    // Sem informação da TV fica o tipo mais comum.
    expect(mimeFor(Uri.parse('http://x:8080/live/1.ts')), 'video/mp2t');
    expect(parseSinkMimes('<x/>'), isEmpty);
  });

  test('IP do PC na rede da TV (não a VPN nem o IP da TV)', () {
    final mine = [
      InternetAddress('100.101.5.7'), // Tailscale
      InternetAddress('26.10.0.3'), // Radmin VPN
      InternetAddress('192.168.2.250'), // Wi-Fi
    ];
    expect(
      pickLocalAddress(mine, InternetAddress('192.168.2.189'))?.address,
      '192.168.2.250',
    );
    expect(pickLocalAddress([], InternetAddress('192.168.2.189')), isNull);
  });
}
