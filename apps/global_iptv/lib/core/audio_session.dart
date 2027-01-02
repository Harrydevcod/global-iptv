import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';

import 'audio_prefs.dart';

/// Uma faixa (música) ou capítulo (audiolivro) na fila.
class AudioTrack {
  const AudioTrack({
    required this.path,
    required this.title,
    this.subtitle = '',
    this.cover,
    this.group = '',
    this.live = false,
    this.restricted = false,
    this.source = '',
    this.onProgress,
  });

  final String path;
  final String title;

  /// Artista/álbum ou nome do livro.
  final String subtitle;

  /// Imagem (capa da pasta, capa dentro do ficheiro ou do título).
  final String? cover;

  /// Álbum/livro de onde veio (para "A tocar de …").
  final String group;

  /// Fluxo em direto: pode atualizar o título enquanto toca.
  final bool live;

  /// Conteúdo sem classificação adequada para o perfil Crianças.
  final bool restricted;

  /// De onde veio: 'radio', 'podcast' ou vazio (conteúdo local).
  final String source;

  /// Progresso próprio de conteúdos que não pertencem à biblioteca local.
  final void Function(Duration position, Duration duration, bool done)?
  onProgress;
}

enum AudioRepeat { off, all, one }

/// O motor que toca; separado para os testes não precisarem do mpv.
abstract class AudioBackend {
  Stream<Duration> get position;
  Stream<Duration> get duration;
  Stream<bool> get playing;
  Stream<bool> get completed;
  Future<void> open(String path, {Duration start = Duration.zero});
  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration to);
  Future<void> setRate(double rate);

  /// Etiquetas do ficheiro (title, artist, album), se houver.
  Future<Map<String, String>> tags();
  Future<void> dispose();
}

class MpvAudioBackend implements AudioBackend {
  MpvAudioBackend()
    : _player = Player(
        configuration: const PlayerConfiguration(
          vo: 'null',
          title: 'GLOBAL IPTV',
          bufferSize: 16 * 1024 * 1024,
        ),
      ) {
    final native = _player.platform;
    if (native is NativePlayer) {
      unawaited(native.setProperty('vid', 'no'));
      // Áudio a velocidades diferentes sem voz de "esquilo".
      unawaited(native.setProperty('audio-pitch-correction', 'yes'));
    }
    unawaited(audioPrefs.attach(_player, music: true));
  }

  final Player _player;

  @override
  Stream<Duration> get position => _player.stream.position;
  @override
  Stream<Duration> get duration => _player.stream.duration;
  @override
  Stream<bool> get playing => _player.stream.playing;
  @override
  Stream<bool> get completed => _player.stream.completed;

  @override
  Future<void> open(String path, {Duration start = Duration.zero}) =>
      _player.open(Media(path, start: start > Duration.zero ? start : null));
  @override
  Future<void> play() => _player.play();
  @override
  Future<void> pause() => _player.pause();
  @override
  Future<void> seek(Duration to) => _player.seek(to);
  @override
  Future<void> setRate(double rate) => _player.setRate(rate);

  @override
  Future<Map<String, String>> tags() async {
    final native = _player.platform;
    if (native is! NativePlayer) return const {};
    // As etiquetas só existem depois de o ficheiro abrir: tenta até ~2 s.
    for (var i = 0; i < 10; i++) {
      try {
        final raw = await native.getProperty('metadata');
        final data = raw.trim().isEmpty ? null : jsonDecode(raw);
        if (data is Map && data.isNotEmpty) {
          final out = <String, String>{};
          for (final e in data.entries) {
            final k = '${e.key}'.toLowerCase();
            final v = '${e.value}'.trim();
            if (v.isNotEmpty &&
                const {'title', 'artist', 'album'}.contains(k)) {
              out[k] = v;
            }
          }
          return out;
        }
      } catch (_) {}
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    return const {};
  }

  @override
  Future<void> dispose() => _player.dispose();
}

/// Leitor de áudio da app (música e audiolivros), tipo Spotify: continua a
/// tocar enquanto se navega, com fila, aleatório, repetir, velocidade e
/// temporizador para dormir. Um só para a app toda ([audioSession]).
class AudioSession extends ChangeNotifier {
  AudioSession({AudioBackend Function()? backend, Random? random})
    : _makeBackend = backend ?? MpvAudioBackend.new,
      _random = random ?? Random();

  final AudioBackend Function() _makeBackend;
  final Random _random;
  AudioBackend? _backend;
  final _subs = <StreamSubscription<Object?>>[];

  List<AudioTrack> queue = const [];

  /// Ordem de tocar (índices da [queue]); baralhada no aleatório.
  List<int> _order = const [];
  int _at = 0;

  bool playing = false;
  Duration position = Duration.zero;
  Duration duration = Duration.zero;
  bool shuffle = false;
  AudioRepeat repeat = AudioRepeat.off;
  double speed = 1;

  /// Audiolivro: saltos de 30 s, velocidade e retoma no sítio.
  bool audiobook = false;

  /// Etiquetas lidas do ficheiro a tocar.
  Map<String, String> tags = const {};

