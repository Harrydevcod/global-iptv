// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/channel_library.dart';
import 'package:global_iptv/core/m3u.dart';
import 'package:global_iptv/main.dart';

void main() {
  testWidgets('ecrã inicial mostra "Continuar" com foco no último canal', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    await channelLibrary.addRecent(
      PlaylistEntry(
        title: 'RTC',
        url: Uri.parse('https://tv.example.invalid/live/u/p/10.ts'),
        epgId: '10',
      ),
    );
    await tester.pumpWidget(const GlobalIptv());
    await tester.pumpAndSettle();
    expect(find.text('Continuar: RTC'), findsOneWidget);
    // O resto do ecrã inicial continua igual.
    expect(find.text('Ligar Xtream'), findsOneWidget);
    expect(find.text('Adicionar lista'), findsOneWidget);
    final focused = FocusManager.instance.primaryFocus;
    expect(focused?.debugLabel, 'continuar');
  });
}
