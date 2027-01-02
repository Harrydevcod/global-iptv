// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../subtitles/subtitle_file.dart';
import '../core/audio_prefs.dart';
import '../l10n/strings.dart';
import 'brand.dart';

/// Proporção da imagem escolhida pelo cliente (guardada por canal).
enum AspectMode {
  fit('Ajustar', BoxFit.contain, null),
  fill('Preencher', BoxFit.cover, null),
  wide('16:9', BoxFit.fill, 16 / 9),
  classic('4:3', BoxFit.fill, 4 / 3);

  const AspectMode(this.label, this.boxFit, this.ratio);
  final String label;
  final BoxFit boxFit;

  /// Proporção forçada; null usa a da emissão.
  final double? ratio;

  static AspectMode fromName(String? name) =>
      values.where((m) => m.name == name).firstOrNull ?? fit;
}

/// Parte do painel aberta por um botão da barra de baixo do leitor.
enum OptionsSection { audio, subtitles }

/// Painel lateral do leitor (seta direita): áudio, legendas, proporção e
/// favorito. O vídeo continua por trás; voltar fecha o painel.
class PlayerOptionsPanel extends StatelessWidget {
  const PlayerOptionsPanel({
    super.key,
    required this.audio,
    required this.audioSelected,
    required this.onAudio,
    required this.subtitles,
    required this.subtitleSelected,
    required this.onSubtitle,
    required this.aspect,
    required this.onAspect,
    required this.onClose,
    this.isFavorite,
    this.onFavorite,
    this.onImportSubtitle,
    this.onSearchSubtitle,
    this.onTranslateSubtitle,
    this.subtitleDelay = 0,
    this.onSubtitleDelay,
    this.onPictureInPicture,
    this.onMultiView,
    this.onOtherMonitor,
    this.onStats,
    this.onCast,
    this.onGoLive,
    this.onRecord,
    this.recordingLabel,
    this.castingTo,
    this.onStopCast,
    this.onSound,
    this.pipTitle = 'Imagem sobre imagem',
    this.pipHint = 'Também entra sozinho ao sair da app',
    this.only,
  });

  /// Mostra só esta parte (botões Áudio / Legendas da barra); null = tudo.
  final OptionsSection? only;

  /// Ajustes do som: graves, equalizador (null esconde).
  final VoidCallback? onSound;

  /// "Enviar para a TV" (DLNA/Chromecast; null esconde).
  final VoidCallback? onCast;

  /// Direto: volta a ligar no ponto mais recente (null esconde).
  final VoidCallback? onGoLive;

  /// Direto: gravar este canal (null esconde) e o estado da gravação
  /// (ex.: "A gravar até 21:30"; null = não está a gravar).
  final VoidCallback? onRecord;
  final String? recordingLabel;

  /// Nome da TV que está a tocar (null = toca aqui) e "Ver aqui".
  final String? castingTo;
  final VoidCallback? onStopCast;

  /// Mostra/esconde as estatísticas do vídeo (null esconde).
  final VoidCallback? onStats;

  /// PC: abre este canal numa janela noutro monitor (null esconde).
  final VoidCallback? onOtherMonitor;

  /// Multiview: vários canais ao mesmo tempo (null esconde).
  final VoidCallback? onMultiView;

  /// Texto da opção de janela pequena (no PC: mini-leitor).
  final String pipTitle, pipHint;

  /// "Imagem sobre imagem" (só Android com PiP; null esconde).
  final VoidCallback? onPictureInPicture;

  /// "Importar ficheiro…" (.srt/.vtt) e "Procurar online…".
  final VoidCallback? onImportSubtitle;
  final VoidCallback? onSearchSubtitle;

  /// Traduz a última legenda importada/descarregada (null esconde).
  final VoidCallback? onTranslateSubtitle;

  /// Atraso da legenda em segundos (positivo = aparece mais tarde).
  final double subtitleDelay;
  final ValueChanged<double>? onSubtitleDelay;

  /// Nomes das faixas de áudio da emissão e a escolhida (-1 = automática).
  final List<String> audio;
  final int audioSelected;
  final ValueChanged<int> onAudio;

  /// Faixas de legendas (sem "Desligadas") e a escolhida (-1 = desligadas).
  final List<String> subtitles;
  final int subtitleSelected;
  final ValueChanged<int> onSubtitle;

  final AspectMode aspect;
  final ValueChanged<AspectMode> onAspect;