  /// Temporizador: parar a esta hora, ou no fim da faixa/capítulo.
  DateTime? sleepAt;
  bool sleepAtEnd = false;
  Timer? _sleep;
  Timer? _metadataTimer;
  int _metadataGeneration = 0;
  bool _metadataReading = false;
  bool _currentCompleted = false;

  /// Guardar onde parou (liga ao "continuar a ver" do conteúdo local).
  void Function(String path, Duration position, Duration duration)? onProgress;
  DateTime _lastSave = DateTime.fromMillisecondsSinceEpoch(0);

  /// "Continuar a ouvir": chamado ao abrir e enquanto toca, também no rádio.
  void Function(
    AudioTrack track,
    Duration position,
    Duration duration,
    bool done,
    bool audiobook,
    List<AudioTrack> queue,
  )?
  onListen;

  /// Ao começar a tocar (a app usa para manter viva no Android).
  VoidCallback? onActive;

  bool get active => queue.isNotEmpty;
  int get index => _order.isEmpty ? 0 : _order[_at];
  AudioTrack? get current => queue.isEmpty ? null : queue[index];

  /// O que vem a seguir, pela ordem em que vai tocar.
  List<AudioTrack> get upNext => [
    for (final i in _order.skip(_at + 1)) queue[i],
  ];

  String get title => tags['title'] ?? current?.title ?? '';
  String get subtitle {
    final artist = tags['artist'];
    final album = tags['album'];
    if (artist != null && album != null) return '$artist   $album';
    return artist ?? current?.subtitle ?? '';
  }

  AudioBackend get _engine {
    final existing = _backend;
    if (existing != null) return existing;
    final b = _makeBackend();
    _subs.addAll([
      b.position.listen((p) {
        position = p;
        _maybeSave();
        notifyListeners();
      }),
      b.duration.listen((d) {
        duration = d;
        notifyListeners();
      }),
      b.playing.listen((p) {
        playing = p;
        notifyListeners();
      }),
      b.completed.listen((done) {
        if (done) unawaited(_finished());
      }),
    ]);
    return _backend = b;
  }

  /// Toca [tracks] a partir de [start] (e de [resume] dentro dela).
  Future<void> playQueue(
    List<AudioTrack> tracks,
    int start, {
    bool audiobook = false,
    Duration resume = Duration.zero,
  }) async {
    if (tracks.isEmpty) return;
    _saveNow();
    queue = List.unmodifiable(tracks);
    this.audiobook = audiobook;
    if (!audiobook && speed != 1) speed = 1;
    _order = List.generate(tracks.length, (i) => i);
    _at = start.clamp(0, tracks.length - 1);
    if (shuffle && !audiobook) _shuffleRest();
    await _open(resume);
  }

  Future<void> _open(Duration start) async {
    final track = current;
    if (track == null) return;
    _currentCompleted = false;
    _metadataTimer?.cancel();
    final generation = ++_metadataGeneration;
    tags = const {};
    position = start;
    duration = Duration.zero;
    notifyListeners();
    final e = _engine;
    await e.open(track.path, start: start);
    await e.setRate(speed);
    await e.play();
    onActive?.call();
    onListen?.call(track, start, Duration.zero, false, audiobook, queue);
    try {
      final read = await e.tags();
      if (generation != _metadataGeneration) return;
      tags = read;
    } catch (_) {}
    notifyListeners();
    if (track.live && generation == _metadataGeneration) {
      _metadataTimer = Timer.periodic(const Duration(seconds: 15), (_) async {
        if (_metadataReading) return;
        _metadataReading = true;
        try {
          final read = await e.tags();
          if (generation == _metadataGeneration && !mapEquals(tags, read)) {
            tags = read;
            notifyListeners();
          }
        } catch (_) {
          // Uma emissora pode não enviar metadados.
        } finally {
          _metadataReading = false;
        }
      });
    }
  }

  void _shuffleRest() {
    final playingNow = _order[_at];
    final rest = [
      for (final i in _order)
        if (i != playingNow) i,
    ]..shuffle(_random);
    _order = [playingNow, ...rest];
    _at = 0;
  }

  Future<void> toggle() async {
    if (!active) return;
    if (playing) {
      _saveNow();
      await _engine.pause();
    } else {
      await _engine.play();
    }
  }

  Future<void> next() async {
    if (!active) return;
    _saveNow(done: true);
    if (_at + 1 < _order.length) {
      _at++;
    } else if (repeat == AudioRepeat.all) {
      _at = 0;
    } else {
      return;
    }
    await _open(Duration.zero);
  }

  /// Volta ao início da faixa; se já estiver no início, à anterior.
  Future<void> previous() async {
    if (!active || current?.live == true) return;
    if (position > const Duration(seconds: 3) || _at == 0) {
      await seek(Duration.zero);
      return;
    }
    _saveNow();
    _at--;
    await _open(Duration.zero);
  }

  /// Saltar para uma faixa da fila (posição na [queue]).
  Future<void> jumpTo(int queueIndex) async {
    final i = _order.indexOf(queueIndex);
    if (i < 0) return;
    _saveNow();
    _at = i;
    await _open(Duration.zero);
  }

