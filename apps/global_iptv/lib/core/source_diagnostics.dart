import 'dart:async';
import 'dart:io';

import 'xtream.dart';
import '../l10n/strings.dart';

/// Um passo do teste da fonte, com o tempo separado por fase.
class DiagnosticStep {
  DiagnosticStep(this.label, {this.video = false});
  final String label;

  /// Passo de abertura de vídeo (mede o arranque, não o catálogo).
  final bool video;
  Duration total = Duration.zero;
  Duration server = Duration.zero;
  Duration transfer = Duration.zero;
  Duration decode = Duration.zero;
  int bytes = 0;
  int requests = 0;
  int? count;
  double? mbps;
  String? error;
  bool done = false;

  /// Tratamento dos dados: leitura do JSON e montagem das listas.
  Duration get processing {
    final rest = total - server - transfer;
    return rest.isNegative ? Duration.zero : rest;
  }

  void add(RequestTiming timing) {
    server += timing.server;
    transfer += timing.transfer;
    decode += timing.decode;
    bytes += timing.bytes;
    requests++;
  }
}

/// Resultado da abertura de um vídeo (primeiros MB do fluxo).
class StreamProbeResult {
  const StreamProbeResult({
    required this.headers,
    required this.firstByte,
    required this.reading,
    required this.bytes,
  });

  /// Até o servidor do vídeo responder (inclui redirecionamentos).
  final Duration headers;

  /// Até chegar o primeiro bloco de vídeo.
  final Duration firstByte;

  /// Tempo a ler [bytes] depois do primeiro bloco.
  final Duration reading;
  final int bytes;

  double? get mbps {
    final seconds = reading.inMicroseconds / 1e6;
    if (seconds < 0.05 || bytes < 64 * 1024) return null;
    return bytes * 8 / seconds / 1e6;
  }
}

typedef StreamProbe = Future<StreamProbeResult> Function(Uri uri);

/// Lê o início de um vídeo para medir o arranque e o débito.
/// As mensagens de erro nunca incluem o URL (tem as credenciais).
Future<StreamProbeResult> probeStream(
  Uri uri, {
  HttpClient? client,
  int maxBytes = 3 * 1024 * 1024,
  Duration maxReading = const Duration(seconds: 6),
}) async {
  final http = client ?? HttpClient();
  const timeout = Duration(seconds: 15);
  final watch = Stopwatch()..start();
  try {
    final request = await http.getUrl(uri).timeout(timeout);
    request
      ..followRedirects = true
      ..maxRedirects = 5;
    final response = await request.close().timeout(timeout);
    final headers = watch.elapsed;
    if (response.statusCode >= 400) {
      throw XtreamException(
        tr('O servidor recusou o vídeo (código {0}).', [response.statusCode]),
      );
    }
    Duration? first;
    var bytes = 0;
    await for (final chunk in response.timeout(timeout)) {
      first ??= watch.elapsed;
      bytes += chunk.length;
      if (bytes >= maxBytes || watch.elapsed - first > maxReading) break;
    }
    if (first == null) {
      throw XtreamException(tr('O vídeo não enviou dados.'));
    }
    return StreamProbeResult(
      headers: headers,
      firstByte: first,
      reading: watch.elapsed - first,
      bytes: bytes,
    );
  } on XtreamException {
    rethrow;
  } on TimeoutException {
    throw XtreamException(tr('O vídeo não respondeu a tempo.'));
  } catch (_) {
    throw XtreamException(tr('Não foi possível abrir o vídeo.'));
  } finally {
    if (client == null) http.close(force: true);
  }
}

/// Percorre a fonte como um utilizador: conta, categorias, uma categoria,
/// catálogo completo, episódios e abertura de um canal, filme e episódio.
class SourceDiagnostics {
  SourceDiagnostics(this.client, {StreamProbe? probe})
    : probe = probe ?? probeStream;
  final XtreamClient client;
  final StreamProbe probe;
  final steps = <DiagnosticStep>[];
  bool _cancelled = false;

