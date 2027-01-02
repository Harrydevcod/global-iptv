import 'dart:io';
import 'dart:convert';
import '../l10n/strings.dart';

/// Uma fala da legenda: quando aparece, quando sai e o texto.
class SubtitleCue {
  const SubtitleCue(this.start, this.end, this.text);
  final Duration start;
  final Duration end;
  final String text;

  SubtitleCue shifted(Duration by) {
    Duration clamp(Duration d) => d.isNegative ? Duration.zero : d;
    return SubtitleCue(clamp(start + by), clamp(end + by), text);
  }

  SubtitleCue withText(String value) => SubtitleCue(start, end, value);
}

/// Legenda carregada (de ficheiro, de um fornecedor online ou traduzida).
class SubtitleDocument {
  const SubtitleDocument({
    required this.cues,
    required this.label,
    this.language = '',
  });
  final List<SubtitleCue> cues;

  /// Nome mostrado no leitor (ex.: "filme.pt.srt").
  final String label;
  final String language;

  /// Texto SRT, o formato que o leitor aceita em todas as plataformas.
  String toSrt() {
    final out = StringBuffer();
    for (var i = 0; i < cues.length; i++) {
      final c = cues[i];
      out
        ..writeln(i + 1)
        ..writeln('${srtTime(c.start)} --> ${srtTime(c.end)}')
        ..writeln(c.text)
        ..writeln();
    }
    return out.toString();
  }

  /// Sincronização gravada na própria legenda (ex.: antes de guardar).
  SubtitleDocument shifted(Duration by) => SubtitleDocument(
    cues: [for (final c in cues) c.shifted(by)],
    label: label,
    language: language,
  );
}

String srtTime(Duration d) {
  String two(int n) => n.toString().padLeft(2, '0');
  final ms = d.inMilliseconds % 1000;
  return '${two(d.inHours)}:${two(d.inMinutes % 60)}:'
      '${two(d.inSeconds % 60)},${ms.toString().padLeft(3, '0')}';
}

/// Bytes do ficheiro para texto: UTF-8 (com ou sem BOM) ou, se falhar,
/// Latin-1 (muitas legendas antigas em português vêm assim).
String decodeSubtitleBytes(List<int> bytes) {
  var data = bytes;
  if (data.length >= 3 &&
      data[0] == 0xef &&
      data[1] == 0xbb &&
      data[2] == 0xbf) {
    data = data.sublist(3);
  }
  try {
    return utf8.decode(data);
  } on FormatException {
    return latin1.decode(data);
  }
}

final _time = RegExp(
  r'(?:(\d+):)?(\d{1,2}):(\d{2})[,.](\d{1,3})\s*-->\s*'
  r'(?:(\d+):)?(\d{1,2}):(\d{2})[,.](\d{1,3})',
);

Duration _part(RegExpMatch m, int first) {
  final ms = m.group(first + 3)!.padRight(3, '0');
  return Duration(
    hours: int.parse(m.group(first) ?? '0'),
    minutes: int.parse(m.group(first + 1)!),
    seconds: int.parse(m.group(first + 2)!),
    milliseconds: int.parse(ms),
  );
}

/// Lê SRT ou WebVTT. Blocos sem tempos válidos são ignorados; as falas
/// ficam por ordem de início. Lança [FormatException] se não houver nenhuma.
List<SubtitleCue> parseSubtitles(String raw) {
  final text = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  final cues = <SubtitleCue>[];
  for (final block in text.split(RegExp(r'\n\s*\n'))) {
    final lines = block.split('\n');
    final at = lines.indexWhere(_time.hasMatch);
    if (at < 0) continue;
    final m = _time.firstMatch(lines[at])!;
    final body = lines
        .skip(at + 1)
        .map((l) => l.trimRight())
        .where((l) => l.isNotEmpty)
        .join('\n');
    if (body.isEmpty) continue;
    final start = _part(m, 1), end = _part(m, 5);
    if (end < start) continue;
    cues.add(SubtitleCue(start, end, body));
  }
  if (cues.isEmpty) {
    throw FormatException(tr('Ficheiro de legendas sem falas reconhecidas.'));
  }
  cues.sort((a, b) => a.start.compareTo(b.start));
  return cues;
}

/// Atraso da legenda escolhido no leitor, em passos de 0,1 s.
String formatDelay(double seconds) {
  final rounded = (seconds * 10).round() / 10;
  if (rounded == 0) return tr('Sem atraso');
  final abs = rounded.abs().toStringAsFixed(1).replaceAll('.', ',');
  return rounded > 0
      ? tr('Mostrada {0} s mais tarde', [abs])
      : tr('Mostrada {0} s mais cedo', [abs]);
}

/// Grava a legenda num .srt temporário da app e devolve o caminho normal do
/// sistema (C:\...\x.srt), que o mpv abre em todas as plataformas. Apaga
/// as legendas temporárias com mais de 2 dias. Null se não conseguir gravar.
Future<String?> writeSubtitleFile(String srt, {Directory? base}) async {
  try {
    final dir = Directory(
      '${(base ?? Directory.systemTemp).path}${Platform.pathSeparator}global_iptv_legendas',
    );
    await dir.create(recursive: true);
    final now = DateTime.now();
    await for (final old in dir.list()) {
      if (old is File &&
          now.difference(await old.lastModified()) > const Duration(days: 2)) {
        await old.delete().catchError((_) => old);
      }
    }
    final file = File(
      '${dir.path}${Platform.pathSeparator}'
      '${now.microsecondsSinceEpoch}-${srt.hashCode.toUnsigned(32)}.srt',
    );
    await file.writeAsString(srt, flush: true);
    return file.absolute.path;
  } catch (_) {
    return null;
  }
}
