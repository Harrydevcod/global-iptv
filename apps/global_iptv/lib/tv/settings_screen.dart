import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../core/content_language.dart';
import '../core/channel_library.dart';
import '../core/featured_prefs.dart';
import '../core/stream_quality.dart';
import '../core/trailer_finder.dart';
import '../core/my_list.dart';
import '../core/parental.dart';
import '../core/playback_prefs.dart';
import '../core/profile_scope.dart';
import '../core/watch_progress.dart';
import '../subtitles/subtitle_settings.dart';
import '../subtitles/subtitle_translate.dart';
import 'featured_countries_dialog.dart';
import 'home_widgets.dart';
import 'pin_dialog.dart';
import 'poster_grid.dart';
import 'source_test_screen.dart';

/// Versão da app (do pubspec; o GitHub Actions passa-a com --dart-define).
const appVersion = String.fromEnvironment(
  'GLOBAL_VERSION',
  defaultValue: '0.14.2',
);

/// N.º da compilação no GitHub Actions (vazio em compilações locais).
const appBuild = String.fromEnvironment('GLOBAL_BUILD');

String get appVersionLabel =>
    appBuild.isEmpty ? appVersion : '$appVersion (compilação $appBuild)';

/// Definições comuns: perfis, contas, aparência, legendas, controlo
/// parental e sobre.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    this.onProfiles,
    this.onAccounts,
    this.onAddPlaylist,
    this.parental,
    this.subtitles,
    this.library,
    this.progress,
    this.onPrivacyChanged,
  });
  final VoidCallback? onProfiles, onAccounts, onAddPlaylist;
  final ParentalControl? parental;
  final SubtitleSettings? subtitles;
  final ChannelLibrary? library;
  final WatchProgress? progress;

  /// Modo anónimo ligado/desligado ou histórico apagado.
  final VoidCallback? onPrivacyChanged;
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  ParentalControl get parental => widget.parental ?? parentalControl;
  SubtitleSettings get subs => widget.subtitles ?? subtitleSettings;
  ChannelLibrary get library => widget.library ?? channelLibrary;
  WatchProgress get progress => widget.progress ?? watchProgress;
  final osKey = TextEditingController();
  final tmdbKey = TextEditingController();
  final ytKey = TextEditingController();
  final subdlKey = TextEditingController();
  final aiKey = TextEditingController();
  bool ready = false;

  @override
  void initState() {
    super.initState();
    unawaited(
      Future.wait([
        parental.load(),
        subs.load(),
        catalogViewPrefs.load(),
        library.load(),
        progress.load(),
        trailerFinder.load(),
      ]).then((_) {
        if (!mounted) return;
        tmdbKey.text = trailerFinder.tmdbKey;
        ytKey.text = trailerFinder.youtubeKey;
        osKey.text = subs.openSubtitlesKey;
        subdlKey.text = subs.subdlKey;
        aiKey.text = subs.aiKey;
        setState(() => ready = true);
      }),
    );
  }

  @override
  void dispose() {
    osKey.dispose();
    tmdbKey.dispose();
    ytKey.dispose();
    subdlKey.dispose();
    aiKey.dispose();
    super.dispose();
  }

  void notify(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> saveTrailerKeys() async {
    trailerFinder
      ..tmdbKey = tmdbKey.text.trim()
      ..youtubeKey = ytKey.text.trim();
    await trailerFinder.save();
    notify('Chaves dos trailers guardadas neste aparelho.');
  }

  Future<void> saveKeys() async {
    subs
      ..openSubtitlesKey = osKey.text.trim()
      ..subdlKey = subdlKey.text.trim()
      ..aiKey = aiKey.text.trim();
    await subs.save();
    notify('Chaves guardadas neste aparelho.');
  }

  Future<void> setPin() async {
    if (parental.hasPin) {
      final current = await askPin(context, title: 'PIN atual');
      if (current == null) return;
      if (!parental.check(current)) {
        notify('PIN errado.');
        return;
      }
    }
    if (!mounted) return;
    final pin = await askPin(context, title: 'Novo PIN (4 algarismos)');
    if (pin == null || !mounted) return;
    final again = await askPin(context, title: 'Repita o novo PIN');
    if (again == null) return;
    if (again != pin) {
      notify('Os PIN não coincidem.');
      return;
    }
    await parental.setPin(pin);
    if (mounted) setState(() {});
    notify('PIN guardado.');
  }

  Future<void> removePin() async {
    final current = await askPin(context, title: 'PIN atual');
    if (current == null) return;
    if (!parental.check(current)) {
      notify('PIN errado.');
      return;
    }
    await parental.removePin();
    if (mounted) setState(() {});
    notify('Controlo parental desligado.');
  }

  Future<bool> confirm(String title, String text) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(text),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              autofocus: true,
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Apagar'),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> clearRecents() async {
    if (!await confirm(
      'Apagar vistos recentemente?',
      'Os canais vistos deixam de aparecer no ecrã inicial deste perfil.',
    )) {
      return;
    }
    await library.clearRecents();
    widget.onPrivacyChanged?.call();
    notify('Vistos recentemente apagados.');
  }

  Future<void> clearMyList() async {
    if (!await confirm(
      'Apagar "A minha lista"?',
      'Os títulos guardados deixam de aparecer neste perfil.',
    )) {
      return;
    }
    await myList.load();
    await myList.clear();
    widget.onPrivacyChanged?.call();
    notify('"A minha lista" apagada.');
  }

  Future<void> clearProgress() async {
    if (!await confirm(
      'Apagar "Continuar a ver"?',
      'Filmes e episódios a meio deixam de aparecer neste perfil, e '
          'esquece o áudio e as legendas escolhidos em cada um.',
    )) {
      return;
    }
    await progress.clearAll();
    await playbackPrefs.clearAll();
    widget.onPrivacyChanged?.call();
    notify('"Continuar a ver" apagado.');
  }

  /// Opção com botões de escolha: ao lado do texto em ecrãs largos, por
  /// baixo no telemóvel (ao lado esmagava o texto, uma letra por linha).
  Widget choiceTile({
    Key? key,
    Widget? leading,
    required Widget title,
    Widget? subtitle,
    required Widget control,
  }) {
    if (MediaQuery.sizeOf(context).width >= 600) {
      return ListTile(
        key: key,
        leading: leading,
        title: title,
        subtitle: subtitle,
        trailing: control,
      );
    }
    return ListTile(
      key: key,
      leading: leading,
      title: title,
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ?subtitle,
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: control,
          ),
        ],
      ),
    );
  }

  Widget section(String title, List<Widget> children) => Padding(
    padding: const EdgeInsets.only(bottom: 24),
    child: Card(
      color: const Color(0xff121829),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  color: Color(0xffff9800),
                ),
              ),
            ),
            ...children,
          ],
        ),
      ),
    ),
  );

  Widget link(
    IconData icon,
    String title,
    String? subtitle,
    VoidCallback? on,
  ) => ListTile(
    leading: Icon(icon),
    title: Text(title),
    subtitle: subtitle == null ? null : Text(subtitle),
    trailing: const Icon(Icons.chevron_right),
    onTap: on,
  );

  Widget keyField(TextEditingController c, String label, String help) =>
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: TextField(
          controller: c,
          obscureText: true,
          decoration: InputDecoration(
            labelText: label,
            helperText: help,
            helperMaxLines: 2,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final engine = AiEngine.byId(subs.aiProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Definições')),
      body: !ready
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 820),
                child: ListView(
                  padding: homeSafePaddingOf(context),
                  children: [
                    section('Perfis e contas', [
                      link(
                        Icons.people_alt_outlined,
                        'Perfis',
                        'Quem está a ver, perfis da família e Crianças',
                        widget.onProfiles,
                      ),
                      link(
                        Icons.manage_accounts_outlined,
                        'Contas Xtream',
                        'Trocar, adicionar ou remover contas',
                        widget.onAccounts,
                      ),
                      link(
                        Icons.speed,
                        'Testar a fonte',
                        'Mede conta, catálogos e arranque do vídeo',
                        () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => const SourceTestScreen(),
                          ),
                        ),
                      ),
                      link(
                        Icons.playlist_add,
                        'Adicionar lista M3U',
                        null,
                        widget.onAddPlaylist,
                      ),
                    ]),
                    section('Aparência', [
                      choiceTile(
                        leading: const Icon(Icons.grid_view),
                        title: const Text('Filmes e séries'),
                        control: SegmentedButton<bool>(
                          segments: const [
                            ButtonSegment(value: true, label: Text('Mosaico')),
                            ButtonSegment(value: false, label: Text('Lista')),
                          ],
                          selected: {catalogViewPrefs.mosaic},
                          onSelectionChanged: (s) async {
                            await catalogViewPrefs.setMosaic(s.first);
                            if (mounted) setState(() {});
                          },
                        ),
                      ),
                      FutureBuilder<void>(
                        future: featuredPrefs.load(),
                        builder: (context, _) => ListTile(
                          key: const ValueKey('destaques-pais'),
                          leading: const Icon(Icons.language),
                          title: const Text(
                            'Filmes e séries: países e línguas',
                          ),
                          subtitle: Text(
                            featuredPrefs.countries.isEmpty ||
                                    featuredPrefs.limitContent
                                ? featuredCountriesLabel(
                                    featuredPrefs.countries,
                                  )
                                : '${featuredCountriesLabel(featuredPrefs.countries)} (só destaques)',
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () async {
                            if (await editFeaturedCountries(context) &&
                                mounted) {
                              setState(() {});
                              notify('Filmes e séries atualizados.');
                            }
                          },
                        ),
                      ),
                    ]),
                    section('Idioma', [
                      choiceTile(
                        key: const ValueKey('lingua-conteudo'),
                        leading: const Icon(Icons.translate),
                        title: const Text('Títulos e descrições'),
                        subtitle: Text(
                          trailerFinder.tmdbKey.trim().isNotEmpty
                              ? 'Título, descrição e géneros oficiais do '
                                    'TMDB nesta língua.'
                              : subs.aiKey.trim().isNotEmpty
                              ? 'A descrição é traduzida pela IA das '
                                    'legendas. Com a chave TMDB (em Trailers) '
                                    'também os títulos e géneros.'
                              : 'Precisa da chave TMDB (em Trailers) ou de '
                                    'uma chave de IA (em Legendas).',
                        ),
                        control: DropdownButton<String>(
                          value: contentLanguage.code,
                          underline: const SizedBox(),
                          items: [
                            for (final e in contentLanguages.entries)
                              DropdownMenuItem(
                                value: e.key,
                                child: Text(e.value),
                              ),
                          ],
                          onChanged: (value) async {
                            if (value == null) return;
                            await contentLanguage.setCode(value);
                            if (mounted) setState(() {});
                          },
                        ),
                      ),
                    ]),
                    section('Legendas', [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final e in subtitleLanguages.entries)
                              FilterChip(
                                label: Text(e.value),
                                selected: subs.languages.contains(e.key),
                                onSelected: (on) {
                                  final set = subs.languages.toSet();
                                  on ? set.add(e.key) : set.remove(e.key);
                                  if (set.isEmpty) return;
                                  setState(
                                    () => subs.languages = [
                                      for (final l in subtitleLanguages.keys)
                                        if (set.contains(l)) l,
                                    ],
                                  );
                                  unawaited(subs.save());
                                },
                              ),
                          ],
                        ),
                      ),
                      keyField(
                        osKey,
                        'Chave OpenSubtitles',
                        'Grátis em opensubtitles.com → API consumers.',
                      ),
                      keyField(
                        subdlKey,
                        'Chave SubDL',
                        'Grátis em subdl.com, no painel da conta.',
                      ),
                      choiceTile(
                        title: const Text('Tradução por IA'),
                        control: SegmentedButton<String>(
                          segments: const [
                            ButtonSegment(
                              value: 'gemini',
                              label: Text('Gemini'),
                            ),
                            ButtonSegment(value: 'groq', label: Text('Groq')),
                          ],
                          selected: {subs.aiProvider},
                          onSelectionChanged: (s) {
                            setState(() => subs.aiProvider = s.first);
                            unawaited(subs.save());
                          },
                        ),
                      ),
                      keyField(aiKey, 'Chave ${engine.name}', engine.keyHelp),
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: FilledButton(
                            onPressed: saveKeys,
                            child: const Text('Guardar chaves'),
                          ),
                        ),
                      ),
                    ]),
                    section('Qualidade de vídeo', [
                      const ListTile(
                        leading: Icon(Icons.high_quality_outlined),
                        title: Text('Versão dos canais'),
                        subtitle: Text(
                          'Muitos canais existem em SD, HD, FHD e 4K. '
                          'Automática toca a melhor e desce sozinha se a '
                          'rede não aguentar; Poupar dados fica em HD.',
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: SegmentedButton<QualityMode>(
                            key: const ValueKey('modo-qualidade'),
                            segments: [
                              for (final mode in QualityMode.values)
                                ButtonSegment(
                                  value: mode,
                                  label: Text(mode.label),
                                ),
                            ],
                            selected: {qualityPrefs.mode},
                            onSelectionChanged: (s) => setState(
                              () => unawaited(qualityPrefs.setMode(s.first)),
                            ),
                          ),
                        ),
                      ),
                      const ListTile(
                        leading: Icon(Icons.timer_outlined),
                        title: Text('Atraso no direto'),
                        subtitle: Text(
                          'Baixa latência fica mais perto da emissão '
                          '(bom para desporto), mas pára mais em redes '
                          'instáveis. Vale a partir do próximo canal.',
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: SegmentedButton<LatencyMode>(
                            key: const ValueKey('modo-latencia'),
                            segments: [
                              for (final mode in LatencyMode.values)
                                ButtonSegment(
                                  value: mode,
                                  label: Text(mode.label),
                                ),
                            ],
                            selected: {qualityPrefs.latency},
                            onSelectionChanged: (s) => setState(
                              () => unawaited(qualityPrefs.setLatency(s.first)),
                            ),
                          ),
                        ),
                      ),
                    ]),
                    section('Trailers', [
                      choiceTile(
                        leading: const Icon(Icons.smart_display_outlined),
                        title: const Text('Abrir trailers'),
                        subtitle: const Text(
                          'Tocam sempre dentro da app. Pode alternar no '
                          'próprio trailer.',
                        ),
                        control: SegmentedButton<TrailerMode>(
                          key: const ValueKey('modo-trailer'),
                          segments: const [
                            ButtonSegment(
                              value: TrailerMode.compact,
                              label: Text('Recolhido'),
                            ),
                            ButtonSegment(
                              value: TrailerMode.fullscreen,
                              label: Text('Ecrã inteiro'),
                            ),
                          ],
                          selected: {trailerFinder.mode},
                          onSelectionChanged: (s) {
                            setState(() => trailerFinder.mode = s.first);
                            unawaited(trailerFinder.save());
                          },
                        ),
                      ),
                      const ListTile(
                        leading: Icon(Icons.travel_explore),
                        title: Text('Títulos sem trailer no catálogo'),
                        subtitle: Text(
                          'Com uma chave grátis do TMDB (themoviedb.org > '
                          'Definições > API) ou do YouTube (Google Cloud > '
                          'YouTube Data API v3), a app encontra o trailer '
                          'certo. Sem chave, abre a pesquisa do YouTube '
                          'dentro da app.',
                        ),
                      ),
                      keyField(
                        tmdbKey,
                        'Chave da API do TMDB (v3)',
                        'Recomendado: encontra o trailer oficial, em '
                            'português quando existe.',
                      ),
                      keyField(
                        ytKey,
                        'Chave da YouTube Data API',
                        'Alternativa: procura "título ano trailer" no '
                            'YouTube.',
                      ),
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: FilledButton(
                            key: const ValueKey('guardar-chaves-trailer'),
                            onPressed: saveTrailerKeys,
                            child: const Text('Guardar chaves'),
                          ),
                        ),
                      ),
                    ]),
                    section('Privacidade', [
                      SwitchListTile(
                        secondary: const Icon(Icons.visibility_off_outlined),
                        title: const Text('Modo anónimo'),
                        subtitle: const Text(
                          'Até fechar a app, nada do que vê fica em "Vistos '
                          'recentemente" nem em "Continuar a ver".',
                        ),
                        value: privateMode,
                        onChanged: (on) {
                          setState(() => privateMode = on);
                          widget.onPrivacyChanged?.call();
                        },
                      ),
                      ListTile(
                        leading: const Icon(Icons.history_toggle_off),
                        title: const Text('Apagar vistos recentemente'),
                        subtitle: Text(
                          '${library.recents.length} canais neste perfil',
                        ),
                        onTap: clearRecents,
                      ),
                      ListTile(
                        leading: const Icon(Icons.delete_sweep_outlined),
                        title: const Text('Apagar "Continuar a ver"'),
                        subtitle: Text(
                          '${progress.inProgress.length} filmes ou episódios '
                          'a meio',
                        ),
                        onTap: clearProgress,
                      ),
                      ListTile(
                        key: const ValueKey('apagar-minha-lista'),
                        leading: const Icon(Icons.playlist_remove),
                        title: const Text('Apagar "A minha lista"'),
                        subtitle: const Text(
                          'Filmes e séries guardados para ver depois',
                        ),
                        onTap: clearMyList,
                      ),
                      const ListTile(
                        leading: Icon(Icons.shield_outlined),
                        title: Text('Conteúdo para adultos'),
                        subtitle: Text(
                          'Canais e filmes de grupos para adultos ou '
                          'bloqueados com PIN nunca ficam no histórico.',
                        ),
                      ),
                    ]),
                    section('Controlo parental', [
                      ListTile(
                        leading: Icon(
                          parental.hasPin ? Icons.lock : Icons.lock_open,
                        ),
                        title: Text(parental.hasPin ? 'PIN ativo' : 'Sem PIN'),
                        subtitle: const Text(
                          'Os grupos bloqueiam-se em "Organizar grupos". '
                          'Grupos para adultos ficam escondidos com PIN.',
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                        child: Wrap(
                          spacing: 8,
                          children: [
                            FilledButton.tonal(
                              onPressed: setPin,
                              child: Text(
                                parental.hasPin ? 'Mudar PIN' : 'Definir PIN',
                              ),
                            ),
                            if (parental.hasPin)
                              TextButton(
                                onPressed: removePin,
                                child: const Text('Desligar PIN'),
                              ),
                          ],
                        ),
                      ),
                    ]),
                    section('Sobre', [
                      ListTile(
                        leading: const Icon(Icons.info_outline),
                        title: const Text('GLOBAL IPTV'),
                        subtitle: Text(
                          'Versão $appVersionLabel · Leitor para Android TV, '
                          'telemóvel e PC',
                        ),
                      ),
                    ]),
                  ],
                ),
              ),
            ),
    );
  }
}