  void cancel() => _cancelled = true;

  static Map<XtreamKind, String> get _names => {
    XtreamKind.live: tr('TV em direto'),
    XtreamKind.movie: tr('Filmes'),
    XtreamKind.series: tr('Séries'),
  };

  Future<T?> _step<T>(
    DiagnosticStep step,
    Future<T> Function() body,
    void Function() onChange, {
    int? Function(T value)? count,
  }) async {
    if (_cancelled) return null;
    steps.add(step);
    onChange();
    final previous = client.onTiming;
    client.onTiming = step.add;
    final watch = Stopwatch()..start();
    try {
      final value = await body();
      step.count = count?.call(value);
      return value;
    } on XtreamException catch (e) {
      step.error = e.message;
      return null;
    } catch (_) {
      step.error = tr('Falhou.');
      return null;
    } finally {
      step.total = watch.elapsed;
      step.done = true;
      client.onTiming = previous;
      onChange();
    }
  }

  Future<void> _video(
    String label,
    XtreamItem? item,
    void Function() onChange,
  ) async {
    if (item == null || _cancelled) return;
    final step = DiagnosticStep(label, video: true);
    await _step<StreamProbeResult>(step, () async {
      final result = await probe(client.stream(item));
      step
        ..server = result.firstByte
        ..transfer = result.reading
        ..bytes = result.bytes
        ..mbps = result.mbps;
      return result;
    }, onChange);
  }

  Future<void> run(void Function() onChange) async {
    final account = DiagnosticStep(tr('Entrar na conta'));
    await _step<void>(account, client.authenticate, onChange);
    if (account.error != null) return;
    final samples = <XtreamKind, XtreamItem>{};
    for (final kind in XtreamKind.values) {
      final name = _names[kind]!;
      final categories = await _step<List<XtreamCategory>>(
        DiagnosticStep(tr('{0}: categorias', [name])),
        () => client.categories(kind),
        onChange,
        count: (value) => value.length,
      );
      if (categories != null && categories.isNotEmpty) {
        final one = await _step<List<XtreamItem>>(
          DiagnosticStep(tr('{0}: abrir uma categoria', [name])),
          () => client.load(kind, categoryId: categories.first.id),
          onChange,
          count: (value) => value.length,
        );
        if (one != null && one.isNotEmpty) samples[kind] = one.first;
      }
      final all = await _step<List<XtreamItem>>(
        DiagnosticStep(tr('{0}: catálogo completo', [name])),
        () => client.load(kind),
        onChange,
        count: (value) => value.length,
      );
      if (all != null && all.isNotEmpty) samples[kind] ??= all.first;
    }
    XtreamItem? episode;
    final series = samples[XtreamKind.series];
    if (series != null) {
      final groups = await _step<Map<String, List<XtreamItem>>>(
        DiagnosticStep(tr('Séries: episódios de uma série')),
        () => client.episodes(series.id),
        onChange,
        count: (value) => value.values.fold<int>(0, (n, l) => n + l.length),
      );
      final first = groups?.values.where((l) => l.isNotEmpty);
      episode = first == null || first.isEmpty ? null : first.first.first;
    }
    await _video(tr('Abrir um canal'), samples[XtreamKind.live], onChange);
    await _video(tr('Abrir um filme'), samples[XtreamKind.movie], onChange);
    await _video(tr('Abrir um episódio'), episode, onChange);
  }
}

String formatDuration(Duration d) => d.inMilliseconds < 1000
    ? '${d.inMilliseconds} ms'
    : '${(d.inMilliseconds / 1000).toStringAsFixed(1)} s';

String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
}

