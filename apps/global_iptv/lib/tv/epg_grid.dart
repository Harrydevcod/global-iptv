import 'dart:io';
import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/channel_library.dart';
import '../core/epg.dart';
import '../core/m3u.dart';
import '../core/downloads.dart';
import '../core/reminders.dart';
import 'poster_grid.dart';
import '../core/xmltv.dart';
import '../l10n/strings.dart';

/// O programa [program] de [channel] pode ser visto de novo (arquivo)?
typedef ReplayCheck = bool Function(GuideChannel channel, EpgProgram program);

/// Abre "Ver de novo" de um programa que já passou.
typedef ReplayOpener =
    void Function(
      BuildContext context,
      GuideChannel channel,
      EpgProgram program,
    );

/// Canal da grelha: a entrada para reproduzir e o seu id no XMLTV.
class GuideChannel {
  const GuideChannel(this.entry, this.xmltvId);
  final PlaylistEntry entry;
  final String xmltvId;
}

/// Guia completo disponível para a lista de canais que se está a ver, para o
/// leitor abrir a grelha no canal atual (tecla Guia). Chave: [channelKey].
class GuideContext {
  const GuideContext({
    required this.xmltvIds,
    required this.load,
    this.canReplay,
    this.onReplay,
  });
  final Map<String, String> xmltvIds;
  final Future<XmltvGuide> Function({bool refresh}) load;
  final ReplayCheck? canReplay;
  final ReplayOpener? onReplay;

  /// Canais da lista que têm guia, e a posição de cada um na lista original.
  (List<GuideChannel>, List<int>) channelsFor(List<PlaylistEntry> list) {
    final channels = <GuideChannel>[], positions = <int>[];
    for (var i = 0; i < list.length; i++) {
      final id = xmltvIds[channelKey(list[i])];
      if (id == null) continue;
      channels.add(GuideChannel(list[i], id));
      positions.add(i);
    }
    return (channels, positions);
  }
}

/// Último contexto de guia aberto a partir de uma lista Xtream.
GuideContext? currentGuideContext;

/// Grelha do guia: canais nas linhas, 2 horas na horizontal. Direita no
/// último programa avança 1 h; esquerda no primeiro recua (até 2 h atrás).
class EpgGridScreen extends StatefulWidget {
  const EpgGridScreen({
    super.key,
    required this.channels,
    required this.load,
    required this.onPlay,
    this.library,
    this.clock,
    this.initialIndex = 0,
    this.canReplay,
    this.onReplay,
    this.reminders,
  });

  final List<GuideChannel> channels;
  final Future<XmltvGuide> Function({bool refresh}) load;

  /// Reproduz o canal na posição dada de [channels].
  final void Function(BuildContext context, int index) onPlay;
  final ChannelLibrary? library;
  final DateTime Function()? clock;

  /// "Ver de novo" (catch-up), quando o servidor tem arquivo do canal.
  final ReplayCheck? canReplay;
  final ReplayOpener? onReplay;

  /// Lembretes (por defeito, os partilhados da app).
  final ReminderStore? reminders;

  /// Linha que abre com o foco (o canal que se está a ver).
  final int initialIndex;

  @override
  State<EpgGridScreen> createState() => _EpgGridScreenState();
}

class _EpgGridScreenState extends State<EpgGridScreen> {
  static const window = Duration(hours: 2);
  static const rowHeight = 64.0, nameWidth = 180.0;

  XmltvGuide? guide;
  late final int focusRow = widget.initialIndex.clamp(
    0,
    widget.channels.isEmpty ? 0 : widget.channels.length - 1,
  );
  late final scroll = ScrollController(
    initialScrollOffset: (focusRow - 2).clamp(0, 1 << 20) * rowHeight,
  );

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  String? error;
  late DateTime start = _floor(_now());

  ChannelLibrary get library => widget.library ?? channelLibrary;
  DateTime _now() => (widget.clock ?? DateTime.now)().toUtc();

