import '../core/usage_stats.dart';
import 'api_keys_screen.dart';
import '../core/api_keys.dart';
import 'zap_stats.dart';
import '../core/operator_config.dart';
import 'operator_messages.dart';
import '../core/start_prefs.dart';
import 'dart:async';

import 'package:flutter/services.dart';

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
import '../l10n/strings.dart';
import 'country_settings.dart';
import 'sound_settings.dart';
import '../core/app_update.dart';
import 'update_dialog.dart';
import '../core/error_log.dart';
import 'brand.dart';
import '../core/night_mode.dart';
import '../core/diagnostic.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'dart:io';

/// Versão da app (do pubspec; o GitHub Actions passa-a com --dart-define).
const appVersion = String.fromEnvironment(
  'GLOBAL_VERSION',
  defaultValue: '0.47.0',
);

/// N.º da compilação no GitHub Actions (vazio em compilações locais).
const appBuild = String.fromEnvironment('GLOBAL_BUILD');

String get appVersionLabel => appBuild.isEmpty
    ? appVersion
    : tr('{0} (compilação {1})', [appVersion, appBuild]);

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
        startPrefs.load(),
        operatorConfig.load(),
        usageStats.load(),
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

  void notify(String text) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(tr(text))));

  Future<void> saveTrailerKeys() async {
    final before = keysSnapshot(apiKeys);
    trailerFinder
      ..tmdbKey = tmdbKey.text.trim()
      ..youtubeKey = ytKey.text.trim();
    await trailerFinder.save();
    await confirmSaved(before);
  }

  Future<void> saveKeys() async {
    final before = keysSnapshot(apiKeys);
    subs
      ..openSubtitlesKey = osKey.text.trim()
      ..subdlKey = subdlKey.text.trim()
      ..aiKey = aiKey.text.trim();
    await subs.save();
    await confirmSaved(before);
  }

  /// Mostra o que ficou guardado e o teste de cada chave, e acerta os
  /// campos (a chave pode ter sido limpa ou mudado de fornecedor).
  Future<void> confirmSaved(Map<ApiService, String> before) async {
    if (!mounted) return;
    setState(() {
      tmdbKey.text = trailerFinder.tmdbKey;
      ytKey.text = trailerFinder.youtubeKey;
      osKey.text = subs.openSubtitlesKey;
      subdlKey.text = subs.subdlKey;
      aiKey.text = subs.aiKey;
    });
    await showKeysSaved(context, changedKeys(before, apiKeys));
  }

  /// Há chaves escritas nos campos que ainda não foram guardadas?
  bool get keysDirty =>
      tmdbKey.text.trim() != trailerFinder.tmdbKey ||
      ytKey.text.trim() != trailerFinder.youtubeKey ||
      osKey.text.trim() != subs.openSubtitlesKey ||
      subdlKey.text.trim() != subs.subdlKey ||
      aiKey.text.trim() != subs.aiKey;

  /// Ao sair das Definições com chaves por guardar, pergunta.
  Future<void> leave() async {
    if (!ready || !keysDirty) {
      Navigator.of(context).pop();
      return;
    }
    final save = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const ValueKey('chaves-por-guardar'),
        title: Text(tr('Guardar as chaves que escreveu?')),
        content: Text(
          tr('Escreveu chaves de API que ainda não foram guardadas.'),
        ),
        actions: [
          TextButton(
            key: const ValueKey('descartar-chaves'),
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr('Descartar')),
          ),
          FilledButton(
            key: const ValueKey('guardar-ao-sair'),
            autofocus: true,
            onPressed: () => Navigator.pop(context, true),
            child: Text(tr('Guardar')),
          ),
        ],
      ),
    );
    if (save == null || !mounted) return;
    if (save) {
      final before = keysSnapshot(apiKeys);
      trailerFinder
        ..tmdbKey = tmdbKey.text.trim()
        ..youtubeKey = ytKey.text.trim();
      subs
        ..openSubtitlesKey = osKey.text.trim()
        ..subdlKey = subdlKey.text.trim()
        ..aiKey = aiKey.text.trim();
      await trailerFinder.save();
      await subs.save();
      await confirmSaved(before);
    } else {
      tmdbKey.text = trailerFinder.tmdbKey;
      ytKey.text = trailerFinder.youtubeKey;
      osKey.text = subs.openSubtitlesKey;
      subdlKey.text = subs.subdlKey;
      aiKey.text = subs.aiKey;
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> openApiKeys() async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const ApiKeysScreen()));
    if (!mounted) return;
    subs.reloadKeys();
    trailerFinder.reloadKeys();
    setState(() {
      tmdbKey.text = trailerFinder.tmdbKey;
      ytKey.text = trailerFinder.youtubeKey;
      osKey.text = subs.openSubtitlesKey;
      subdlKey.text = subs.subdlKey;
      aiKey.text = subs.aiKey;
    });
  }

  Future<void> setPin() async {
    if (parental.hasPin) {
      final current = await askPin(context, title: tr('PIN atual'));
      if (current == null) return;
      if (!parental.check(current)) {
        notify('PIN errado.');
        return;
      }
    }
    if (!mounted) return;
    final pin = await askPin(context, title: tr('Novo PIN (4 algarismos)'));
    if (pin == null || !mounted) return;
    final again = await askPin(context, title: tr('Repita o novo PIN'));
    if (again == null) return;
    if (again != pin) {
      notify(tr('Os PIN não coincidem.'));
      return;
    }
    await parental.setPin(pin);
    if (mounted) setState(() {});
    notify('PIN guardado.');
  }

  Future<void> removePin() async {
    final current = await askPin(context, title: tr('PIN atual'));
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
          title: Text(tr(title)),
          content: Text(tr(text)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(tr('Cancelar')),
            ),
            FilledButton(
              autofocus: true,
              onPressed: () => Navigator.pop(context, true),
              child: Text(tr('Apagar')),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> clearRecents() async {
    if (!await confirm(
      'Apagar vistos recentemente?',
      tr('Os canais vistos deixam de aparecer no ecrã inicial deste perfil.'),
    )) {
      return;
    }
    await library.clearRecents();
    widget.onPrivacyChanged?.call();
    notify('Vistos recentemente apagados.');
  }

  Future<void> clearMyList() async {
    if (!await confirm(
      tr('Apagar "A minha lista"?'),
      tr('Os títulos guardados deixam de aparecer neste perfil.'),
    )) {
      return;
    }
    await myList.load();
    await myList.clear();
    widget.onPrivacyChanged?.call();
    notify(tr('"A minha lista" apagada.'));
  }

  Future<void> clearProgress() async {
    if (!await confirm(
      'Apagar "Continuar a ver"?',
      tr(
        'Filmes e episódios a meio deixam de aparecer neste perfil, e esquece o áudio e as legendas escolhidos em cada um.',
      ),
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
                tr(title),
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: Brand.accent,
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
    title: Text(tr(title)),
    subtitle: subtitle == null ? null : Text(tr(subtitle)),
    trailing: const Icon(Icons.chevron_right),
    onTap: on,
  );

  /// QR para o telemóvel: o cliente copia e envia ao suporte.
  Future<void> showSupportQr() async {
    final text = buildDiagnostic(
      version: appVersionLabel,
      device: '${Platform.operatingSystem} ${Platform.operatingSystemVersion}'
          .trim(),
      language: appLanguage.value,
      log: await errorLog.read(),
    );
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('Enviar ao suporte')),
        // Telemóvel: o QR não serve (é o próprio telemóvel); fica só o
        // texto para copiar e enviar.
        content: MediaQuery.sizeOf(context).width < 600
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr(
                      'Copie o texto e envie-o ao suporte por WhatsApp ou e-mail.',
                    ),
                  ),
                  const SizedBox(height: 12),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 260),
                    child: SingleChildScrollView(
                      child: SelectableText(
                        text,
                        style: TextStyle(fontSize: 12, color: Brand.muted),
                      ),
                    ),
                  ),
                ],
              )
            : SizedBox(
                width: 640,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      color: Colors.white,
                      padding: const EdgeInsets.all(10),
                      child: QrImageView(
                        data: text,
                        size: 240,
                        backgroundColor: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 20),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            tr(
                              'Aponte a câmara do telemóvel, copie o texto e envie-o ao suporte por WhatsApp ou e-mail.',
                            ),
                          ),
                          const SizedBox(height: 12),
                          SizedBox(
                            height: 180,
                            child: SingleChildScrollView(
                              child: SelectableText(
                                text,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Brand.muted,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: text));
              if (context.mounted) Navigator.of(context).pop();
            },
            child: Text(tr('Copiar')),
          ),
          FilledButton(
            autofocus: true,
            onPressed: () => Navigator.of(context).pop(),
            child: Text(tr('Fechar')),
          ),
        ],
      ),
    );
  }

  Future<void> showErrorLog() async {
    final text = await errorLog.read();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('Registo de erros')),
        content: SizedBox(
          width: 640,
          height: 400,
          child: text.isEmpty
              ? Center(child: Text(tr('Sem erros registados.')))
              : SingleChildScrollView(
                  reverse: true,
                  child: SelectableText(
                    text,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                    ),
                  ),
                ),
        ),
        actions: [
          if (text.isNotEmpty) ...[
            TextButton(
              onPressed: () async {
                await errorLog.clear();
                if (context.mounted) Navigator.of(context).pop();
              },
              child: Text(tr('Apagar')),
            ),
            TextButton(
              onPressed: () async {
                await Clipboard.setData(
                  ClipboardData(text: 'GLOBAL IPTV $appVersionLabel\n\n$text'),
                );
                if (context.mounted) Navigator.of(context).pop();
                if (mounted) {
                  ScaffoldMessenger.of(this.context).showSnackBar(
                    SnackBar(content: Text(tr('Registo copiado.'))),
                  );
                }
              },
              child: Text(tr('Copiar')),
            ),
          ],
          FilledButton(
            autofocus: true,
            onPressed: () => Navigator.of(context).pop(),
            child: Text(tr('Fechar')),
          ),
        ],
      ),
    );
  }

  Widget keyField(TextEditingController c, String label, String help) =>
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: TextField(
          controller: c,
          obscureText: true,
          decoration: InputDecoration(
            labelText: tr(label),
            helperText: help,
            helperMaxLines: 2,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final engine = AiEngine.byId(subs.aiProvider);
    return PopScope(
      // A decisão fica em leave(): o campo muda sem redesenhar este ecrã.
      canPop: !ready,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(leave());
      },
      child: Scaffold(
        appBar: AppBar(title: Text(tr('Definições'))),
        body: !ready
            ? Center(child: CircularProgressIndicator())
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 820),
                  child: ListView(
                    padding: homeSafePaddingOf(context),
                    children: [
                      section(tr('Perfis e contas'), [
                        link(
                          Icons.people_alt_outlined,
                          'Perfis',
                          tr('Quem está a ver, perfis da família e Crianças'),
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
                          tr('Mede conta, catálogos e arranque do vídeo'),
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
                      section(tr('Aparência'), [
                        choiceTile(
                          leading: const Icon(Icons.nightlight_outlined),
                          title: Text(tr('Modo noite')),
                          subtitle: Text(
                            tr(
                              'Cores mais escuras e quentes para ver às escuras.',
                            ),
                          ),
                          control: SegmentedButton<NightSetting>(
                            key: const ValueKey('modo-noite'),
                            segments: [
                              ButtonSegment(
                                value: NightSetting.auto,
                                label: Text(tr('19h–7h')),
                              ),
                              ButtonSegment(
                                value: NightSetting.on,
                                label: Text(tr('Sempre')),
                              ),
                              ButtonSegment(
                                value: NightSetting.off,
                                label: Text(tr('Nunca')),
                              ),
                            ],
                            selected: {nightMode.setting},
                            onSelectionChanged: (s) async {
                              await nightMode.choose(s.first);
                              if (mounted) setState(() {});
                            },
                          ),
                        ),
                        choiceTile(
                          leading: const Icon(Icons.grid_view),
                          title: Text(tr('Filmes e séries')),
                          control: SegmentedButton<bool>(
                            segments: [
                              ButtonSegment(
                                value: true,
                                label: Text(tr('Mosaico')),
                              ),
                              ButtonSegment(
                                value: false,
                                label: Text(tr('Lista')),
                              ),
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
                            title: Text(
                              tr('Filmes e séries: países e línguas'),
                            ),
                            subtitle: Text(
                              featuredPrefs.countries.isEmpty ||
                                      featuredPrefs.limitContent
                                  ? featuredCountriesLabel(
                                      featuredPrefs.countries,
                                    )
                                  : tr('{0} (só destaques)', [
                                      featuredCountriesLabel(
                                        featuredPrefs.countries,
                                      ),
                                    ]),
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () async {
                              if (await editFeaturedCountries(context) &&
                                  mounted) {
                                setState(() {});
                                notify(tr('Filmes e séries atualizados.'));
                              }
                            },
                          ),
                        ),
                      ]),
                      section(tr('Idioma'), [
                        choiceTile(
                          key: const ValueKey('lingua-app'),
                          leading: const Icon(Icons.language),
                          title: Text(tr('Língua da aplicação')),
                          subtitle: Text(tr('Menus, botões e mensagens.')),
                          control: DropdownButton<String>(
                            value: appLanguage.value,
                            underline: const SizedBox(),
                            items: [
                              for (final e in appLanguages.entries)
                                DropdownMenuItem(
                                  value: e.key,
                                  child: Text(e.value),
                                ),
                            ],
                            onChanged: (value) async {
                              if (value == null) return;
                              await setAppLanguage(value);
                              if (mounted) setState(() {});
                            },
                          ),
                        ),
                        choiceTile(
                          key: const ValueKey('lingua-conteudo'),
                          leading: const Icon(Icons.translate),
                          title: Text(tr('Títulos e descrições')),
                          subtitle: Text(
                            trailerFinder.tmdbKey.trim().isNotEmpty
                                ? tr(
                                    'Título, descrição e géneros oficiais do TMDB nesta língua.',
                                  )
                                : subs.aiKey.trim().isNotEmpty
                                ? tr(
                                    'A descrição é traduzida pela IA das legendas. Com a chave TMDB (em Trailers) também os títulos e géneros.',
                                  )
                                : tr(
                                    'Precisa da chave TMDB (em Trailers) ou de uma chave de IA (em Legendas).',
                                  ),
                          ),
                          control: DropdownButton<String>(
                            value: contentLanguage.code,
                            underline: const SizedBox(),
                            items: [
                              for (final e in contentLanguages.entries)
                                DropdownMenuItem(
                                  value: e.key,
                                  child: Text(tr(e.value)),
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
                      section(tr('País'), [const CountryPanel()]),
                      section(tr('Legendas'), [
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final e in subtitleLanguages.entries)
                                FilterChip(
                                  label: Text(tr(e.value)),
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
                          tr('Grátis em opensubtitles.com → API consumers.'),
                        ),
                        keyField(
                          subdlKey,
                          'Chave SubDL',
                          tr('Grátis em subdl.com, no painel da conta.'),
                        ),
                        choiceTile(
                          title: Text(tr('Tradução por IA')),
                          control: SegmentedButton<String>(
                            segments: [
                              ButtonSegment(
                                value: 'gemini',
                                label: Text(tr('Gemini')),
                              ),
                              ButtonSegment(
                                value: 'groq',
                                label: Text(tr('Groq')),
                              ),
                            ],
                            selected: {subs.aiProvider},
                            onSelectionChanged: (s) {
                              setState(() {
                                subs
                                  ..aiProvider = s.first
                                  ..aiKey = subs.keyFor(s.first);
                                aiKey.text = subs.aiKey;
                              });
                              unawaited(subs.save());
                            },
                          ),
                        ),
                        keyField(
                          aiKey,
                          tr('Chave {0}', [engine.name]),
                          tr(engine.keyHelp),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: FilledButton(
                              onPressed: saveKeys,
                              child: Text(tr('Guardar chaves')),
                            ),
                          ),
                        ),
                      ]),
                      section(tr('Som'), [const SoundPanel()]),
                      section(tr('Leitor'), [
                        SwitchListTile(
                          key: const ValueKey('abrir-ultimo-canal'),
                          secondary: const Icon(Icons.live_tv_outlined),
                          title: Text(tr('Abrir no último canal')),
                          subtitle: Text(
                            tr(
                              'Desligado: a app abre no Início. Ligado: ao abrir a app, liga logo no canal que estava a ver, como uma box; Voltar mostra o Início.',
                            ),
                          ),
                          value: startPrefs.openLastChannel,
                          onChanged: (on) async {
                            await startPrefs.setOpenLastChannel(on);
                            if (mounted) setState(() {});
                          },
                        ),
                      ]),
                      section(tr('Qualidade de vídeo'), [
                        ListTile(
                          leading: Icon(Icons.high_quality_outlined),
                          title: Text(tr('Versão dos canais')),
                          subtitle: Text(
                            tr(
                              'Muitos canais existem em SD, HD, FHD e 4K. Automática toca a melhor e desce sozinha se a rede não aguentar; Poupar dados fica em HD.',
                            ),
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
                                    label: Text(tr(mode.label)),
                                  ),
                              ],
                              selected: {qualityPrefs.mode},
                              onSelectionChanged: (s) => setState(
                                () => unawaited(qualityPrefs.setMode(s.first)),
                              ),
                            ),
                          ),
                        ),
                        ListTile(
                          leading: Icon(Icons.timer_outlined),
                          title: Text(tr('Atraso no direto')),
                          subtitle: Text(
                            tr(
                              'Automático recupera sozinho o atraso depois de pausas ou paragens. Baixa latência fica mais perto da emissão (desporto), mas pára mais em redes instáveis. Estável não mexe no atraso. Vale a partir do próximo canal.',
                            ),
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
                                    label: Text(tr(mode.label)),
                                  ),
                              ],
                              selected: {qualityPrefs.latency},
                              onSelectionChanged: (s) => setState(
                                () =>
                                    unawaited(qualityPrefs.setLatency(s.first)),
                              ),
                            ),
                          ),
                        ),
                      ]),
                      section(tr('Trailers'), [
                        choiceTile(
                          leading: const Icon(Icons.smart_display_outlined),
                          title: Text(tr('Abrir trailers')),
                          subtitle: Text(
                            tr(
                              'Tocam sempre dentro da app. Pode alternar no próprio trailer.',
                            ),
                          ),
                          control: SegmentedButton<TrailerMode>(
                            key: const ValueKey('modo-trailer'),
                            segments: [
                              ButtonSegment(
                                value: TrailerMode.compact,
                                label: Text(tr('Recolhido')),
                              ),
                              ButtonSegment(
                                value: TrailerMode.fullscreen,
                                label: Text(tr('Ecrã inteiro')),
                              ),
                            ],
                            selected: {trailerFinder.mode},
                            onSelectionChanged: (s) {
                              setState(() => trailerFinder.mode = s.first);
                              unawaited(trailerFinder.save());
                            },
                          ),
                        ),
                        ListTile(
                          leading: Icon(Icons.travel_explore),
                          title: Text(tr('Títulos sem trailer no catálogo')),
                          subtitle: Text(
                            tr(
                              'Com uma chave grátis do TMDB (themoviedb.org > Definições > API) ou do YouTube (Google Cloud > YouTube Data API v3), a app encontra o trailer certo. Sem chave, abre a pesquisa do YouTube dentro da app.',
                            ),
                          ),
                        ),
                        keyField(
                          tmdbKey,
                          tr('Chave da API do TMDB (v3)'),
                          tr(
                            'Recomendado: encontra o trailer oficial, em português quando existe.',
                          ),
                        ),
                        keyField(
                          ytKey,
                          tr('Chave da YouTube Data API'),
                          tr(
                            'Alternativa: procura "título ano trailer" no YouTube.',
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: FilledButton(
                              key: const ValueKey('guardar-chaves-trailer'),
                              onPressed: saveTrailerKeys,
                              child: Text(tr('Guardar chaves')),
                            ),
                          ),
                        ),
                      ]),
                      section(tr('Chaves de API'), [
                        link(
                          Icons.key_outlined,
                          'Chaves de API',
                          'Todas as chaves num só sítio: colar, testar e apagar.',
                          openApiKeys,
                        ),
                      ]),
                      section(tr('Privacidade'), [
                        SwitchListTile(
                          secondary: const Icon(Icons.visibility_off_outlined),
                          title: Text(tr('Modo anónimo')),
                          subtitle: Text(
                            tr(
                              'Até fechar a app, nada do que vê fica em "Vistos recentemente" nem em "Continuar a ver".',
                            ),
                          ),
                          value: privateMode,
                          onChanged: (on) {
                            setState(() => privateMode = on);
                            widget.onPrivacyChanged?.call();
                          },
                        ),
                        if (usageStatsUrl.isNotEmpty)
                          SwitchListTile(
                            key: const ValueKey('estatisticas-anonimas'),
                            secondary: const Icon(Icons.insights_outlined),
                            title: Text(tr('Enviar estatísticas anónimas')),
                            subtitle: Text(
                              tr(
                                'Uma vez por dia: minutos por canal, erros e tempo de troca de canal. Sem conta, endereços nem identificação do aparelho.',
                              ),
                            ),
                            value: usageStats.enabled,
                            onChanged: (on) async {
                              await usageStats.setEnabled(on);
                              if (mounted) setState(() {});
                            },
                          ),
                        ListTile(
                          leading: const Icon(Icons.history_toggle_off),
                          title: Text(tr('Apagar vistos recentemente')),
                          subtitle: Text(
                            tr('{0} canais neste perfil', [
                              library.recents.length,
                            ]),
                          ),
                          onTap: clearRecents,
                        ),
                        ListTile(
                          leading: const Icon(Icons.delete_sweep_outlined),
                          title: Text(tr('Apagar "Continuar a ver"')),
                          subtitle: Text(
                            tr('{0} filmes ou episódios a meio', [
                              progress.inProgress.length,
                            ]),
                          ),
                          onTap: clearProgress,
                        ),
                        ListTile(
                          key: const ValueKey('apagar-minha-lista'),
                          leading: const Icon(Icons.playlist_remove),
                          title: Text(tr('Apagar "A minha lista"')),
                          subtitle: Text(
                            tr('Filmes e séries guardados para ver depois'),
                          ),
                          onTap: clearMyList,
                        ),
                        ListTile(
                          leading: Icon(Icons.shield_outlined),
                          title: Text(tr('Conteúdo para adultos')),
                          subtitle: Text(
                            tr(
                              'Canais e filmes de grupos para adultos ou bloqueados com PIN nunca ficam no histórico.',
                            ),
                          ),
                        ),
                      ]),
                      section(tr('Controlo parental'), [
                        ListTile(
                          leading: Icon(
                            parental.hasPin ? Icons.lock : Icons.lock_open,
                          ),
                          title: Text(
                            parental.hasPin ? 'PIN ativo' : tr('Sem PIN'),
                          ),
                          subtitle: Text(
                            tr(
                              'Os grupos bloqueiam-se em "Organizar grupos". Grupos para adultos ficam escondidos com PIN.',
                            ),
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
                                  child: Text(tr('Desligar PIN')),
                                ),
                            ],
                          ),
                        ),
                      ]),
                      section(tr('Sobre'), [
                        ListTile(
                          leading: const Icon(Icons.info_outline),
                          title: const Text('GLOBAL IPTV'),
                          subtitle: Text(
                            tr(
                              'Versão {0}   Leitor para Android TV, telemóvel e PC',
                              [appVersionLabel],
                            ),
                          ),
                        ),
                        if (operatorConfig.config.support.isNotEmpty)
                          ListTile(
                            key: const ValueKey('contacto-suporte'),
                            leading: const Icon(Icons.support_agent),
                            title: Text(tr('Suporte')),
                            subtitle: Text(operatorConfig.config.support),
                          ),
                        if (operatorConfig.config
                            .active(DateTime.now(), currentPlatformName)
                            .isNotEmpty)
                          ListTile(
                            key: const ValueKey('mensagens-operador'),
                            leading: const Icon(Icons.campaign_outlined),
                            title: Text(tr('Mensagens do operador')),
                            subtitle: Text(
                              tr('{0} ativas', [
                                operatorConfig.config
                                    .active(DateTime.now(), currentPlatformName)
                                    .length,
                              ]),
                            ),
                            onTap: () async {
                              for (final m in operatorConfig.config.active(
                                DateTime.now(),
                                currentPlatformName,
                              )) {
                                if (!mounted) return;
                                await showOperatorMessage(context, m);
                              }
                            },
                          ),
                        ListTile(
                          key: const ValueKey('tempo-zapping'),
                          leading: const Icon(Icons.speed),
                          title: Text(tr('Tempo de troca de canal')),
                          subtitle: Text(
                            zapStats.samples.isEmpty
                                ? tr('Mede o zapping neste aparelho.')
                                : tr('Mediana {0} em {1} trocas', [
                                    formatSeconds(zapStats.median),
                                    zapStats.samples.length,
                                  ]),
                          ),
                          onTap: () async {
                            await Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const ZapStatsScreen(),
                              ),
                            );
                            if (mounted) setState(() {});
                          },
                        ),
                        ListTile(
                          key: const ValueKey('enviar-suporte'),
                          leading: const Icon(Icons.qr_code_2),
                          title: Text(tr('Enviar ao suporte')),
                          subtitle: Text(
                            tr(
                              'Código QR com a versão e os últimos erros, sem contas nem palavras-passe.',
                            ),
                          ),
                          onTap: showSupportQr,
                        ),
                        ListTile(
                          key: const ValueKey('registo-erros'),
                          leading: const Icon(Icons.bug_report_outlined),
                          title: Text(tr('Registo de erros')),
                          subtitle: Text(
                            tr(
                              'Fica só neste aparelho, sem palavras-passe. Copie-o para enviar ao suporte.',
                            ),
                          ),
                          onTap: showErrorLog,
                        ),
                        if (appUpdater.supported)
                          ListTile(
                            key: const ValueKey('procurar-atualizacoes'),
                            leading: const Icon(Icons.system_update),
                            title: Text(tr('Procurar atualizações')),
                            subtitle: Text(
                              tr(
                                'A app também procura sozinha, uma vez por dia.',
                              ),
                            ),
                            onTap: () =>
                                checkForUpdatesNow(context, appVersion),
                          ),
                        if (appUpdater.supported)
                          FutureBuilder<void>(
                            future: appUpdater.loadChannel(),
                            builder: (context, _) => choiceTile(
                              leading: const Icon(Icons.alt_route),
                              title: Text(tr('Canal de atualizações')),
                              subtitle: Text(
                                appUpdater.channel == UpdateChannel.beta
                                    ? tr(
                                        'Beta: recebe cada versão nova logo que sai.',
                                      )
                                    : tr('Estável: só versões aprovadas.'),
                              ),
                              control: SegmentedButton<UpdateChannel>(
                                key: const ValueKey('canal-atualizacoes'),
                                segments: [
                                  ButtonSegment(
                                    value: UpdateChannel.stable,
                                    label: Text(tr('Estável')),
                                  ),
                                  ButtonSegment(
                                    value: UpdateChannel.beta,
                                    label: Text(tr('Beta')),
                                  ),
                                ],
                                selected: {appUpdater.channel},
                                onSelectionChanged: (s) async {
                                  await appUpdater.setChannel(s.first);
                                  if (mounted) setState(() {});
                                },
                              ),
                            ),
                          ),
                      ]),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}
