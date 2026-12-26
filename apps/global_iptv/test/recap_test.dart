import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/recap.dart';
import 'package:global_iptv/subtitles/subtitle_providers.dart';
import 'package:global_iptv/subtitles/subtitle_settings.dart';

void main() {
  const request = RecapRequest(
    seriesId: '7',
    seriesName: 'Morabeza',
    year: 2024,
    watched: [('Ep 1', 'Chegam à ilha.'), ('Ep 2', 'A festa.')],
    upTo: 'T1 E2',
    language: 'português de Portugal',
  );

  test('pede só até onde viu', () {
    final m = recapMessages(request);
    expect(m.first['content'], contains('NUNCA contes'));
    expect(m.last['content'], contains('Parou em: T1 E2'));
    expect(m.last['content'], contains('- Ep 2: A festa.'));
  });

  test('pede à IA uma vez e guarda', () async {
    FlutterSecureStorage.setMockInitialValues({});
    await subtitleSettings.load();
    subtitleSettings.aiKey = 'chave-de-teste';
    var calls = 0;
    final service = RecapService(
      http: (method, url, {headers = const {}, body}) async {
        calls++;
        return SubtitleHttpReply(
          200,
          Uint8List.fromList(
            utf8.encode(
              jsonEncode({
                'choices': [
                  {
                    'message': {'content': '<think>x</think>Resumo curto.'},
                  },
                ],
              }),
            ),
          ),
        );
      },
    );
    expect(await service.fetch(request), 'Resumo curto.');
    expect(await service.fetch(request), 'Resumo curto.');
    expect(calls, 1);
    subtitleSettings.aiKey = '';
  });
}
