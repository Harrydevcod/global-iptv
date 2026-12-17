import 'dart:convert';

import 'm3u.dart';

/// Carrega o guia de um canal (pode lançar exceção; o leitor ignora-a).
typedef EpgLoader = Future<List<EpgProgram>> Function(PlaylistEntry channel);

/// Um programa do guia. Horas sempre em UTC; a interface converte para a
/// hora local do aparelho (Cabo Verde: UTC-1).
class EpgProgram {
  const EpgProgram({
    required this.title,
    required this.start,
    required this.end,
    this.description = '',
  });
  final String title;
  final String description;
  final DateTime start;
  final DateTime end;

  bool isOnAir(DateTime now) =>
      !now.toUtc().isBefore(start) && now.toUtc().isBefore(end);

  /// Progresso de 0 a 1 do programa em curso.
  double progress(DateTime now) {
    final total = end.difference(start).inSeconds;
    if (total <= 0) return 0;
    final done = now.toUtc().difference(start).inSeconds;
    return (done / total).clamp(0, 1).toDouble();
  }
}

/// Os painéis Xtream enviam título e descrição em Base64; alguns não.
String _decode(Object? value) {
  final text = value?.toString().trim() ?? '';
  if (text.isEmpty) return '';
  try {
    final decoded = utf8.decode(base64.decode(text), allowMalformed: false);
    // Um título normal (ex.: "News") pode parecer Base64; se o resultado
    // tiver caracteres de controlo, fica o texto original.
    if (RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]').hasMatch(decoded)) {
      return text;
    }
    return decoded.trim();
  } catch (_) {
    return text;
  }
}

DateTime? _epoch(Object? value) {
  final seconds = int.tryParse(value?.toString() ?? '');
  if (seconds == null || seconds <= 0) return null;
  return DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true);
}

/// Lê a resposta de `get_short_epg`. Usa só `start_timestamp` e
/// `stop_timestamp` (UTC), porque os campos `start`/`end` em texto vêm no fuso
/// do servidor e são a causa habitual de guias com a hora errada.
List<EpgProgram> parseShortEpg(Object? data) {
  final rows = data is Map ? data['epg_listings'] : null;
  if (rows is! List) return const [];
  final programs = <EpgProgram>[];
  for (final row in rows.whereType<Map>()) {
    final start = _epoch(row['start_timestamp']);
    final end = _epoch(row['stop_timestamp'] ?? row['end_timestamp']);
    final title = _decode(row['title']);
    if (start == null || end == null || !end.isAfter(start) || title.isEmpty) {
      continue;
    }
    programs.add(
      EpgProgram(
        title: title,
        description: _decode(row['description']),
        start: start,
        end: end,
      ),
    );
  }
  programs.sort((a, b) => a.start.compareTo(b.start));
  return List.unmodifiable(programs);
}

/// Programa em curso e o seguinte (qualquer um pode faltar).
(EpgProgram?, EpgProgram?) nowAndNext(List<EpgProgram> programs, DateTime now) {
  final utc = now.toUtc();
  EpgProgram? current, next;
  for (final program in programs) {
    if (program.isOnAir(utc)) {
      current = program;
    } else if (program.start.isAfter(utc) || program.start == utc) {
      next ??= program;
    }
  }
  if (current != null) {
    next = programs.where((p) => !p.start.isBefore(current!.end)).firstOrNull;
  }
  return (current, next);
}

/// "20:05" na hora local do aparelho.
String formatLocalTime(DateTime time) {
  final local = time.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(local.hour)}:${two(local.minute)}';
}
