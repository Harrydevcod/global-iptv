import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'm3u.dart';
import 'search.dart';

/// Qualidade de um canal, deduzida do nome que o fornecedor lhe dá
/// ("SPORT TV 1 FHD", "RTP 1 HD", "TVI 4K", "Canal (SD)").
enum VideoTier {
  sd('SD', 1),
  hd('HD', 3),
  fhd('FHD', 4),
  uhd('4K', 5);

  const VideoTier(this.label, this.rank);
  final String label;

  /// Ordem para comparar; um canal sem marca vale 2 (entre SD e HD).
  final int rank;
}

const _unknownRank = 2;

final _tierTokens = <RegExp, VideoTier>{
  RegExp(r'\b(4k|uhd|2160p?|ultra ?hd)\b'): VideoTier.uhd,
  RegExp(r'\b(fhd|1080[pi]?|full ?hd)\b'): VideoTier.fhd,
  RegExp(r'\b(hd|720p?)\b'): VideoTier.hd,
  RegExp(r'\b(sd|576[pi]?|480p?)\b'): VideoTier.sd,
};

/// Marcas técnicas que não mudam o canal (só a forma como é emitido).
final _noise = RegExp(
  r'\b(hevc|h ?26[45]|x26[45]|avc|50 ?fps|60 ?fps|25 ?fps|hdr|raw|backup|'
  r'multi ?audio)\b',
);

/// Qualidade indicada no nome, ou `null` se o nome não diz.
VideoTier? tierOf(String title) {
  final text = normalizeForSearch(title);
  for (final entry in _tierTokens.entries) {
    if (entry.key.hasMatch(text)) return entry.value;
  }
  return null;
}

int _rankOf(PlaylistEntry e) => tierOf(e.title)?.rank ?? _unknownRank;

/// Nome do canal sem as marcas de qualidade: "PT| SPORT TV 1 FHD" e
/// "PT| Sport TV 1 HD" dão o mesmo valor.
String channelBaseName(String title) => _baseCache[title] ??= _baseName(title);

final _baseCache = <String, String>{};

