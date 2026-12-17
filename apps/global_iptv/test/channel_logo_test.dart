// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/channel_library.dart';
import 'package:global_iptv/core/m3u.dart';
import 'package:global_iptv/tv/poster_grid.dart';

void main() {
  test('M3U lê o tvg-logo; vazio quando não há', () {
    final list = parseM3u(
      '#EXTM3U\n'
      '#EXTINF:-1 tvg-id="rtc" tvg-logo="https://img.example.invalid/rtc.png" group-title="CV",RTC\n'
      'https://tv.example.invalid/rtc\n'
      '#EXTINF:-1,Sem logo\n'
      'https://tv.example.invalid/x\n',
    );
    expect(list.first.logo, 'https://img.example.invalid/rtc.png');
    expect(list.last.logo, '');
  });

  test('recentes guardam o logótipo', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final library = ChannelLibrary();
    await library.addRecent(
      PlaylistEntry(
        title: 'RTC',
        url: Uri.parse('https://tv.example.invalid/live/u/p/1.ts'),
        logo: 'https://img.example.invalid/rtc.png',
      ),
    );
    final again = ChannelLibrary();
    await again.load();
    expect(again.recents.single.logo, 'https://img.example.invalid/rtc.png');
  });

  testWidgets('sem logótipo mostra o ícone', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(child: ChannelLogo(url: '')),
      ),
    );
    expect(find.byIcon(Icons.live_tv), findsOneWidget);
  });
}
