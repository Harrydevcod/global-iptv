import 'epg.dart';

/// Guia completo (XMLTV) por `channel id`, programas ordenados, em UTC.
typedef XmltvGuide = Map<String, List<EpgProgram>>;

final _programme = RegExp(r'<programme\b([^>]*)>([\s\S]*?)</programme>');
final _attribute = RegExp(r'''(\w+)\s*=\s*("([^"]*)"|'([^']*)')''');
final _title = RegExp(r'<title\b[^>]*>([\s\S]*?)</title>');
final _desc = RegExp(r'<desc\b[^>]*>([\s\S]*?)</desc>');
final _time = RegExp(
  r'^(\d{4})(\d{2})(\d{2})(\d{2})(\d{2})(\d{2})?\s*([+-]\d{4})?',
);

/// Hora XMLTV ("20261217200000 +0100") convertida para UTC. Sem fuso, assume
/// UTC (é o que a maioria dos painéis Xtream envia).
DateTime? parseXmltvTime(String value) {
  final m = _time.firstMatch(value.trim());
  if (m == null) return null;
  int n(int g) => int.parse(m.group(g) ?? '0');
  final local = DateTime.utc(n(1), n(2), n(3), n(4), n(5), n(6));
  final zone = m.group(7);
  if (zone == null) return local;
  final sign = zone.startsWith('-') ? -1 : 1;
  final offset = Duration(
    hours: int.parse(zone.substring(1, 3)),
    minutes: int.parse(zone.substring(3, 5)),
  );
  return local.subtract(offset * sign);
}

String _unescape(String text) => text
    .replaceAll(RegExp(r'<!\[CDATA\[|\]\]>'), '')
    .replaceAllMapped(
      RegExp(r'&#(x?)([0-9a-fA-F]+);'),
      (m) => String.fromCharCode(
        int.parse(m.group(2)!, radix: m.group(1)!.isEmpty ? 10 : 16),
      ),
    )
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&apos;', "'")
    .replaceAll('&amp;', '&')
    .trim();

/// Lê um ficheiro XMLTV. Com [channels], guarda só esses canais e, com
/// [from]/[until], só programas que se cruzam com essa janela (poupa memória
/// em guias de centenas de MB). Corre bem num isolate (`Isolate.run`).
XmltvGuide parseXmltv(
  String xml, {
  Set<String>? channels,
  DateTime? from,
  DateTime? until,
}) {
  final guide = <String, List<EpgProgram>>{};
  for (final match in _programme.allMatches(xml)) {
    final attrs = <String, String>{
      for (final a in _attribute.allMatches(match.group(1)!))
        a.group(1)!: a.group(3) ?? a.group(4) ?? '',
    };
    final channel = _unescape(attrs['channel'] ?? '');
    if (channel.isEmpty || (channels != null && !channels.contains(channel))) {
      continue;
    }
    final start = parseXmltvTime(attrs['start'] ?? '');
    final end = parseXmltvTime(attrs['stop'] ?? '');
    if (start == null || end == null || !end.isAfter(start)) continue;
    if (from != null && !end.isAfter(from)) continue;
    if (until != null && !start.isBefore(until)) continue;
    final body = match.group(2)!;
    final title = _unescape(_title.firstMatch(body)?.group(1) ?? '');
    if (title.isEmpty) continue;
    (guide[channel] ??= []).add(
      EpgProgram(
        title: title,
        description: _unescape(_desc.firstMatch(body)?.group(1) ?? ''),
        start: start,
        end: end,
      ),
    );
  }
  for (final list in guide.values) {
    list.sort((a, b) => a.start.compareTo(b.start));
  }
  return guide;
}

/// Aplica o acerto de fuso de um canal (alguns fornecedores enviam horas
/// com o fuso errado). [shiftMinutes] positivo atrasa o guia.
List<EpgProgram> shiftPrograms(List<EpgProgram> programs, int shiftMinutes) {
  if (shiftMinutes == 0) return programs;
  final d = Duration(minutes: shiftMinutes);
  return [
    for (final p in programs)
      EpgProgram(
        title: p.title,
        description: p.description,
        start: p.start.add(d),
        end: p.end.add(d),
      ),
  ];
}
