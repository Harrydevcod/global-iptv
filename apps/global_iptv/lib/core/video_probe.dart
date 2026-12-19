import 'dart:io';
import 'dart:typed_data';

import 'local_media.dart';

/// Lê o cabeçalho de um vídeo (MP4/MOV/M4V e MKV/WebM) para saber o
/// tamanho real da imagem, se é HDR, o codec e a duração, sem o abrir no
/// leitor. Lê no máximo alguns MB por ficheiro.
class ProbeResult {
  const ProbeResult({required this.quality, this.duration});
  final VideoQuality quality;
  final Duration? duration;
}

Future<ProbeResult?> probeVideo(String path) async {
  final ext = path.toLowerCase().split('.').last;
  RandomAccessFile? raf;
  try {
    raf = await File(path).open();
    if (ext == 'mkv' || ext == 'webm' || ext == 'mka') {
      return await _probeMkv(raf);
    }
    if (ext == 'mp4' || ext == 'm4v' || ext == 'mov' || ext == '3gp') {
      return await _probeMp4(raf);
    }
    return null;
  } catch (_) {
    return null;
  } finally {
    await raf?.close();
  }
}

// --- MP4 / MOV ---

const _maxMoov = 24 * 1024 * 1024;

Future<ProbeResult?> _probeMp4(RandomAccessFile raf) async {
  final length = await raf.length();
  var offset = 0;
  while (offset + 8 <= length) {
    await raf.setPosition(offset);
    final head = await raf.read(16);
    if (head.length < 8) return null;
    final bd = ByteData.sublistView(head);
    var size = bd.getUint32(0);
    final type = String.fromCharCodes(head.sublist(4, 8));
    var headerSize = 8;
    if (size == 1 && head.length >= 16) {
      size = bd.getUint64(8);
      headerSize = 16;
    } else if (size == 0) {
      size = length - offset;
    }
    if (size < headerSize) return null;
    if (type == 'moov') {
      if (size > _maxMoov) return null;
      await raf.setPosition(offset + headerSize);
      final moov = await raf.read(size - headerSize);
      return parseMoov(moov);
    }
    offset += size;
  }
  return null;
}

/// Lê largura/altura (tkhd), codec, HDR (colr nclx) e duração (mvhd).
ProbeResult? parseMoov(Uint8List moov) {
  final bd = ByteData.sublistView(moov);
  int? width, height;
  String? codec;
  var hdr = false, dv = false;
  Duration? duration;

  void walk(int start, int end) {
    var o = start;
    while (o + 8 <= end) {
      var size = bd.getUint32(o);
      final type = String.fromCharCodes(moov.sublist(o + 4, o + 8));
      var header = 8;
      if (size == 1 && o + 16 <= end) {
        size = bd.getUint64(o + 8);
        header = 16;
      } else if (size == 0) {
        size = end - o;
      }
      if (size < header || o + size > end) return;
      final body = o + header;
      switch (type) {
        case 'trak' || 'mdia' || 'minf' || 'stbl':
          walk(body, o + size);
        case 'stsd':
          // versão+flags (4) + número de entradas (4), depois as entradas.
          walk(body + 8, o + size);
        case 'mvhd':
          final version = moov[body];
          if (version == 1 && body + 32 <= end) {
            final scale = bd.getUint32(body + 20);
            final dur = bd.getUint64(body + 24);
            if (scale > 0) duration = Duration(seconds: dur ~/ scale);
          } else if (body + 20 <= end) {
            final scale = bd.getUint32(body + 12);
            final dur = bd.getUint32(body + 16);
            if (scale > 0) duration = Duration(seconds: dur ~/ scale);
          }
        case 'tkhd':
          // Largura e altura são os últimos 8 bytes (16.16 fixo).
          final w = bd.getUint32(o + size - 8) >> 16;
          final h = bd.getUint32(o + size - 4) >> 16;
          if (w > 0 && h > 0 && w * h > (width ?? 0) * (height ?? 0)) {
            width = w;
            height = h;
          }
        case 'hvc1' || 'hev1' || 'avc1' || 'avc3' || 'av01' || 'vp09':
          codec ??= switch (type) {
            'hvc1' || 'hev1' => 'HEVC',
            'avc1' || 'avc3' => 'H.264',
            'av01' => 'AV1',
            _ => 'VP9',
          };
          // Entrada de vídeo: 78 bytes fixos, depois caixas (colr, dvcC).
          walk(body + 78, o + size);
        case 'dvh1' || 'dvhe' || 'dvav' || 'dva1':
          dv = true;
          codec ??= 'HEVC';
          walk(body + 78, o + size);
        case 'dvcC' || 'dvvC':
          dv = true;
        case 'colr':
          if (body + 8 <= end &&
              String.fromCharCodes(moov.sublist(body, body + 4)) == 'nclx') {
            final transfer = bd.getUint16(body + 6);
            if (transfer == 16 || transfer == 18) hdr = true;
          }
      }
      o += size;
    }
  }

  walk(0, moov.length);
  if (width == null && codec == null && duration == null) return null;
  return ProbeResult(
    quality: VideoQuality(
      width: width,
      height: height,
      resolution: width != null && height != null
          ? VideoResolution.ofSize(width!, height!)
          : null,
      hdr: hdr && !dv,
      dolbyVision: dv,
      codec: codec,
    ),
    duration: duration,
  );
}

