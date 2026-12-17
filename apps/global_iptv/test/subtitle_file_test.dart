import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/subtitles/subtitle_file.dart';

void main() {
  test('lê SRT com CRLF e várias linhas', () {
    const raw =
        '1\r\n00:00:01,500 --> 00:00:03,000\r\nOlá\r\nmundo\r\n\r\n'
        '2\r\n00:01:02,000 --> 00:01:04,250\r\nAdeus\r\n';
    final cues = parseSubtitles(raw);
    expect(cues, hasLength(2));
    expect(cues[0].start, const Duration(seconds: 1, milliseconds: 500));
    expect(cues[0].text, 'Olá\nmundo');
    expect(
      cues[1].end,
      const Duration(minutes: 1, seconds: 4, milliseconds: 250),
    );
  });

  test('lê WebVTT sem horas e ignora o cabeçalho', () {
    const raw =
        'WEBVTT\n\n00:05.000 --> 00:07.5\n<i>Texto</i>\n\n'
        'NOTE comentário\n\n00:08.000 --> 00:09.000 align:start\nOutro\n';
    final cues = parseSubtitles(raw);
    expect(cues, hasLength(2));
    expect(cues[0].start, const Duration(seconds: 5));
    expect(cues[0].end, const Duration(seconds: 7, milliseconds: 500));
    expect(cues[1].text, 'Outro');
  });

  test('sem falas: erro claro', () {
    expect(() => parseSubtitles('isto não é legenda'), throwsFormatException);
  });

  test('UTF-8 com BOM e Latin-1', () {
    expect(
      decodeSubtitleBytes([0xef, 0xbb, 0xbf, ...utf8.encode('ação')]),
      'ação',
    );
    expect(decodeSubtitleBytes(latin1.encode('ação')), 'ação');
  });

  test('SRT de volta, com sincronização gravada', () {
    final doc = SubtitleDocument(
      cues: parseSubtitles('1\n00:00:01,000 --> 00:00:02,000\nOi\n'),
      label: 'x.srt',
    ).shifted(const Duration(milliseconds: -1500));
    expect(doc.toSrt(), '1\n00:00:00,000 --> 00:00:00,500\nOi\n\n');
  });

  test('texto do atraso', () {
    expect(formatDelay(0), 'Sem atraso');
    expect(formatDelay(0.3), 'Mostrada 0,3 s mais tarde');
    expect(formatDelay(-1.25), 'Mostrada 1,3 s mais cedo');
  });
}
