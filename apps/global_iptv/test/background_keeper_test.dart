import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/background_keeper.dart';
import 'package:global_iptv/core/downloads.dart';

DownloadItem item(
  String title,
  DownloadState state, {
  int? start,
  int? end,
  int received = 0,
  int total = 0,
}) => DownloadItem(
  key: title,
  title: title,
  url: Uri.parse('http://x/$title'),
  file: '$title.ts',
  state: state,
  start: start,
  end: end,
  received: received,
  total: total,
);

void main() {
  final now = DateTime(2026, 12, 18, 20);
  final ms = now.millisecondsSinceEpoch;

  test('nada na fila: o serviço desliga', () {
    expect(keepAliveStatusOf([], now: now), isNull);
    expect(
      keepAliveStatusOf([item('Filme', DownloadState.done)], now: now),
      isNull,
    );
  });

  test('gravação a correr tem prioridade e diz até quando', () {
    final status = keepAliveStatusOf([
      item('Filme', DownloadState.running, received: 5, total: 10),
      item('Jogo', DownloadState.running, start: ms, end: ms + 7200000),
    ], now: now)!;
    expect(status.title, 'A gravar: Jogo');
    expect(status.text, contains('22:00'));
  });

  test('transferência mostra a percentagem; agendada mostra a hora', () {
    expect(
      keepAliveStatusOf([
        item('Filme', DownloadState.running, received: 5, total: 10),
      ], now: now)!.text,
      startsWith('50%'),
    );
    final scheduled = keepAliveStatusOf([
      item(
        'Noticias',
        DownloadState.queued,
        start: ms + 3600000,
        end: ms + 5400000,
      ),
    ], now: now)!;
    expect(scheduled.title, 'Gravação agendada: Noticias');
    expect(scheduled.text, contains('21:00'));
  });
}
