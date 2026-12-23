import 'dart:async';
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/audio_session.dart';
import '../l10n/strings.dart';
import 'sound_settings.dart';

String _time(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(h > 0 ? 2 : 1, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$s' : '$m:$s';
}

/// Capa quadrada de uma faixa (ou um quadro com nota musical).
class AudioCover extends StatelessWidget {
  const AudioCover({super.key, this.path, this.size, this.radius = 8});
  final String? path;
  final double? size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xff2b3a67), Color(0xff111827)],
        ),
      ),
      child: Icon(
        Icons.music_note,
        color: Colors.white54,
        size: (size ?? 200) * 0.4,
      ),
    );
    final p = path;
    final Widget image = p == null
        ? fallback
        : p.startsWith('http')
        ? Image.network(
            p,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => fallback,
          )
        : Image.file(
            File(p),
            fit: BoxFit.cover,
            cacheWidth: 720,
            errorBuilder: (_, _, _) => fallback,
          );
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(width: size, height: size, child: image),
    );
  }
}

/// Barra pequena em baixo enquanto toca (como no Spotify); toque abre o
/// ecrã "A tocar". Some quando não há nada na fila.
class AudioMiniBar extends StatelessWidget {
  const AudioMiniBar({super.key, AudioSession? session}) : _session = session;
  final AudioSession? _session;