String _baseName(String title) {
  if (_baseCache.length > 50000) _baseCache.clear();
  var text = normalizeForSearch(title);
  for (final token in _tierTokens.keys) {
    text = text.replaceAll(token, ' ');
  }
  text = text.replaceAll(_noise, ' ');
  return text
      .replaceAll(RegExp(r'[^a-z0-9|+]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

/// Versões do mesmo canal em [all] (o próprio incluído), da melhor para a
/// pior. Só junta canais com o mesmo nome-base e URL diferente.
List<PlaylistEntry> versionsOf(PlaylistEntry entry, List<PlaylistEntry> all) {
  final base = channelBaseName(entry.title);
  if (base.isEmpty) return [entry];
  final seen = <Uri>{entry.url};
  final list = [entry];
  for (final other in all) {
    if (seen.contains(other.url)) continue;
    if (channelBaseName(other.title) != base) continue;
    seen.add(other.url);
    list.add(other);
  }
  // Ordenação estável: em empate fica a ordem da lista (o escolhido 1.º).
  final indexed = list.indexed.toList()
    ..sort((a, b) {
      final byRank = _rankOf(b.$2).compareTo(_rankOf(a.$2));
      return byRank != 0 ? byRank : a.$1.compareTo(b.$1);
    });
  return [for (final (_, e) in indexed) e];
}

/// Como escolher a versão de um canal.
enum QualityMode {
  /// A melhor versão disponível; desce sozinho se a rede não aguentar.
  auto('Automática'),

  /// Sempre a versão escolhida na lista.
  chosen('Como escolhido'),

  /// Até HD: gasta menos dados e arranca mais depressa.
  saver('Poupar dados');

  const QualityMode(this.label);
  final String label;
}

/// Versão a tocar quando se escolhe [entry] na lista [all].
PlaylistEntry pickVersion(
  PlaylistEntry entry,
  List<PlaylistEntry> all,
  QualityMode mode,
) {
  if (mode == QualityMode.chosen) return entry;
  final versions = versionsOf(entry, all);
  if (versions.length < 2) return entry;
  if (mode == QualityMode.auto) return versions.first;
  // Poupar dados: a melhor até HD; se só houver FHD/4K, a mais leve.
  return versions.firstWhere(
    (v) => _rankOf(v) <= VideoTier.hd.rank,
    orElse: () => versions.last,
  );
}

/// Versão imediatamente pior que [playing] (rede fraca), ou `null`.
PlaylistEntry? lowerVersion(
  PlaylistEntry playing,
  PlaylistEntry chosen,
  List<PlaylistEntry> all,
) {
  final versions = versionsOf(chosen, all);
  final at = versions.indexWhere((v) => v.url == playing.url);
  if (at < 0 || at + 1 >= versions.length) return null;
  return versions[at + 1];
}

/// Atraso do direto em relação à emissão.
enum LatencyMode {
  /// Por omissão: reserva normal, mas se o atraso crescer (pausa, paragem,
  /// servidor que começa muito atrás) acelera devagar até ~10 s do direto.
  auto('Automático'),

  /// Reserva maior: menos paragens em redes instáveis (não mexe no atraso).
  normal('Estável'),

  /// Reserva curta e acelera até ao direto (desporto).
  low('Baixa latência');

  const LatencyMode(this.label);
  final String label;
}

/// Reserva (s) que o modo baixa latência tenta manter.
const lowLatencyTarget = 3.0;

/// Reserva (s) que o modo automático tenta manter.
const autoLatencyTarget = 10.0;

/// O que fazer com [ahead] segundos de vídeo em reserva no direto:
/// velocidade a usar e se deve saltar para o direto (voltar a ligar).
/// [auto]: alvo maior, aceleração suave (3 %) e só salta a partir de 45 s.
({double rate, bool jump}) latencyStep(
  double ahead,
  double rate, {
  bool auto = false,
}) {
  final target = auto ? autoLatencyTarget : lowLatencyTarget;
  final fast = auto ? 1.03 : 1.05;
  if (ahead >= (auto ? 45 : 15)) return (rate: 1.0, jump: true);
  if (ahead > target + (auto ? 5 : 2)) return (rate: fast, jump: false);
  if (ahead <= target) return (rate: 1.0, jump: false);
  return (rate: rate, jump: false); // Entre os dois: mantém.
}

/// Escolha de qualidade do aparelho (vale para todos os perfis).
class QualityPrefs extends ChangeNotifier {
  QualityPrefs({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();
  final FlutterSecureStorage _storage;
  static const _key = 'global_iptv_quality_v1';

  static const _latencyKey = 'global_iptv_latency_v1';

  QualityMode _mode = QualityMode.auto;
  LatencyMode _latency = LatencyMode.auto;
  Future<void>? _loading;

  QualityMode get mode => _mode;
  LatencyMode get latency => _latency;
  bool get lowLatency => _latency == LatencyMode.low;

  /// O leitor vigia o atraso do direto (automático ou baixa latência).
  bool get watchesLatency => _latency != LatencyMode.normal;

  /// HLS: variante a pedir ao mpv ("max" = melhor; "min" = poupar dados).
  String get hlsBitrate => _mode == QualityMode.saver ? 'min' : 'max';

  Future<void> load() => _loading ??= () async {
    try {
      final raw = await _storage.read(key: _key);
      final found = QualityMode.values.where((m) => m.name == raw);
      if (found.isNotEmpty && found.first != _mode) {
        _mode = found.first;
        notifyListeners();
      }
      final rawLatency = await _storage.read(key: _latencyKey);
      final latency = LatencyMode.values.where((m) => m.name == rawLatency);
      if (latency.isNotEmpty && latency.first != _latency) {
        _latency = latency.first;
        notifyListeners();
      }
    } catch (_) {
      // Sem armazenamento: fica Automática.
    }
  }();

  Future<void> setLatency(LatencyMode latency) async {
    _latency = latency;
    notifyListeners();
    try {
      await _storage.write(key: _latencyKey, value: latency.name);
    } catch (_) {}
  }

  Future<void> setMode(QualityMode mode) async {
    _mode = mode;
    notifyListeners();
    try {
      await _storage.write(key: _key, value: mode.name);
    } catch (_) {
      // Vale só nesta sessão.
    }
  }
}

final qualityPrefs = QualityPrefs();

/// Melhor qualidade de cada canal (pelo nome-base) numa lista de nomes.
/// Usado para o selo da lista: mostra a versão que a Automática vai tocar.
Map<String, VideoTier> bestTiers(Iterable<String> titles) {
  final best = <String, VideoTier>{};
  for (final title in titles) {
    final tier = tierOf(title);
    if (tier == null) continue;
    final base = channelBaseName(title);
    final known = best[base];
    if (known == null || tier.rank > known.rank) best[base] = tier;
  }
  return best;
}

/// Qualidade que vai tocar ao escolher [title] numa lista com [best].
VideoTier? playbackTier(
  String title,
  Map<String, VideoTier> best,
  QualityMode mode,
) {
  final own = tierOf(title);
  if (mode == QualityMode.chosen) return own;
  final top = best[channelBaseName(title)];
  if (mode == QualityMode.saver) {
    // Poupar dados fica em HD (ou no que o canal tiver abaixo disso).
    final tier = own ?? top;
    if (tier == null) return null;
    return tier.rank > VideoTier.hd.rank ? VideoTier.hd : tier;
  }
  if (own == null) return top;
  return top != null && top.rank > own.rank ? top : own;
}