  static DateTime _floor(DateTime t) =>
      DateTime.utc(t.year, t.month, t.day, t.hour, t.minute < 30 ? 0 : 30);

  @override
  void initState() {
    super.initState();
    unawaited(library.load().then((_) => mounted ? setState(() {}) : null));
    fetch();
  }

  void fetch({bool refresh = false}) {
    setState(() {
      error = null;
      if (refresh) guide = null;
    });
    widget
        .load(refresh: refresh)
        .then((g) {
          if (mounted) setState(() => guide = g);
        })
        .catchError((Object _) {
          if (mounted) {
            setState(() => error = tr('Não foi possível carregar o guia.'));
          }
        });
  }

  bool get canGoBack =>
      start.isAfter(_floor(_now()).subtract(const Duration(hours: 2)));
  bool get canGoForward =>
      start.add(window).isBefore(_now().add(const Duration(hours: 22)));

  void shiftWindow(int hours) =>
      setState(() => start = start.add(Duration(hours: hours)));

  List<EpgProgram> programsOf(GuideChannel channel) => shiftPrograms(
    guide?[channel.xmltvId] ?? const [],
    library.epgShiftFor(channel.entry),
  );

  Future<void> showDetails(int index, EpgProgram program) async {
    final channel = widget.channels[index];
    final onAir = program.isOnAir(_now());
    final replay =
        !onAir &&
        widget.onReplay != null &&
        (widget.canReplay?.call(channel, program) ?? false);
    final future = program.start.isAfter(_now().toUtc());
    final store = widget.reminders ?? reminders;
    if (future) await store.load();
    if (!mounted) return;
    final reminded = future && store.has(channel.entry, program);
    // A lista já foi lida ao abrir a app (não esperar aqui: nos testes o
    // armazenamento não responde).
    final recording = onAir || future
        ? downloads.recordingFor(channel.entry, program.start, program.end)
        : null;
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: const Color(0xff10172a),
      builder: (context) {
        final shift = library.epgShiftFor(channel.entry);
        return Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                program.title,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${channel.entry.title} · ${formatLocalTime(program.start)}'
                '–${formatLocalTime(program.end)}',
              ),
              if (program.description.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(program.description, maxLines: 6),
              ],
              const SizedBox(height: 20),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (onAir)
                    FilledButton.icon(
                      autofocus: true,
                      onPressed: () => Navigator.pop(context, 'play'),
                      icon: const Icon(Icons.play_arrow),
                      label: Text(tr('Ver agora')),
                    ),
                  if (replay)
                    FilledButton.icon(
                      autofocus: true,
                      onPressed: () => Navigator.pop(context, 'replay'),
                      icon: const Icon(Icons.replay),
                      label: Text(tr('Ver de novo')),
                    ),
                  if (future)
                    FilledButton.icon(
                      autofocus: true,
                      onPressed: () => Navigator.pop(context, 'remind'),
                      icon: Icon(
                        reminded
                            ? Icons.notifications_off
                            : Icons.notifications_active,
                      ),
                      label: Text(
                        reminded ? 'Cancelar lembrete' : 'Lembrar-me',
                      ),
                    ),
                  if (onAir || future)
                    OutlinedButton.icon(
                      key: const ValueKey('guia-gravar'),
                      onPressed: () => Navigator.pop(context, 'record'),
                      icon: Icon(
                        recording != null
                            ? Icons.stop_circle_outlined
                            : Icons.fiber_manual_record,
                        color: Colors.redAccent,
                      ),
                      label: Text(
                        recording == null
                            ? (onAir
                                  ? tr('Gravar até ao fim')
                                  : tr('Agendar gravação'))
                            : (recording.state == DownloadState.running
                                  ? 'Parar a gravação'
                                  : tr('Cancelar gravação')),
                      ),
                    ),
                  OutlinedButton(
                    autofocus: !onAir && !replay && !future,
                    onPressed: () => Navigator.pop(context, 'earlier'),
                    child: Text(tr('Guia −1 h')),
                  ),
                  OutlinedButton(
                    onPressed: () => Navigator.pop(context, 'later'),
                    child: Text(tr('Guia +1 h')),
                  ),
                  Text(
                    shift == 0
                        ? tr('Hora do guia sem acerto')
                        : 'Acerto atual: ${shift > 0 ? '+' : ''}'
                              '${shift ~/ 60} h',
                    style: const TextStyle(color: Colors.white60),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
    if (!mounted || action == null) return;
    if (action == 'play') {
      widget.onPlay(context, index);
    } else if (action == 'remind') {
      final on = await store.toggle(channel.entry, program);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            on
                ? tr('Aviso quando começar (com a app aberta).')
                : 'Lembrete cancelado.',
          ),
        ),
      );
      setState(() {});
    } else if (action == 'record') {
      final String message;
      if (recording != null) {
        final running = recording.state == DownloadState.running;
        await downloads.stopRecording(recording.key);
        message = running
            ? tr('Gravação parada. Está em Transferências.')
            : tr('Gravação cancelada.');
      } else {
        // Margem: começa 1 min antes e acaba 3 min depois (atrasos).
        final now = _now();
        final start = onAir
            ? now
            : program.start.subtract(const Duration(minutes: 1));
        final error = await downloads.addRecording(
          channel: channel.entry,
          start: start,
          end: program.end.add(const Duration(minutes: 3)),
          programme: program.title,
        );
        message =
            error ??
            (onAir
                ? tr('A gravar "{0}" até ao fim.', [program.title])
                : Platform.isAndroid
                ? tr('Gravação agendada para as {0}. Pode fechar a app.', [
                    formatLocalTime(program.start),
                  ])
                : tr(
                    'Gravação agendada para as {0} (a app tem de estar aberta).',
                    [formatLocalTime(program.start)],
                  ));
      }
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(tr(message))));
      setState(() {});
    } else if (action == 'replay') {
      widget.onReplay?.call(context, channel, program);
    } else {
      final shift = library.epgShiftFor(channel.entry);
      final next = (shift + (action == 'later' ? 60 : -60)).clamp(-720, 720);
      await library.setEpgShift(channel.entry, next);
      if (mounted) setState(() {});
    }
  }

  KeyEventResult edgeKey(
    KeyEvent event, {
    required bool first,
    required bool last,
  }) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (last &&
        event.logicalKey == LogicalKeyboardKey.arrowRight &&
        canGoForward) {
      shiftWindow(1);
      return KeyEventResult.handled;
    }
    if (first &&
        event.logicalKey == LogicalKeyboardKey.arrowLeft &&
        canGoBack) {
      shiftWindow(-1);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Widget row(int index, double width) {
    final channel = widget.channels[index];
    final end = start.add(window);
    final visible = [
      for (final p in programsOf(channel))
        if (p.end.isAfter(start) && p.start.isBefore(end)) p,
    ];
    double px(DateTime a, DateTime b) =>
        width * b.difference(a).inSeconds / window.inSeconds;
    final cells = <Widget>[];
    // No canal inicial, o foco vai para o programa que está a dar.
    final onAirCell = visible.indexWhere((p) => p.isOnAir(_now()));
    final focusCell = onAirCell < 0 ? 0 : onAirCell;
    var cursor = start;
    for (var i = 0; i < visible.length; i++) {
      final p = visible[i];
      final from = p.start.isBefore(start) ? start : p.start;
      final to = p.end.isAfter(end) ? end : p.end;
      if (from.isAfter(cursor)) {
        cells.add(SizedBox(width: px(cursor, from)));
      }
      if (!to.isAfter(from)) continue;
      cells.add(
        SizedBox(
          key: ValueKey('$index|${p.start.millisecondsSinceEpoch}'),
          width: px(from, to),
          child: Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onKeyEvent: (_, e) =>
                edgeKey(e, first: i == 0, last: i == visible.length - 1),
            child: _ProgramCell(
              program: p,
              onAir: p.isOnAir(_now()),
              autofocus: index == focusRow && i == focusCell,
              onTap: () => showDetails(index, p),
            ),
          ),
        ),
      );
      cursor = to;
    }
    return SizedBox(
      height: rowHeight,
      child: Row(
        children: [
          SizedBox(
            width: nameWidth,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  if (channel.entry.logo.isNotEmpty) ...[
                    ChannelLogo(url: channel.entry.logo, size: 32),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Text(
                      '${index + 1}  ${channel.entry.title}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (cells.isEmpty)
            SizedBox(
              width: width,
              child: Focus(
                canRequestFocus: false,
                skipTraversal: true,
                onKeyEvent: (_, e) => edgeKey(e, first: true, last: true),
                child: _ProgramCell(
                  program: null,
                  onAir: false,
                  autofocus: index == focusRow,
                  onTap: () => widget.onPlay(context, index),
                ),
              ),
            )
          else
            ...cells,
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final times = [
      for (var i = 0; i < 4; i++) start.add(Duration(minutes: 30 * i)),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Guia de TV')),
        actions: [
          IconButton(
            tooltip: tr('Mais cedo'),
            onPressed: canGoBack ? () => shiftWindow(-1) : null,
            icon: const Icon(Icons.chevron_left),
          ),
          IconButton(
            tooltip: tr('Mais tarde'),
            onPressed: canGoForward ? () => shiftWindow(1) : null,
            icon: const Icon(Icons.chevron_right),
          ),
          IconButton(
            tooltip: tr('Atualizar guia'),
            onPressed: () => fetch(refresh: true),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: error != null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(error!),
                  const SizedBox(height: 12),
                  FilledButton(
                    autofocus: true,
                    onPressed: fetch,
                    child: Text(tr('Tentar outra vez')),
                  ),
                ],
              ),
            )
          : guide == null
          ? const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 12),
                  Text('A carregar o guia…'),
                ],
              ),
            )
          : LayoutBuilder(
              builder: (context, box) {
                final width = (box.maxWidth - nameWidth).clamp(
                  120.0,
                  double.infinity,
                );
                return Column(
                  children: [
                    SizedBox(
                      height: 36,
                      child: Row(
                        children: [
                          const SizedBox(width: nameWidth),
                          for (final t in times)
                            SizedBox(
                              width: width / 4,
                              child: Text(
                                formatLocalTime(t),
                                style: const TextStyle(
                                  color: Color(0xffff9800),
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: ListView.builder(
                        controller: scroll,
                        itemExtent: rowHeight,
                        itemCount: widget.channels.length,
                        itemBuilder: (context, index) => row(index, width),
                      ),
                    ),
                  ],
                );
              },
            ),
    );
  }
}

class _ProgramCell extends StatefulWidget {
  const _ProgramCell({
    required this.program,
    required this.onAir,
    required this.onTap,
    this.autofocus = false,
  });
  final bool autofocus;
  final EpgProgram? program;
  final bool onAir;
  final VoidCallback onTap;
  @override
  State<_ProgramCell> createState() => _ProgramCellState();
}

class _ProgramCellState extends State<_ProgramCell> {
  bool focused = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.program;
    return Padding(
      padding: const EdgeInsets.all(2),
      child: InkWell(
        autofocus: widget.autofocus,
        onTap: widget.onTap,
        onFocusChange: (f) => setState(() => focused = f),
        borderRadius: BorderRadius.circular(6),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: widget.onAir
                ? const Color(0xff1f2b4d)
                : const Color(0xff141b2e),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: focused ? Colors.white : Colors.transparent,
              width: 3,
            ),
          ),
          child: Text(
            p == null ? 'Sem informação do guia' : p.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              color: p == null ? Colors.white54 : Colors.white,
              fontWeight: widget.onAir ? FontWeight.w700 : FontWeight.w400,
            ),
          ),
        ),
      ),
    );
  }
}
