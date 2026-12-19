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