// --- Matroska (MKV / WebM) ---

const _mkvRead = 4 * 1024 * 1024;

Future<ProbeResult?> _probeMkv(RandomAccessFile raf) async {
  final data = await raf.read(_mkvRead);
  return parseMkv(data);
}

const _segment = 0x18538067;
const _info = 0x1549A966;
const _tracks = 0x1654AE6B;
const _trackEntry = 0xAE;
const _trackType = 0x83;
const _codecId = 0x86;
const _video = 0xE0;
const _pixelWidth = 0xB0;
const _pixelHeight = 0xBA;
const _colour = 0x55B0;
const _transfer = 0x55BA;
const _cluster = 0x1F43B675;
const _timecodeScale = 0x2AD7B1;
const _duration = 0x4489;
const _blockAddition = 0x41E4; // BlockAdditionMapping (Dolby Vision)

/// Lê os primeiros MB de um MKV: faixas de vídeo, HDR e duração.
ProbeResult? parseMkv(Uint8List data) {
  final bd = ByteData.sublistView(data);
  int? width, height;
  String? codec;
  var hdr = false, dv = false;
  var scale = 1000000;
  double? rawDuration;

  (int, int)? readId(int o) {
    if (o >= data.length) return null;
    final b = data[o];
    var len = 1;
    var mask = 0x80;
    while (len <= 4 && (b & mask) == 0) {
      mask >>= 1;
      len++;
    }
    if (len > 4 || o + len > data.length) return null;
    var id = 0;
    for (var i = 0; i < len; i++) {
      id = (id << 8) | data[o + i];
    }
    return (id, len);
  }

  (int, int)? readSize(int o) {
    if (o >= data.length) return null;
    final b = data[o];
    var len = 1;
    var mask = 0x80;
    while (len <= 8 && (b & mask) == 0) {
      mask >>= 1;
      len++;
    }
    if (len > 8 || o + len > data.length) return null;
    var value = b & (mask - 1);
    var allOnes = value == mask - 1;
    for (var i = 1; i < len; i++) {
      value = (value << 8) | data[o + i];
      if (data[o + i] != 0xFF) allOnes = false;
    }
    return (allOnes ? -1 : value, len);
  }

  int uint(int o, int size) {
    var v = 0;
    for (var i = 0; i < size && o + i < data.length; i++) {
      v = (v << 8) | data[o + i];
    }
    return v;
  }

  void walk(int start, int end, int depth, {Map<String, Object?>? track}) {
    var o = start;
    while (o < end) {
      final id = readId(o);
      if (id == null) return;
      final size = readSize(o + id.$2);
      if (size == null) return;
      final body = o + id.$2 + size.$2;
      final stop = size.$1 < 0 ? end : (body + size.$1).clamp(0, end);
      switch (id.$1) {
        case _cluster:
          return; // Daqui para a frente só há imagem e som.
        case _segment || _tracks || _info:
          walk(body, stop, depth + 1);
        case _timecodeScale:
          scale = uint(body, size.$1);
        case _duration:
          if (size.$1 == 4 && body + 4 <= data.length) {
            rawDuration = bd.getFloat32(body);
          } else if (size.$1 == 8 && body + 8 <= data.length) {
            rawDuration = bd.getFloat64(body);
          }
        case _trackEntry:
          final t = <String, Object?>{};
          walk(body, stop, depth + 1, track: t);
          if (t['type'] == 1) {
            final w = t['w'] as int?, h = t['h'] as int?;
            if (w != null &&
                h != null &&
                w * h > (width ?? 0) * (height ?? 0)) {
              width = w;
              height = h;
            }
            codec ??= t['codec'] as String?;
            if (t['hdr'] == true) hdr = true;
            if (t['dv'] == true) dv = true;
          }
        case _trackType when track != null:
          track['type'] = uint(body, size.$1);
        case _codecId when track != null:
          final c = String.fromCharCodes(
            data.sublist(body, stop),
          ).replaceAll('\u0000', '');
          track['codec'] = c.contains('HEVC')
              ? 'HEVC'
              : c.contains('AVC')
              ? 'H.264'
              : c.contains('AV1')
              ? 'AV1'
              : c.contains('VP9')
              ? 'VP9'
              : c.contains('VP8')
              ? 'VP8'
              : c.contains('MPEG4')
              ? 'XviD'
              : null;
        case _video when track != null:
          walk(body, stop, depth + 1, track: track);
        case _pixelWidth when track != null:
          track['w'] = uint(body, size.$1);
        case _pixelHeight when track != null:
          track['h'] = uint(body, size.$1);
        case _colour when track != null:
          walk(body, stop, depth + 1, track: track);
        case _transfer when track != null:
          final v = uint(body, size.$1);
          if (v == 16 || v == 18) track['hdr'] = true;
        case _blockAddition when track != null:
          track['dv'] = true;
      }
      if (size.$1 < 0) return;
      o = stop;
    }
  }

  walk(0, data.length, 0);
  if (width == null && codec == null) return null;
  final d = rawDuration;
  return ProbeResult(
    quality: VideoQuality(
      width: width,
      height: height,
      resolution: width != null && height != null
          ? VideoResolution.ofSize(width!, height!)
          : null,
      hdr: hdr && !dv,
      dolbyVision: dv,
      codec: codec,
    ),
    duration: d == null
        ? null
        : Duration(microseconds: (d * scale / 1000).round()),
  );
}
