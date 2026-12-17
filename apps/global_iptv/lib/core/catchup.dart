import 'epg.dart';

/// "Ver de novo" (catch-up / timeshift do Xtream).
///
/// O servidor só guarda o arquivo de canais com `tv_archive = 1`, durante
/// `tv_archive_duration` dias. O URL de timeshift pede a hora de início na
/// hora do próprio servidor, no formato `AAAA-MM-DD:HH-MM`.

/// Dias de arquivo de um canal a partir da linha `get_live_streams`.
int archiveDaysOf(Map<dynamic, dynamic> row) {
  final enabled = row['tv_archive']?.toString().trim();
  if (enabled != '1') return 0;
  final days = int.tryParse(row['tv_archive_duration']?.toString() ?? '') ?? 0;
  return days.clamp(0, 30);
}

/// Pode-se ver de novo [program]? Já terminou e começou dentro do arquivo.
bool canCatchUp(EpgProgram program, DateTime now, int archiveDays) {
  if (archiveDays <= 0) return false;
  final utcNow = now.toUtc();
  final oldest = utcNow.subtract(Duration(days: archiveDays));
  return program.end.isBefore(utcNow) && program.start.isAfter(oldest);
}

/// Diferença entre a hora do servidor e UTC, a partir de `server_info`
/// (`time_now` em hora local do servidor e `timestamp_now` em epoch).
/// Arredonda ao quarto de hora; sem dados devolve zero (UTC).
Duration serverOffsetFrom(Map<dynamic, dynamic>? serverInfo) {
  final local = DateTime.tryParse(
    '${serverInfo?['time_now'] ?? ''}'.trim().replaceFirst(' ', 'T'),
  );
  final epoch = int.tryParse('${serverInfo?['timestamp_now'] ?? ''}');
  if (local == null || epoch == null) return Duration.zero;
  final asUtc = DateTime.utc(
    local.year,
    local.month,
    local.day,
    local.hour,
    local.minute,
    local.second,
  );
  final real = DateTime.fromMillisecondsSinceEpoch(epoch * 1000, isUtc: true);
  final minutes = asUtc.difference(real).inMinutes;
  final rounded = (minutes / 15).round() * 15;
  return Duration(minutes: rounded.clamp(-14 * 60, 14 * 60));
}

String _two(int n) => n.toString().padLeft(2, '0');

/// Hora de início no formato do timeshift Xtream (`2026-12-17:20-30`).
String formatTimeshiftStart(DateTime start, Duration serverOffset) {
  final t = start.toUtc().add(serverOffset);
  return '${t.year}-${_two(t.month)}-${_two(t.day)}:'
      '${_two(t.hour)}-${_two(t.minute)}';
}

/// Minutos a pedir: a duração do programa, arredondada para cima.
int timeshiftMinutes(EpgProgram program) {
  final seconds = program.end.difference(program.start).inSeconds;
  return ((seconds + 59) ~/ 60).clamp(1, 24 * 60);
}

/// URL de catch-up? (não conta para "Continuar a ver").
bool isCatchupUrl(Uri url) => url.pathSegments.contains('timeshift');
