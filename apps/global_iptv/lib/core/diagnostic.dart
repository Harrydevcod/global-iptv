// Diagnóstico para o suporte: um texto curto que cabe num código QR. O
// cliente aponta o telemóvel, copia o texto e envia por WhatsApp ou e-mail.
// Não leva servidor, utilizador nem palavra-passe (scrubSecrets apaga-os).
// Igual a apps/global_iptv_web/src/core/diagnostic.ts.
import 'error_log.dart';

/// Limite para o QR ser lido sem esforço pela câmara de um telemóvel.
const diagnosticMax = 1200;

String _two(int n) => n.toString().padLeft(2, '0');
String _when(DateTime d) =>
    '${_two(d.day)}/${_two(d.month)} ${_two(d.hour)}:${_two(d.minute)}';

/// Erros do registo (mais recentes primeiro): hora, onde e mensagem.
List<(DateTime, String)> errorsFromLog(String log) {
  final out = <(DateTime, String)>[];
  final head = RegExp(r'^\[([^\]]+)\]([^\n]*)\n([^\n]*)', multiLine: true);
  for (final m in head.allMatches(log)) {
    final at = DateTime.tryParse(m.group(1)!);
    if (at == null) continue;
    final where = m.group(2)!.trim();
    final msg = m.group(3)!.trim();
    out.add((at, where.isEmpty ? msg : '$where: $msg'));
  }
  return out.reversed.toList();
}

String buildDiagnostic({
  required String version,
  required String device,
  required String language,
  required String log,
  String player = 'mpv',
  DateTime? now,
}) {
  final errors = errorsFromLog(log);
  final head = [
    'Global IPTV $version',
    'Aparelho: $device',
    'Leitor: $player   língua $language',
    'Hora: ${_when(now ?? DateTime.now())}',
    errors.isEmpty
        ? 'Sem erros registados.'
        : 'Erros (${errors.length}, mais recentes primeiro):',
  ].join('\n');
  final out = StringBuffer(head);
  for (final (at, text) in errors) {
    var line = '\n${_when(at)} $text';
    if (line.length > 160) line = line.substring(0, 160);
    if (out.length + line.length > diagnosticMax) {
      out.write('\n…');
      break;
    }
    out.write(line);
  }
  return scrubSecrets(out.toString());
}
