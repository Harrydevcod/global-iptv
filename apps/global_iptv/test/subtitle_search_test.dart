import 'dart:convert';
import 'dart:typed_data';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/subtitles/subtitle_file.dart';
import 'package:global_iptv/subtitles/subtitle_providers.dart';
import 'package:global_iptv/subtitles/subtitle_search.dart';
import 'package:global_iptv/subtitles/subtitle_settings.dart';

Future<SubtitleHttpReply> _http(
  String method,
  Uri url, {
  Map<String, String> headers = const {},
  Object? body,
}) async {
  if (url.host == 'api.subdl.com') {
    return SubtitleHttpReply(
      200,
      Uint8List.fromList(
        utf8.encode(
          jsonEncode({
            'status': true,
            'subtitles': [
              {
                'release_name': 'Filme.2020.WEB',
                'lang': 'portuguese',
                'url': '/subtitle/9.srt',
              },
            ],
          }),
        ),
      ),
    );
  }
  return SubtitleHttpReply(
    200,
    Uint8List.fromList(utf8.encode('1\n00:00:01,000 --> 00:00:02,000\nOi\n')),
  );
}

void main() {
  testWidgets('sem chaves pede-as; depois procura e devolve a legenda', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    SubtitleDocument? loaded;
    final settings = SubtitleSettings();
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => loaded = await showSubtitleSearch(
              context,
              title: 'Filme (2020) [1080p]',
              settings: settings,
              http: _http,
            ),
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();

    expect(find.text('Chave SubDL'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(1), 'minha-chave');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(settings.subdlKey, 'minha-chave');

    // Título já limpo do ano e da qualidade.
    expect(find.widgetWithText(TextField, 'Filme'), findsOneWidget);
    await tester.tap(find.text('Procurar'));
    await tester.pumpAndSettle();
    expect(find.text('Filme.2020.WEB'), findsOneWidget);
    await tester.tap(find.text('Filme.2020.WEB'));
    await tester.pumpAndSettle();
    expect(loaded?.cues.single.text, 'Oi');
    expect(find.text('Procurar legendas'), findsNothing);
  });
}
