// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/audio_session.dart';
import 'package:global_iptv/core/listen_history.dart';
import 'package:global_iptv/main.dart';

void main() {
  testWidgets('ecrã inicial: "Continuar a ouvir" com rádio e podcast', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(1280, 3000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final h = listenHistory..reset();
    await h.record(
      const AudioTrack(
        path: 'https://radio.example.invalid/s',
        title: 'Rádio Morabeza',
        live: true,
        source: 'radio',
      ),
      position: Duration.zero,
      duration: Duration.zero,
      done: false,
      audiobook: false,
    );
    await h.record(
      const AudioTrack(
        path: 'https://pod.example.invalid/1.mp3',
        title: 'Episódio 1',
        source: 'podcast',
      ),
      position: const Duration(minutes: 5),
      duration: const Duration(minutes: 30),
      done: false,
      audiobook: true,
    );
    await tester.pumpWidget(const GlobalIptv());
    await tester.pumpAndSettle();
    expect(find.text('Continuar a ouvir'), findsOneWidget);
    expect(find.text('Rádio Morabeza'), findsOneWidget);
    expect(find.text('Rádio em direto'), findsOneWidget);
    expect(find.text('Episódio 1'), findsOneWidget);
    expect(find.text('Faltam 25:00'), findsOneWidget);
  });
}
