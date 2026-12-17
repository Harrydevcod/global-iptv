import 'dart:convert';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/epg.dart';
import 'package:global_iptv/core/m3u.dart';
import 'package:global_iptv/tv/mini_guide.dart';

int _s(DateTime t) => t.millisecondsSinceEpoch ~/ 1000;
String _b64(String s) => base64.encode(utf8.encode(s));

final _now = DateTime.utc(2026, 12, 17, 21, 30);

Map<String, Object> _row(String title, DateTime start, DateTime end) => {
  'title': _b64(title),
  'description': _b64('Descrição de $title'),
  // Texto no fuso do servidor: deve ser ignorado.
  'start': '2026-12-17 99:99:99',
  'start_timestamp': '${_s(start)}',
  'stop_timestamp': '${_s(end)}',
};

void main() {
  final listing = {
    'epg_listings': [
      _row(
        'Novela',
        DateTime.utc(2026, 12, 17, 22),
        DateTime.utc(2026, 12, 17, 23),
      ),
      _row(
        'Jornal da Noite',
        DateTime.utc(2026, 12, 17, 21),
        DateTime.utc(2026, 12, 17, 22),
      ),
      {'title': _b64('Sem horas')},
    ],
  };

  test('lê o guia curto em Base64 e usa só os timestamps UTC', () {
    final programs = parseShortEpg(listing);
    expect(programs.map((p) => p.title), ['Jornal da Noite', 'Novela']);
    expect(programs.first.description, 'Descrição de Jornal da Noite');
    expect(programs.first.start, DateTime.utc(2026, 12, 17, 21));
    expect(parseShortEpg({'epg_listings': 'x'}), isEmpty);
    expect(parseShortEpg(null), isEmpty);
  });

  test('títulos sem Base64 continuam legíveis', () {
    final programs = parseShortEpg({
      'epg_listings': [
        {
          'title': 'Futebol: Mindelense x Académica',
          'start_timestamp': '${_s(_now)}',
          'stop_timestamp': '${_s(_now.add(const Duration(hours: 2)))}',
        },
      ],
    });
    expect(programs.single.title, 'Futebol: Mindelense x Académica');
    final plain = parseShortEpg({
      'epg_listings': [
        {
          'title': 'News',
          'start_timestamp': '${_s(_now)}',
          'stop_timestamp': '${_s(_now.add(const Duration(hours: 1)))}',
        },
      ],
    });
    expect(plain.single.title, 'News');
  });

  test('agora e a seguir, com progresso', () {
    final (current, next) = nowAndNext(parseShortEpg(listing), _now);
    expect(current?.title, 'Jornal da Noite');
    expect(next?.title, 'Novela');
    expect(current!.progress(_now), closeTo(0.5, 0.001));
    final (none, first) = nowAndNext(
      parseShortEpg(listing),
      DateTime.utc(2026, 12, 17, 20),
    );
    expect(none, isNull);
    expect(first?.title, 'Jornal da Noite');
  });

  test('cache do guia evita pedidos repetidos e expira', () async {
    final cache = EpgCache(ttl: const Duration(minutes: 15));
    final channel = PlaylistEntry(
      title: 'RTC',
      url: Uri.parse('https://example.invalid/live/u/p/1.ts'),
      epgId: '1',
    );
    var calls = 0;
    Future<List<EpgProgram>> loader(PlaylistEntry _) async {
      calls++;
      return parseShortEpg(listing);
    }

    await cache.get(channel, loader, _now);
    await cache.get(channel, loader, _now.add(const Duration(minutes: 5)));
    expect(calls, 1);
    await cache.get(channel, loader, _now.add(const Duration(minutes: 20)));
    expect(calls, 2);
  });

  testWidgets('mini-guia mostra canal, agora e a seguir', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MiniGuide(
            number: 7,
            title: 'RTC',
            programs: parseShortEpg(listing),
            now: _now,
          ),
        ),
      ),
    );
    expect(find.text('7  RTC'), findsOneWidget);
    expect(find.textContaining('Agora'), findsOneWidget);
    expect(find.textContaining('Jornal da Noite'), findsOneWidget);
    expect(find.textContaining('A seguir'), findsOneWidget);
    expect(find.textContaining('Novela'), findsOneWidget);
  });

  testWidgets('sem guia mostra aviso discreto', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MiniGuide(title: 'Canal', programs: const [], now: _now),
        ),
      ),
    );
    expect(find.text('Guia indisponível para este canal'), findsOneWidget);
  });
}