  Future<void> seek(Duration to) async {
    if (!active || current?.live == true) return;
    _currentCompleted = false;
    final max = duration > Duration.zero ? duration : to;
    final clamped = to < Duration.zero ? Duration.zero : (to > max ? max : to);
    position = clamped;
    notifyListeners();
    await _engine.seek(clamped);
  }

  Future<void> skip(Duration by) => seek(position + by);

  Future<void> setSpeed(double value) async {
    speed = value;
    notifyListeners();
    if (active) await _engine.setRate(value);
  }

  void toggleShuffle() {
    shuffle = !shuffle;
    if (_order.isNotEmpty) {
      if (shuffle) {
        _shuffleRest();
      } else {
        final now = _order[_at];
        _order = List.generate(queue.length, (i) => i);
        _at = now;
      }
    }
    notifyListeners();
  }

  void cycleRepeat() {
    repeat = AudioRepeat.values[(repeat.index + 1) % AudioRepeat.values.length];
    notifyListeners();
  }

  /// Temporizador para dormir: [after] (null desliga) ou fim da faixa.
  void setSleep({Duration? after, bool endOfTrack = false}) {
    _sleep?.cancel();
    sleepAtEnd = endOfTrack;
    sleepAt = after == null ? null : DateTime.now().add(after);
    if (after != null) {
      _sleep = Timer(after, () {
        sleepAt = null;
        unawaited(_pauseForSleep());
      });
    }
    notifyListeners();
  }

  Future<void> _pauseForSleep() async {
    _saveNow();
    if (active) await _engine.pause();
    notifyListeners();
  }

  Future<void> _finished() async {
    _currentCompleted = true;
    _saveNow(done: true);
    if (sleepAtEnd) {
      sleepAtEnd = false;
      notifyListeners();
      return;
    }
    if (repeat == AudioRepeat.one) {
      await _open(Duration.zero);
      return;
    }
    if (_at + 1 < _order.length || repeat == AudioRepeat.all) {
      await next();
    } else {
      playing = false;
      notifyListeners();
    }
  }

  void _maybeSave() {
    final now = DateTime.now();
    if (now.difference(_lastSave) < const Duration(seconds: 10)) return;
    _saveNow();
  }

  void _saveNow({bool done = false}) {
    final track = current;
    if (track == null) return;
    _lastSave = DateTime.now();
    final d = duration;
    onListen?.call(
      track,
      done ? d : position,
      d,
      done || _currentCompleted,
      audiobook,
      queue,
    );
    if (track.live) return;
    if (track.onProgress != null) {
      track.onProgress!(position, d, done || _currentCompleted);
      return;
    }
    if (track.restricted || onProgress == null || d <= Duration.zero) return;
    onProgress!(track.path, done ? d : position, d);
  }

  /// Fecha o leitor (botão ✕ da barra).
  Future<void> stop() async {
    _saveNow();
    _metadataGeneration++;
    _metadataTimer?.cancel();
    _sleep?.cancel();
    sleepAt = null;
    sleepAtEnd = false;
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    _subs.clear();
    final b = _backend;
    _backend = null;
    queue = const [];
    _order = const [];
    _at = 0;
    playing = false;
    position = Duration.zero;
    duration = Duration.zero;
    tags = const {};
    notifyListeners();
    if (b != null) await b.dispose();
  }
}

/// Letra sincronizada de um ficheiro `.lrc` ao lado da faixa.
class LyricLine {
  const LyricLine(this.at, this.text);
  final Duration at;
  final String text;
}

List<LyricLine> parseLrc(String text) {
  final out = <LyricLine>[];
  final time = RegExp(r'\[(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?\]');
  for (final raw in text.split(RegExp(r'\r?\n'))) {
    final stamps = time.allMatches(raw).toList();
    if (stamps.isEmpty) continue;
    final words = raw.substring(stamps.last.end).trim();
    for (final m in stamps) {
      final frac = m.group(3) ?? '0';
      final ms = int.parse(frac.padRight(3, '0').substring(0, 3));
      out.add(
        LyricLine(
          Duration(
            minutes: int.parse(m.group(1)!),
            seconds: int.parse(m.group(2)!),
            milliseconds: ms,
          ),
          words,
        ),
      );
    }
  }
  out.sort((a, b) => a.at.compareTo(b.at));
  return out;
}

/// Linha a mostrar em [position] (-1 antes da primeira).
int lyricIndexAt(List<LyricLine> lines, Duration position) {
  var found = -1;
  for (var i = 0; i < lines.length; i++) {
    if (lines[i].at <= position) {
      found = i;
    } else {
      break;
    }
  }
  return found;
}

/// Procura `faixa.lrc` ao lado do ficheiro.
Future<List<LyricLine>> lyricsFor(String audioPath) async {
  final dot = audioPath.lastIndexOf('.');
  if (dot <= 0) return const [];
  final file = File('${audioPath.substring(0, dot)}.lrc');
  try {
    if (!await file.exists()) return const [];
    return parseLrc(await file.readAsString());
  } catch (_) {
    return const [];
  }
}

final audioSession = AudioSession();
