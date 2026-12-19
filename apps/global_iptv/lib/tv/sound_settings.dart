import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../core/audio_prefs.dart';
import '../l10n/strings.dart';

String _db(double v) => '${v > 0 ? '+' : ''}${v.toStringAsFixed(0)} dB';

/// Ajustes do som: predefinições, graves, agudos, diálogos e modo noite.
/// Mudam logo no que está a tocar.
class SoundPanel extends StatelessWidget {
  const SoundPanel({super.key, AudioPrefs? prefs}) : _prefs = prefs;
  final AudioPrefs? _prefs;

  @override
  Widget build(BuildContext context) {
    final p = _prefs ?? audioPrefs;
    return ListenableBuilder(
      listenable: p,
      builder: (context, _) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilterNotice(prefs: p),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final preset in SoundPreset.values)
                  if (preset != SoundPreset.custom ||
                      p.preset == SoundPreset.custom)
                    ChoiceChip(
                      key: ValueKey('som-${preset.name}'),
                      label: Text(tr(preset.label)),
                      selected: p.preset == preset,
                      onSelected: (_) => p.choose(preset),
                    ),
              ],
            ),
          ),
          ListTile(
            dense: true,
            leading: const Icon(Icons.speaker),
            title: Text(tr('Graves')),
            trailing: Text(_db(p.bass)),
          ),
          Slider(
            key: const Key('som-graves'),
            value: p.bass,
            min: -6,
            max: 12,
            divisions: 18,
            label: _db(p.bass),
            onChanged: (v) => p.set(bass: v),
          ),
          ListTile(
            dense: true,
            leading: const Icon(Icons.graphic_eq),
            title: Text(tr('Agudos')),
            trailing: Text(_db(p.treble)),
          ),
          Slider(
            key: const Key('som-agudos'),
            value: p.treble,
            min: -6,
            max: 8,
            divisions: 14,
            label: _db(p.treble),
            onChanged: (v) => p.set(treble: v),
          ),
          SwitchListTile(
            key: const Key('som-dialogos'),
            secondary: const Icon(Icons.record_voice_over_outlined),
            title: Text(tr('Diálogos mais audíveis')),
            subtitle: Text(tr('Sobe as partes baixas; menos mexer no volume')),
            value: p.loud,
            onChanged: (v) => p.set(loud: v),
          ),
          SwitchListTile(
            key: const Key('som-noite'),
            secondary: const Icon(Icons.nights_stay_outlined),
            title: Text(tr('Modo noite')),
            subtitle: Text(tr('Baixa os estrondos e as explosões')),
            value: p.night,
            onChanged: (v) => p.set(night: v),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Text(
              tr(
                'Filmes em 5.1: os graves do canal de efeitos (LFE) entram sempre na mistura para 2 colunas ou auscultadores.',
              ),
              style: const TextStyle(color: Colors.white60, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}

/// Folha com os ajustes do som (leitor de vídeo e ecrã "A tocar").
Future<void> showSoundSheet(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (context) => SafeArea(
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              tr('Som'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          const SoundPanel(),
        ],
      ),
    ),
  ),
);

/// Equalizador do leitor de música (6 bandas, como no Spotify), volume
/// igual entre faixas e, no PC, som em modo exclusivo.
class MusicSoundPanel extends StatelessWidget {
  const MusicSoundPanel({super.key, AudioPrefs? prefs, this.windows})
    : _prefs = prefs;
  final AudioPrefs? _prefs;

  /// Mostrar o modo exclusivo (só no PC Windows; null = este aparelho).
  final bool? windows;

  @override
  Widget build(BuildContext context) {
    final p = _prefs ?? audioPrefs;
    final showExclusive = windows ?? Platform.isWindows;
    return ListenableBuilder(
      listenable: p,
      builder: (context, _) {
        final on = p.musicEq != MusicEq.off;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FilterNotice(prefs: p),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final eq in MusicEq.values)
                    if (eq != MusicEq.custom || p.musicEq == MusicEq.custom)
                      ChoiceChip(
                        key: ValueKey('eq-${eq.name}'),
                        label: Text(tr(eq.label)),
                        selected: p.musicEq == eq,
                        onSelected: (_) => p.chooseEq(eq),
                      ),
                ],
              ),
            ),
            SizedBox(
              height: 200,
              child: Row(
                children: [
                  for (final (i, hz) in eqBands.indexed)
                    Expanded(
                      child: Column(
                        children: [
                          Text(
                            '${p.bands[i] > 0 ? '+' : ''}'
                            '${p.bands[i].toStringAsFixed(0)}',
                            style: TextStyle(
                              fontSize: 12,
                              color: on ? Colors.white : Colors.white38,
                            ),
                          ),
                          Expanded(
                            child: RotatedBox(
                              quarterTurns: 3,
                              child: Slider(
                                key: ValueKey('eq-banda-$i'),
                                value: p.bands[i],
                                min: -12,
                                max: 12,
                                divisions: 24,
                                onChanged: (v) => p.setBand(i, v),
                              ),
                            ),
                          ),
                          Text(
                            eqBandLabel(hz),
                            style: const TextStyle(
                              fontSize: 11,
                              color: Colors.white60,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            SwitchListTile(
              key: const Key('som-normalizar'),
              secondary: const Icon(Icons.volume_up_outlined),
              title: Text(tr('Volume igual entre faixas')),
              subtitle: Text(
                tr('Usa as etiquetas ReplayGain dos ficheiros, quando existem'),
              ),
              value: p.normalize,
              onChanged: (v) => p.setMusic(normalize: v),
            ),
            if (showExclusive)
              SwitchListTile(
                key: const Key('som-exclusivo'),
                secondary: const Icon(Icons.high_quality_outlined),
                title: Text(tr('Som direto à placa (modo exclusivo)')),
                subtitle: Text(
                  tr(
                    'Sem o misturador do Windows: melhor qualidade, mas as outras apps ficam sem som enquanto toca',
                  ),
                ),
                value: p.exclusive,
                onChanged: (v) => p.setMusic(exclusive: v),
              ),
            ExpansionTile(
              key: const Key('som-gerais'),
              leading: const Icon(Icons.tune),
              title: Text(tr('Graves, agudos e diálogos (toda a app)')),
              subtitle: Text(tr(p.preset.label)),
              children: [SoundPanel(prefs: p)],
            ),
          ],
        );
      },
    );
  }
}

/// Folha do som no ecrã "A tocar".
Future<void> showMusicSoundSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(
                  tr('Equalizador'),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              const MusicSoundPanel(),
            ],
          ),
        ),
      ),
    );

/// Aviso quando o leitor deste aparelho não tem os filtros de som.
class FilterNotice extends StatelessWidget {
  const FilterNotice({super.key, required this.prefs});
  final AudioPrefs prefs;

  @override
  Widget build(BuildContext context) {
    if (prefs.available == null || prefs.supported) {
      return const SizedBox.shrink();
    }
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      key: const Key('som-sem-filtros'),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, size: 18, color: scheme.tertiary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              tr(
                'O leitor deste aparelho não tem os filtros de graves e '
                'equalizador. O som toca sem efeitos, mas os graves do 5.1 '
                'continuam na mistura.',
              ),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}