  /// Null esconde a opção (ex.: filmes sem lista de canais).
  final bool? isFavorite;
  final VoidCallback? onFavorite;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    var first = true;
    Widget option(String label, bool selected, VoidCallback onTap) {
      final autofocus = first;
      first = false;
      return ListTile(
        dense: true,
        autofocus: autofocus,
        selected: selected,
        leading: Icon(
          selected ? Icons.radio_button_checked : Icons.radio_button_off,
          size: 20,
        ),
        title: Text(tr(label)),
        onTap: onTap,
      );
    }

    Widget header(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        tr(text),
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: Brand.accent,
        ),
      ),
    );

    Widget note(String text) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Text(tr(text), style: const TextStyle(color: Colors.white60)),
    );

    final audioPart = <Widget>[
      header('Áudio'),
      if (audio.length < 2)
        note(audio.isEmpty ? 'Faixa única' : audio.first)
      else
        for (var i = 0; i < audio.length; i++)
          option(audio[i], i == audioSelected, () => onAudio(i)),
    ];
    final subtitlePart = <Widget>[
      header('Legendas'),
      option('Desligadas', subtitleSelected < 0, () => onSubtitle(-1)),
      for (var i = 0; i < subtitles.length; i++)
        option(subtitles[i], i == subtitleSelected, () => onSubtitle(i)),
      if (onImportSubtitle != null)
        ListTile(
          dense: true,
          leading: const Icon(Icons.file_open_outlined, size: 20),
          title: Text(tr('Importar ficheiro (.srt, .vtt)')),
          onTap: onImportSubtitle,
        ),
      if (onSearchSubtitle != null)
        ListTile(
          dense: true,
          leading: const Icon(Icons.travel_explore, size: 20),
          title: Text(tr('Procurar legendas online')),
          onTap: onSearchSubtitle,
        ),
      if (onTranslateSubtitle != null)
        ListTile(
          dense: true,
          leading: const Icon(Icons.translate, size: 20),
          title: Text(tr('Traduzir para português')),
          onTap: onTranslateSubtitle,
        ),
      if (subtitleSelected >= 0 && onSubtitleDelay != null) ...[
        header('Sincronizar legenda'),
        note(formatDelay(subtitleDelay)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (final step in const [-0.5, -0.1, 0.1, 0.5])
                OutlinedButton(
                  onPressed: () => onSubtitleDelay!(
                    ((subtitleDelay + step) * 10).round() / 10,
                  ),
                  child: Text(
                    '${step > 0 ? '+' : '−'}'
                    '${step.abs().toStringAsFixed(1).replaceAll('.', ',')} s',
                  ),
                ),
              if (subtitleDelay != 0)
                TextButton(
                  onPressed: () => onSubtitleDelay!(0),
                  child: Text(tr('Repor')),
                ),
            ],
          ),
        ),
        note(tr('− se a legenda vem atrasada, + se vem adiantada.')),
      ],
    ];
    final children = <Widget>[
      if (only != OptionsSection.subtitles) ...audioPart,
      if (only != OptionsSection.audio) ...subtitlePart,
      if (only == null) ...[
        header('Proporção'),
        for (final mode in AspectMode.values)
          option(mode.label, mode == aspect, () => onAspect(mode)),
        if (isFavorite != null && onFavorite != null) ...[
          header('Favorito'),
          ListTile(
            dense: true,
            leading: Icon(
              isFavorite! ? Icons.star : Icons.star_border,
              size: 20,
            ),
            title: Text(
              isFavorite! ? 'Remover dos favoritos' : 'Adicionar aos favoritos',
            ),
            onTap: onFavorite,
          ),
        ],
        if (onGoLive != null) ...[
          header('Direto'),
          ListTile(
            key: const ValueKey('opcao-ir-direto'),
            dense: true,
            leading: const Icon(Icons.fast_forward, size: 20),
            title: Text(tr('Ir para o direto')),
            subtitle: Text(
              tr('Tira o atraso acumulado (ex.: depois de parar)'),
            ),
            onTap: onGoLive,
          ),
        ],
        if (onRecord != null)
          ListTile(
            key: const ValueKey('opcao-gravar'),
            dense: true,
            leading: Icon(
              recordingLabel == null
                  ? Icons.fiber_manual_record
                  : Icons.stop_circle_outlined,
              size: 20,
              color: Colors.redAccent,
            ),
            title: Text(recordingLabel == null ? 'Gravar' : 'Parar a gravação'),
            subtitle: Text(
              recordingLabel ??
                  tr(
                    'Até ao fim do programa ou por um tempo; fica em Transferências',
                  ),
            ),
            onTap: onRecord,
          ),
        if (onCast != null) ...[
          header('TV'),
          ListTile(
            key: const ValueKey('opcao-enviar-tv'),
            dense: true,
            leading: const Icon(Icons.cast, size: 20),
            title: Text(
              castingTo == null
                  ? 'Enviar para a TV'
                  : tr('Enviar para outra TV'),
            ),
            subtitle: Text(
              castingTo == null
                  ? tr('Smart TV, Chromecast ou espelhar o ecrã')
                  : tr('A tocar em {0}', [castingTo]),
            ),
            onTap: onCast,
          ),
          if (onStopCast != null)
            ListTile(
              key: const ValueKey('opcao-ver-aqui'),
              dense: true,
              leading: const Icon(Icons.devices, size: 20),
              title: Text(tr('Voltar a ver aqui')),
              onTap: onStopCast,
            ),
        ],
        if (onSound != null) ...[
          header(tr('Som')),
          ListTile(
            key: const ValueKey('opcao-som'),
            dense: true,
            leading: const Icon(Icons.equalizer, size: 20),
            title: Text(tr('Som e graves')),
            subtitle: Text(tr(audioPrefs.preset.label)),
            onTap: onSound,
          ),
        ],
        if (onMultiView != null) ...[
          header(tr('Vários canais')),
          ListTile(
            dense: true,
            leading: const Icon(Icons.grid_view, size: 20),
            title: Text(tr('Multiview (2 ou 4 canais)')),
            subtitle: Text(tr('Ex.: jogos à mesma hora')),
            onTap: onMultiView,
          ),
        ],
        if (onOtherMonitor != null)
          ListTile(
            dense: true,
            leading: const Icon(Icons.desktop_windows_outlined, size: 20),
            title: Text(tr('Abrir noutro monitor')),
            subtitle: Text(tr('Uma janela por canal, maximizada')),
            onTap: onOtherMonitor,
          ),
        if (onPictureInPicture != null) ...[
          header('Janela'),
          ListTile(
            dense: true,
            leading: const Icon(Icons.picture_in_picture_alt, size: 20),
            title: Text(tr(pipTitle)),
            subtitle: Text(tr(pipHint)),
            onTap: onPictureInPicture,
          ),
        ],
        if (onStats != null) ...[
          header('Diagnóstico'),
          ListTile(
            key: const ValueKey('opcao-estatisticas'),
            dense: true,
            leading: const Icon(Icons.query_stats, size: 20),
            title: Text(tr('Estatísticas do vídeo')),
            subtitle: Text(tr('Resolução, débito, reserva, imagens perdidas')),
            onTap: onStats,
          ),
        ],
      ],
      const SizedBox(height: 16),
    ];

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) onClose();
      },
      child: Stack(
        children: [
          // Clicar fora do painel fecha-o (e não chega ao vídeo).
          Positioned.fill(
            child: GestureDetector(
              key: const ValueKey('fora-do-painel'),
              behavior: HitTestBehavior.opaque,
              onTap: onClose,
              onSecondaryTap: onClose,
              // Transparente: escurecer o vídeo todo obrigava a recompor a
              // imagem a cada passo da rolagem (piscava no Windows).
              child: const SizedBox.expand(),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            // Camada própria e opaca: rolar o painel não volta a pintar o
            // vídeo que está por trás.
            child: RepaintBoundary(
              child: Material(
                color: Brand.bg,
                child: SizedBox(
                  width: 340,
                  // Escopo próprio: o foco entra na 1.ª opção mesmo com o leitor
                  // focado, e as setas não saem do painel.
                  child: FocusScope(
                    autofocus: true,
                    child: ListView(
                      padding: const EdgeInsets.only(top: 8),
                      children: children,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Nome legível de uma faixa: título, senão idioma, senão "Faixa N".
String trackLabel(String? title, String? language, int position) {
  final t = title?.trim() ?? '';
  final l = language?.trim() ?? '';
  if (t.isNotEmpty && l.isNotEmpty && t.toLowerCase() != l.toLowerCase()) {
    return '$t ($l)';
  }
  if (t.isNotEmpty) return t;
  if (l.isNotEmpty) return l;
  return 'Faixa ${position + 1}';
}
