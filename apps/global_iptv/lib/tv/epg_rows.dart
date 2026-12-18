import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../core/epg.dart';
import '../core/m3u.dart';
import 'mini_guide.dart';
import '../l10n/strings.dart';

/// Pede o "agora / a seguir" só das linhas visíveis da lista de canais:
/// no máximo [maxConcurrent] pedidos de cada vez, cache de 15 min, e um
/// pedido que demora mais de [timeout] desiste (a linha nunca fica presa).
class EpgRowScheduler {
  EpgRowScheduler(
    this.loader, {
    this.maxConcurrent = 4,
    this.timeout = const Duration(seconds: 8),
    EpgCache? cache,
    DateTime Function()? clock,
  }) : cache = cache ?? EpgCache(),
       _clock = clock ?? DateTime.now;

  final EpgLoader loader;
  final int maxConcurrent;
  final Duration timeout;
  final EpgCache cache;
  final DateTime Function() _clock;

  // Mapa literal mantém a ordem de inserção: os pedidos saem por ordem.
  final _queue = <String, (PlaylistEntry, VoidCallback)>{};
  final _waiting = <String, List<VoidCallback>>{};
  int _running = 0;
  bool _disposed = false;

  int get running => _running;
  int get queued => _queue.length;

  /// Guia já conhecido (null = ainda não há resposta).
  List<EpgProgram>? peek(PlaylistEntry channel) =>
      cache.peek(channel, _clock());

  /// Pede o guia da linha; [onReady] corre quando chegar (ou falhar).
  void request(PlaylistEntry channel, VoidCallback onReady) {
    if (peek(channel) != null) return;
    final key = EpgCache.keyOf(channel);
    final waiting = _waiting[key];
    if (waiting != null) {
      waiting.add(onReady);
      return;
    }
    _queue[key] = (channel, onReady);
    _pump();
  }

  /// A linha saiu do ecrã: se o pedido ainda não começou, é retirado.
  void cancel(PlaylistEntry channel, VoidCallback onReady) {
    final key = EpgCache.keyOf(channel);
    final queued = _queue[key];
    if (queued != null && queued.$2 == onReady) _queue.remove(key);
    _waiting[key]?.remove(onReady);
  }

  void _pump() {
    while (!_disposed && _running < maxConcurrent && _queue.isNotEmpty) {
      final key = _queue.keys.first;
      final (channel, onReady) = _queue.remove(key)!;
      final listeners = _waiting[key] = [onReady];
      _running++;
      Future.sync(() => loader(channel))
          .timeout(timeout)
          .then<List<EpgProgram>>(
            (list) => list,
            onError: (Object _) => const <EpgProgram>[],
          )
          .then((programs) {
            _running--;
            _waiting.remove(key);
            if (_disposed) return;
            cache.put(channel, programs, _clock());
            for (final listener in [...listeners]) {
              listener();
            }
            _pump();
          });
    }
  }

  void dispose() {
    _disposed = true;
    _queue.clear();
    _waiting.clear();
  }
}

/// Linha "Agora: … · A seguir HH:mm …" por baixo do nome do canal.
/// Sem guia, não mostra nada (a lista nunca fica à espera).
class NowNextLine extends StatefulWidget {
  const NowNextLine({
    super.key,
    required this.channel,
    required this.scheduler,
    this.now,
  });
  final PlaylistEntry channel;
  final EpgRowScheduler scheduler;
  final DateTime Function()? now;
  @override
  State<NowNextLine> createState() => _NowNextLineState();
}

class _NowNextLineState extends State<NowNextLine> {
  void _ready() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    widget.scheduler.request(widget.channel, _ready);
  }

  @override
  void didUpdateWidget(NowNextLine old) {
    super.didUpdateWidget(old);
    if (EpgCache.keyOf(old.channel) != EpgCache.keyOf(widget.channel)) {
      old.scheduler.cancel(old.channel, _ready);
      widget.scheduler.request(widget.channel, _ready);
    }
  }

  @override
  void dispose() {
    widget.scheduler.cancel(widget.channel, _ready);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final programs = widget.scheduler.peek(widget.channel);
    if (programs == null || programs.isEmpty) return const SizedBox.shrink();
    final (current, next) = nowAndNext(
      programs,
      (widget.now ?? DateTime.now)(),
    );
    final text = [
      if (current != null) 'Agora: ${current.title}',
      if (next != null) 'A seguir ${formatLocalTime(next.start)} ${next.title}',
    ].join('  ·  ');
    if (text.isEmpty) return const SizedBox.shrink();
    return Text(
      tr(text),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(color: Colors.white70, fontSize: 13),
    );
  }
}
