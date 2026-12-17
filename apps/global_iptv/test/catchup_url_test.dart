import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/catchup.dart';
import 'package:global_iptv/core/epg.dart';
import 'package:global_iptv/core/xtream.dart';

// Ficheiro à parte: com testWidgets no mesmo ficheiro o HttpClient real
// fica bloqueado pelo ambiente de testes.
void main() {
  final now = DateTime.utc(2026, 12, 17, 20, 50);
  EpgProgram p(DateTime start, DateTime end) =>
      EpgProgram(title: 'P', start: start, end: end);

  test('URL de timeshift do Xtream com a hora do servidor', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    var calls = 0;
    server.listen((request) async {
      calls++;
      request.response.write(
        jsonEncode({
          'user_info': {'auth': 1, 'status': 'Active'},
          'server_info': {
            'time_now': '2026-12-17 19:50:00',
            'timestamp_now': now.millisecondsSinceEpoch ~/ 1000,
          },
        }),
      );
      await request.response.close();
    });
    final client = XtreamClient(
      server: 'http://127.0.0.1:${server.port}',
      username: 'u',
      password: 'p',
    );
    addTearDown(client.close);
    const item = XtreamItem(
      id: '12',
      name: 'RTC',
      kind: XtreamKind.live,
      archiveDays: 3,
    );
    final program = p(
      DateTime.utc(2026, 12, 17, 20),
      DateTime.utc(2026, 12, 17, 20, 40),
    );
    final url = await client.catchup(item, program);
    expect(url.pathSegments, [
      'timeshift',
      'u',
      'p',
      '40',
      '2026-12-17:19-00',
      '12.ts',
    ]);
    expect(isCatchupUrl(url), isTrue);
    await client.catchup(item, program);
    expect(calls, 1, reason: 'o fuso do servidor fica em memória');
    expect(
      () => client.catchup(
        const XtreamItem(id: '13', name: 'X', kind: XtreamKind.live),
        program,
      ),
      throwsA(isA<XtreamException>()),
    );
  });
}