/// Conclusões em linguagem simples: onde está a demora e o que fazer.
List<String> diagnosticVerdict(List<DiagnosticStep> steps) {
  final notes = <String>[];
  final catalog = steps.where((s) => s.done && !s.video && s.error == null);
  var server = Duration.zero, transfer = Duration.zero, work = Duration.zero;
  var bytes = 0;
  for (final step in catalog) {
    server += step.server;
    transfer += step.transfer;
    work += step.processing;
    bytes += step.bytes;
  }
  final total = server + transfer + work;
  if (total > Duration.zero) {
    String part(Duration d) =>
        '${formatDuration(d)} de ${formatDuration(total)}';
    if (server >= transfer && server >= work) {
      notes.add(
        tr(
          'Catálogo: a maior parte da espera é o servidor a preparar a resposta ({0}). Não depende da app; guardar uma cópia local evita esta espera nas visitas seguintes.',
          [part(server)],
        ),
      );
    } else if (transfer >= work) {
      final seconds = transfer.inMicroseconds / 1e6;
      final rate = seconds > 0 ? bytes * 8 / seconds / 1e6 : 0;
      notes.add(
        tr(
          'Catálogo: a maior parte é a transferência ({0}, {1}, cerca de {2} Mbit/s). A ligação ou o servidor enviam devagar; a cópia local também ajuda.',
          [part(transfer), formatBytes(bytes), rate.toStringAsFixed(1)],
        ),
      );
    } else {
      notes.add(
        tr(
          'Catálogo: a maior parte é o tratamento dos dados neste aparelho ({0}). Isto melhora-se na própria app.',
          [part(work)],
        ),
      );
    }
  }
  for (final step in steps.where((s) => s.video && s.error == null)) {
    if (!step.done) continue;
    final rate = step.mbps;
    if (step.server > const Duration(seconds: 3)) {
      notes.add(
        tr(
          '{0}: o primeiro bloco de vídeo demorou {1} (lento; o ideal é menos de 1,5 s).',
          [step.label, formatDuration(step.server)],
        ),
      );
    }
    if (rate != null && rate < 4) {
      notes.add(
        tr(
          '{0}: débito de {1} Mbit/s, curto para HD (pode haver pausas a carregar).',
          [step.label, rate.toStringAsFixed(1)],
        ),
      );
    }
  }
  final failed = steps.where((s) => s.error != null).length;
  if (failed > 0) notes.add('$failed passo(s) falharam; ver a lista.');
  if (notes.isEmpty) notes.add(tr('Sem demoras assinaláveis.'));
  return notes;
}

/// Relatório para copiar. Não leva o endereço do servidor nem a conta.
String diagnosticReport(
  List<DiagnosticStep> steps, {
  required bool https,
  DateTime? when,
  String? platform,
}) {
  final at = (when ?? DateTime.now()).toLocal();
  final buffer = StringBuffer()
    ..writeln(tr('GLOBAL IPTV - teste da fonte'))
    ..writeln('Data: ${at.toString().substring(0, 16)}')
    ..writeln('Aparelho: ${platform ?? Platform.operatingSystem}')
    ..writeln('Ligação: ${https ? 'HTTPS' : 'HTTP'}')
    ..writeln();
  for (final step in steps) {
    final parts = <String>[
      'total ${formatDuration(step.total)}',
      if (step.video) ...[
        '1.º bloco ${formatDuration(step.server)}',
        if (step.mbps != null) 'débito ${step.mbps!.toStringAsFixed(1)} Mbit/s',
      ] else ...[
        'servidor ${formatDuration(step.server)}',
        'transferência ${formatDuration(step.transfer)}',
        'tratamento ${formatDuration(step.processing)}',
      ],
      if (step.bytes > 0) formatBytes(step.bytes),
      if (step.count != null) '${step.count} itens',
    ];
    buffer.writeln('${step.label}: ${parts.join(' | ')}');
    if (step.error != null) buffer.writeln('  erro: ${step.error}');
  }
  buffer
    ..writeln()
    ..writeln('Resumo:');
  for (final note in diagnosticVerdict(steps)) {
    buffer.writeln('- $note');
  }
  return buffer.toString();
}