  @override
  Widget build(BuildContext context) {
    final s = _session ?? audioSession;
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        final track = s.current;
        if (track == null) return const SizedBox.shrink();
        final fraction = s.duration.inMilliseconds <= 0
            ? 0.0
            : (s.position.inMilliseconds / s.duration.inMilliseconds).clamp(
                0.0,
                1.0,
              );
        return SafeArea(
          top: false,
          child: Material(
            color: const Color(0xff1b2236),
            child: InkWell(
              key: const Key('audio-mini'),
              onTap: () =>
                  unawaited(NowPlayingScreen.open(context, session: s)),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!track.live)
                    LinearProgressIndicator(
                      value: fraction,
                      minHeight: 2,
                      backgroundColor: Colors.white12,
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
                    child: Row(
                      children: [
                        AudioCover(path: track.cover, size: 44, radius: 6),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                s.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                s.subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white60,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (!track.live)
                          IconButton(
                            key: const Key('audio-mini-anterior'),
                            tooltip: tr('Anterior'),
                            onPressed: () => unawaited(s.previous()),
                            icon: const Icon(Icons.skip_previous),
                          ),
                        IconButton(
                          key: const Key('audio-mini-tocar'),
                          tooltip: s.playing ? tr('Pausa') : tr('Tocar'),
                          onPressed: () => unawaited(s.toggle()),
                          icon: Icon(
                            s.playing ? Icons.pause : Icons.play_arrow,
                            size: 30,
                          ),
                        ),
                        if (!track.live)
                          IconButton(
                            key: const Key('audio-mini-seguinte'),
                            tooltip: tr('Seguinte'),
                            onPressed: () => unawaited(s.next()),
                            icon: const Icon(Icons.skip_next),
                          ),
                        IconButton(
                          key: const Key('audio-mini-fechar'),
                          tooltip: tr('Fechar'),
                          onPressed: () => unawaited(s.stop()),
                          icon: const Icon(Icons.close, size: 20),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Ecrã "A tocar": capa grande com o fundo na cor dela, barra de tempo,
/// controlos, fila, letra (.lrc), velocidade e temporizador.
class NowPlayingScreen extends StatefulWidget {
  const NowPlayingScreen({super.key, AudioSession? session})
    : _session = session;
  final AudioSession? _session;

  static Future<void> open(BuildContext context, {AudioSession? session}) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => NowPlayingScreen(session: session),
        ),
      );

  @override
  State<NowPlayingScreen> createState() => _NowPlayingScreenState();
}

class _NowPlayingScreenState extends State<NowPlayingScreen> {
  AudioSession get s => widget._session ?? audioSession;

  /// 'fila' ou 'letra' no painel ao lado/em baixo.
  String panel = 'fila';
  Duration? dragging;
  final _colors = <String, Color>{};
  String? _coverAsked;
  String? _lyricsOf;
  List<LyricLine> lyrics = const [];

  @override
  void initState() {
    super.initState();
    s.addListener(_changed);
    _changed();
  }

  @override
  void dispose() {
    s.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    final track = s.current;
    if (track == null) {
      if (mounted && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
      return;
    }
    final cover = track.cover;
    if (cover != null && cover != _coverAsked && !cover.startsWith('http')) {
      _coverAsked = cover;
      unawaited(_tint(cover));
    }
    if (track.path != _lyricsOf) {
      _lyricsOf = track.path;
      lyrics = const [];
      unawaited(
        lyricsFor(track.path).then((l) {
          if (mounted && _lyricsOf == track.path) setState(() => lyrics = l);
        }),
      );
    }
  }

  Future<void> _tint(String cover) async {
    try {
      final scheme = await ColorScheme.fromImageProvider(
        provider: ResizeImage(FileImage(File(cover)), width: 64, height: 64),
        brightness: Brightness.dark,
      );
      if (mounted) setState(() => _colors[cover] = scheme.primaryContainer);
    } catch (_) {}
  }

  Color get tint => _colors[s.current?.cover ?? ''] ?? const Color(0xff2b3a67);

  Future<void> chooseSpeed() async {
    final v = await showDialog<double>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(tr('Velocidade')),
        children: [
          for (final v in const [0.75, 1.0, 1.1, 1.25, 1.5, 1.75, 2.0])
            RadioMenuButton<double>(
              key: ValueKey('audio-velocidade-$v'),
              value: v,
              groupValue: s.speed,
              onChanged: (_) => Navigator.pop(context, v),
              child: Text('${v}x'),
            ),
        ],
      ),
    );
    if (v != null) await s.setSpeed(v);
  }

  Future<void> chooseSleep() async {
    final v = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(tr('Temporizador')),
        children: [
          for (final m in const [5, 15, 30, 45, 60])
            ListTile(
              key: ValueKey('audio-dormir-$m'),
              title: Text(tr('{0} min', [m])),
              onTap: () => Navigator.pop(context, '$m'),
            ),
          ListTile(
            key: const Key('audio-dormir-fim'),
            title: Text(
              s.audiobook ? tr('No fim do capítulo') : tr('No fim da faixa'),
            ),
            onTap: () => Navigator.pop(context, 'fim'),
          ),
          if (s.sleepAt != null || s.sleepAtEnd)
            ListTile(
              key: const Key('audio-dormir-desligar'),
              leading: const Icon(Icons.timer_off_outlined),
              title: Text(tr('Desligar temporizador')),
              onTap: () => Navigator.pop(context, 'off'),
            ),
        ],
      ),
    );
    if (v == null) return;
    if (v == 'off') {
      s.setSleep();
    } else if (v == 'fim') {
      s.setSleep(endOfTrack: true);
    } else {
      s.setSleep(after: Duration(minutes: int.parse(v)));
    }
  }

  String? sleepLabel() {
    if (s.sleepAtEnd) return tr('fim');
    final at = s.sleepAt;
    if (at == null) return null;
    final left = at.difference(DateTime.now());
    return tr('{0} min', [(left.inSeconds / 60).ceil().clamp(1, 999)]);
  }

  Widget seekBar() {
    if (s.current?.live == true) {
      return Center(
        child: Text(
          tr('EM DIRETO'),
          key: const Key('audio-em-direto'),
          style: const TextStyle(color: Colors.white70, letterSpacing: 1.2),
        ),
      );
    }
    final total = s.duration;
    final pos = dragging ?? s.position;
    final max = total.inMilliseconds.toDouble();
    return Column(
      children: [
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 4,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
            activeTrackColor: Colors.white,
            inactiveTrackColor: Colors.white24,
            thumbColor: Colors.white,
          ),
          child: Slider(
            key: const Key('audio-tempo'),
            value: max <= 0
                ? 0
                : pos.inMilliseconds.clamp(0, max.toInt()).toDouble(),
            max: max <= 0 ? 1 : max,
            onChanged: max <= 0
                ? null
                : (v) => setState(
                    () => dragging = Duration(milliseconds: v.round()),
                  ),
            onChangeEnd: (v) {
              setState(() => dragging = null);
              unawaited(s.seek(Duration(milliseconds: v.round())));
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: Row(
            children: [
              Text(_time(pos), style: const TextStyle(color: Colors.white70)),
              const Spacer(),
              Text(
                total <= Duration.zero ? '--:--' : '-${_time(total - pos)}',
                style: const TextStyle(color: Colors.white70),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget controls() {
    const accent = Color(0xffff9800);
    final book = s.audiobook;
    final live = s.current?.live == true;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        if (live)
          const SizedBox.shrink()
        else if (book)
          IconButton(
            key: const Key('audio-recuar'),
            tooltip: tr('Recuar 30 s'),
            iconSize: 32,
            onPressed: () => unawaited(s.skip(const Duration(seconds: -30))),
            icon: const Icon(Icons.replay_30),
          )
        else
          IconButton(
            key: const Key('audio-aleatorio'),
            tooltip: tr('Aleatório'),
            onPressed: s.toggleShuffle,
            icon: Icon(
              Icons.shuffle,
              color: s.shuffle ? accent : Colors.white70,
            ),
          ),
        if (!live)
          IconButton(
            key: const Key('audio-anterior'),
            tooltip: tr('Anterior'),
            iconSize: 40,
            onPressed: () => unawaited(s.previous()),
            icon: const Icon(Icons.skip_previous),
          ),
        SizedBox(
          width: 72,
          height: 72,
          child: FilledButton(
            key: const Key('audio-tocar'),
            autofocus: true,
            style: FilledButton.styleFrom(
              shape: const CircleBorder(),
              padding: EdgeInsets.zero,
              backgroundColor: Colors.white,
              foregroundColor: Colors.black,
            ),
            onPressed: () => unawaited(s.toggle()),
            child: Icon(s.playing ? Icons.pause : Icons.play_arrow, size: 40),
          ),
        ),
        if (!live)
          IconButton(
            key: const Key('audio-seguinte'),
            tooltip: tr('Seguinte'),
            iconSize: 40,
            onPressed: () => unawaited(s.next()),
            icon: const Icon(Icons.skip_next),
          ),
        if (live)
          const SizedBox.shrink()
        else if (book)
          IconButton(
            key: const Key('audio-avancar'),
            tooltip: tr('Avançar 30 s'),
            iconSize: 32,
            onPressed: () => unawaited(s.skip(const Duration(seconds: 30))),
            icon: const Icon(Icons.forward_30),
          )
        else
          IconButton(
            key: const Key('audio-repetir'),
            tooltip: tr('Repetir'),
            onPressed: s.cycleRepeat,
            icon: Icon(
              s.repeat == AudioRepeat.one ? Icons.repeat_one : Icons.repeat,
              color: s.repeat == AudioRepeat.off ? Colors.white70 : accent,
            ),
          ),
      ],
    );
  }

  Widget extras() {
    final sleep = sleepLabel();
    final live = s.current?.live == true;
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: [
        if (!live)
          ActionChip(
            key: const Key('audio-velocidade'),
            avatar: const Icon(Icons.speed, size: 18),
            label: Text('${s.speed}x'),
            onPressed: () => unawaited(chooseSpeed()),
          ),
        ActionChip(
          key: const Key('audio-dormir'),
          avatar: Icon(
            sleep == null ? Icons.bedtime_outlined : Icons.bedtime,
            size: 18,
          ),
          label: Text(sleep ?? tr('Temporizador')),
          onPressed: () => unawaited(chooseSleep()),
        ),
        ActionChip(
          key: const Key('audio-som'),
          avatar: const Icon(Icons.equalizer, size: 18),
          label: Text(tr('Equalizador')),
          onPressed: () => unawaited(showMusicSoundSheet(context)),
        ),
        ChoiceChip(
          key: const Key('audio-ver-fila'),
          avatar: const Icon(Icons.queue_music, size: 18),
          label: Text(tr('A seguir')),
          selected: panel == 'fila',
          onSelected: (_) => setState(() => panel = 'fila'),
        ),
        if (!live)
          ChoiceChip(
            key: const Key('audio-ver-letra'),
            avatar: const Icon(Icons.lyrics_outlined, size: 18),
            label: Text(tr('Letra')),
            selected: panel == 'letra',
            onSelected: (_) => setState(() => panel = 'letra'),
          ),
      ],
    );
  }

  Widget queuePanel() {
    final next = s.upNext;
    if (next.isEmpty) {
      return Center(
        child: Text(
          tr('Nada a seguir.'),
          style: const TextStyle(color: Colors.white60),
        ),
      );
    }
    return ListView.builder(
      itemCount: next.length,
      itemBuilder: (context, i) {
        final t = next[i];
        return ListTile(
          key: ValueKey('audio-fila-$i'),
          dense: true,
          leading: AudioCover(path: t.cover, size: 40, radius: 4),
          title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(
            t.subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          onTap: () => unawaited(s.jumpTo(s.queue.indexOf(t))),
        );
      },
    );
  }

  Widget lyricsPanel() {
    if (lyrics.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            tr(
              'Sem letra. Ponha um ficheiro .lrc com o mesmo nome da faixa ao lado dela.',
            ),
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white60),
          ),
        ),
      );
    }
    final at = lyricIndexAt(lyrics, s.position);
    return ListView.builder(
      itemCount: lyrics.length,
      itemBuilder: (context, i) {
        final line = lyrics[i];
        final now = i == at;
        return InkWell(
          onTap: () => unawaited(s.seek(line.at)),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
            child: Text(
              line.text.isEmpty ? '♪' : line.text,
              style: TextStyle(
                fontSize: now ? 22 : 18,
                fontWeight: now ? FontWeight.w800 : FontWeight.w600,
                color: now ? Colors.white : Colors.white38,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget titleBlock() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          s.title,
          key: const Key('audio-titulo'),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Text(
          s.subtitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Colors.white70, fontSize: 16),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.space): () =>
            unawaited(s.toggle()),
        const SingleActivator(LogicalKeyboardKey.mediaPlayPause): () =>
            unawaited(s.toggle()),
        const SingleActivator(
          LogicalKeyboardKey.arrowRight,
          control: true,
        ): () =>
            unawaited(s.next()),
        const SingleActivator(
          LogicalKeyboardKey.arrowLeft,
          control: true,
        ): () =>
            unawaited(s.previous()),
        const SingleActivator(LogicalKeyboardKey.mediaTrackNext): () =>
            unawaited(s.next()),
        const SingleActivator(LogicalKeyboardKey.mediaTrackPrevious): () =>
            unawaited(s.previous()),
      },
      child: ListenableBuilder(
        listenable: s,
        builder: (context, _) {
          final track = s.current;
          if (track == null) return const Scaffold();
          final wide = MediaQuery.sizeOf(context).width >= 900;
          final panelBody = panel == 'letra' ? lyricsPanel() : queuePanel();
          final player = Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              titleBlock(),
              const SizedBox(height: 8),
              seekBar(),
              const SizedBox(height: 4),
              controls(),
              const SizedBox(height: 14),
              extras(),
            ],
          );
          return Scaffold(
            backgroundColor: Colors.black,
            appBar: AppBar(
              backgroundColor: Colors.transparent,
              leading: IconButton(
                tooltip: tr('Voltar'),
                icon: const Icon(Icons.keyboard_arrow_down, size: 32),
                onPressed: () => Navigator.of(context).pop(),
              ),
              centerTitle: true,
              title: Column(
                children: [
                  Text(
                    s.audiobook ? tr('A OUVIR') : tr('A TOCAR DE'),
                    style: const TextStyle(fontSize: 11, letterSpacing: 1.2),
                  ),
                  Text(
                    track.group,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            extendBodyBehindAppBar: true,
            body: AnimatedContainer(
              duration: const Duration(milliseconds: 600),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [tint, const Color(0xff0b0f19)],
                ),
              ),
              child: SafeArea(
                child: wide
                    ? Padding(
                        padding: const EdgeInsets.fromLTRB(32, 64, 32, 24),
                        child: Row(
                          children: [
                            Expanded(
                              flex: 5,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Flexible(
                                    child: AspectRatio(
                                      aspectRatio: 1,
                                      child: AudioCover(
                                        path: track.cover,
                                        radius: 12,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 20),
                                  player,
                                ],
                              ),
                            ),
                            const SizedBox(width: 32),
                            Expanded(
                              flex: 4,
                              child: Material(
                                color: Colors.black26,
                                borderRadius: BorderRadius.circular(12),
                                clipBehavior: Clip.antiAlias,
                                child: panelBody,
                              ),
                            ),
                          ],
                        ),
                      )
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(0, 64, 0, 24),
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 28),
                            child: AspectRatio(
                              aspectRatio: 1,
                              child: AudioCover(path: track.cover, radius: 12),
                            ),
                          ),
                          const SizedBox(height: 20),
                          player,
                          const SizedBox(height: 12),
                          SizedBox(
                            height: 360,
                            child: Material(
                              type: MaterialType.transparency,
                              child: panelBody,
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          );
        },
      ),
    );
  }
}
