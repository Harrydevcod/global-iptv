// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/channel_library.dart';
import 'package:global_iptv/core/m3u.dart';
import 'package:global_iptv/main.dart';

void main() {
  testWidgets('ecrã inicial: destaque "Continuar a ver" com foco no OK', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(1280, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await channelLibrary.addRecent(
      PlaylistEntry(
        title: 'RTC',
        url: Uri.parse('https://tv.example.invalid/live/u/p/10.ts'),
        epgId: '10',
      ),
    );
    await tester.pumpWidget(const GlobalIptv());
    await tester.pumpAndSettle();
    expect(find.text('Continuar a ver'), findsOneWidget);
    expect(find.text('Ver agora'), findsOneWidget);
    // Atalhos e recentes por baixo do destaque (Filmes e Séries também no menu).
    expect(find.text('TV em direto'), findsOneWidget);
    expect(find.text('Filmes'), findsNWidgets(2));
    expect(find.text('Séries'), findsNWidgets(2));
    expect(find.text('Adicionar lista'), findsOneWidget);
    expect(find.text('Vistos recentemente'), findsOneWidget);
    expect(find.text('Último canal'), findsOneWidget);
    final focused = FocusManager.instance.primaryFocus;
    expect(focused?.debugLabel, 'continuar');
  });
}
