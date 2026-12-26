import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:window_manager/window_manager.dart';

import '../core/trailer_finder.dart';
import '../core/trailer_source.dart';
import '../core/xtream.dart';
import '../l10n/strings.dart';
import 'desktop_fullscreen.dart';

/// Windows: ambiente do WebView2 com pasta de dados própria em AppData
/// (não ao lado do .exe). Depois de a app fechar mal, a pasta antiga pode
/// ficar presa a um processo do WebView2 e o leitor não arranca ("Cannot
/// create the InAppWebView instance"); "Tentar de novo" usa outra pasta.
Future<WebViewEnvironment?>? _trailerEnv;
int _trailerEnvSlot = 0;

Future<WebViewEnvironment?> trailerWebViewEnvironment({bool fresh = false}) {
  if (!Platform.isWindows) return Future.value(null);
  if (fresh) {
    _trailerEnvSlot++;
    _trailerEnv = null;
  }
  return _trailerEnv ??= () async {
    try {
      final base = await getApplicationSupportDirectory();
      final folder =
          '${base.path}${Platform.pathSeparator}WebView2-sw'
          '${_trailerEnvSlot == 0 ? '' : '-$_trailerEnvSlot'}';
      return await WebViewEnvironment.create(
        settings: WebViewEnvironmentSettings(
          userDataFolder: folder,
          // Sem aceleração gráfica: com alguns controladores Intel o
          // WebView2 não cria a vista ou faz a app fechar.
          additionalBrowserArguments: '--disable-gpu --disable-gpu-compositing',
        ),
      );
    } catch (_) {
      return null;
    }
  }();
}

/// Caminho do Microsoft Edge no Windows (null se não existir).
String? edgePath({Map<String, String>? env}) {
  final e = env ?? Platform.environment;
  for (final base in [
    e['ProgramFiles(x86)'],
    e['ProgramFiles'],
    e['LOCALAPPDATA'],
  ]) {
    if (base == null) continue;
    final path = '$base\\Microsoft\\Edge\\Application\\msedge.exe';
    if (File(path).existsSync()) return path;
  }
  return null;
}

/// Endereço a abrir na janela do trailer (vídeo do YouTube com arranque
/// automático; outros endereços ficam como estão).
Uri trailerWindowUrl(Uri url) {
  final id = youtubeIdOf(url.toString());
  if (id == null) return url;
  return Uri.https('www.youtube.com', '/watch', {'v': id, 'autoplay': '1'});
}

/// Abre o trailer numa janela do Edge em modo aplicação (sem barra de
/// endereços), centrada sobre a app e com 16:9. Devolve false se não deu.
Future<bool> openTrailerWindow(Uri url) async {
  final edge = edgePath();
  if (edge == null) return false;
  var args = <String>[];
  try {
    final r = await windowManager.getBounds();
    final w = math.min(1280.0, r.width * 0.75).round();
    final h = (w * 9 / 16).round() + 40;
    final x = (r.left + (r.width - w) / 2).round();
    final y = (r.top + (r.height - h) / 2).round();
    args = ['--window-size=$w,$h', '--window-position=$x,$y'];
  } catch (_) {}
  try {
    await Process.start(edge, [
      '--app=${trailerWindowUrl(url)}',
      ...args,
    ], mode: ProcessStartMode.detached);
    return true;
  } catch (_) {
    return false;
  }
}

/// Windows: marca "trailer aberto". Se a app fechar de repente com o
/// trailer aberto, a marca fica e, da vez seguinte, a app não volta a abrir
/// o leitor interno sem perguntar (abre no YouTube ou tenta de novo).
Future<File?> _trailerMark() async {
  if (!Platform.isWindows) return null;
  try {
    final base = await getApplicationSupportDirectory();
    return File('${base.path}${Platform.pathSeparator}trailer-aberto.marca');
  } catch (_) {
    return null;
  }
}

Future<bool> trailerCrashedBefore() async =>
    (await _trailerMark())?.existsSync() ?? false;

Future<void> setTrailerOpen(bool open) async {
  final f = await _trailerMark();
  if (f == null) return;
  try {
    if (open) {
      f.writeAsStringSync(DateTime.now().toIso8601String());
    } else if (f.existsSync()) {
      f.deleteSync();
    }
  } catch (_) {}
}

/// Windows: o WebView2 da Microsoft está instalado? (null noutros sistemas
/// ou se não der para saber).
Future<bool?> webView2Installed() async {
  if (!Platform.isWindows) return null;
  try {
    return await WebViewEnvironment.getAvailableVersion() != null;
  } catch (_) {
    return null;
  }
}

/// Comandos para o leitor do trailer (JavaScript na página do YouTube).
typedef TrailerCommand = void Function(String js);

/// O que mostrar: a página do leitor (vídeo conhecido) ou uma página do
/// YouTube (pesquisa, quando não se sabe qual é o trailer).
typedef TrailerContent = ({String? html, Uri? page});

/// Constrói a vista do leitor. Nos testes é substituída.
typedef TrailerViewBuilder =
    Widget Function(
      TrailerContent content,
      void Function(String reason) onError,
      void Function(TrailerCommand send) onReady,
    );

/// Mostra o trailer dentro da app: recolhido (janela no ecrã) ou em ecrã
/// inteiro, conforme [mode] (por defeito, a escolha de Definições).
Future<void> showTrailer(
  BuildContext context,
  Uri url, {
  String title = 'Trailer',
  TrailerMode? mode,
  TrailerViewBuilder? viewBuilder,
}) async {
  // Windows: o componente WebView2 do flutter_inappwebview faz a app fechar
  // em alguns PCs (falha de acesso dentro do plugin). O trailer abre numa
  // janela própria do Edge, sem barras, por cima da app; se falhar, nunca
  // leva a app consigo.
  if (viewBuilder == null && Platform.isWindows) {
    if (await openTrailerWindow(url)) return;
    await launchUrl(url, mode: LaunchMode.externalApplication);
    return;
  }
  if (mode == null) await trailerFinder.load();
  if (!context.mounted) return;
  final chosen = mode ?? trailerFinder.mode;
  var next = chosen;
  final navigator = Navigator.of(context);
  void toggle() {
    next = next == TrailerMode.compact
        ? TrailerMode.fullscreen
        : TrailerMode.compact;
    navigator.pop(true);
  }

  final switched = chosen == TrailerMode.compact
      ? await showDialog<bool>(
          context: context,
          barrierColor: const Color(0x99000000),
          builder: (dialogContext) {
            final size = MediaQuery.sizeOf(dialogContext);
            final width = math.min(960.0, size.width * 0.72);
            return Dialog(
              key: const ValueKey('trailer-recolhido'),
              backgroundColor: Colors.black,
              insetPadding: const EdgeInsets.all(24),
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              child: SizedBox(
                width: width,
                height: math.min(width * 9 / 16, size.height * 0.85),
                child: TrailerScreen(
                  url: url,
                  title: title,
                  compact: true,
                  onToggleSize: toggle,
                  viewBuilder: viewBuilder,
                ),
              ),
            );
          },
        )
      : await navigator.push<bool>(
          MaterialPageRoute(
            builder: (_) => TrailerScreen(
              url: url,
              title: title,
              onToggleSize: toggle,
              viewBuilder: viewBuilder,
            ),
          ),
        );
  if (switched == true && context.mounted) {
    await showTrailer(
      context,
      url,
      title: title,
      mode: next,
      viewBuilder: viewBuilder,
    );
  }
}

/// Trailer de um título: o do catálogo; senão procura no TMDB/YouTube
/// (chaves em Definições); senão abre a pesquisa do YouTube dentro da app.
Future<void> playTrailerFor(
  BuildContext context,
  XtreamItem item, {
  Uri? catalogUrl,
}) async {
  var url = catalogUrl;
  if (url == null) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.showSnackBar(
      SnackBar(
        content: Text(tr('A procurar o trailer…')),
        duration: Duration(seconds: 2),
      ),
    );
    url = await trailerFinder.find(item);
    messenger?.hideCurrentSnackBar();
  }
  if (!context.mounted) return;
  await showTrailer(context, url ?? youtubeSearchUrl(item), title: item.name);
}

/// Trailer dentro da app no leitor oficial do YouTube. OK/espaço pausa,
/// setas ±10 s, Voltar/Esc fecha. Se o YouTube não deixar (vídeo bloqueado,
/// sem WebView na box), oferece abrir fora.
class TrailerScreen extends StatefulWidget {
  const TrailerScreen({
    super.key,
    required this.url,
    this.title = 'Trailer',
    this.compact = false,
    this.onToggleSize,
    this.viewBuilder,
  });

  final Uri url;
  final String title;

  /// Janela recolhida (dentro de um diálogo) em vez de ecrã inteiro.
  final bool compact;

  /// Botão "Ecrã inteiro" / "Recolher".
  final VoidCallback? onToggleSize;
  final TrailerViewBuilder? viewBuilder;

  @override
  State<TrailerScreen> createState() => _TrailerScreenState();
}

class _TrailerScreenState extends State<TrailerScreen> {
  late final String? id = youtubeIdOf(widget.url.toString());
  late final bool youtubePage =
      id == null &&
      widget.url.scheme == 'https' &&
      widget.url.host.endsWith('youtube.com');
  String? error;
  TrailerCommand? send;

  /// O erro deixa tentar de novo (o leitor não arrancou).
  bool retryable = false;

  /// Windows: ambiente do WebView2 pronto (noutros sistemas, logo).
  bool envReady = !Platform.isWindows;
  WebViewEnvironment? env;
  int attempt = 0;
  bool created = false;
  Timer? watchdog;

  /// Botões por cima do vídeo: aparecem ao mexer o rato, tocar ou carregar
  /// numa tecla, e escondem-se sozinhos.
  bool controls = true;
  Timer? hideTimer;

  @override
  void initState() {
    super.initState();
    if (id == null && !youtubePage) {
      error = tr('Este trailer não é do YouTube.');
    }
    if (!widget.compact) unawaited(desktopFullScreen.hold());
    showControls();
    if (widget.viewBuilder == null && Platform.isWindows) {
      unawaited(prepareWindows());
    } else {
      envReady = true;
    }
  }

  bool marked = false;

  Future<void> prepareWindows({bool fresh = false}) async {
    if (!fresh && await trailerCrashedBefore()) {
      fail(
        tr(
          'Da última vez, a app fechou ao abrir o trailer. Abra-o no YouTube ou tente de novo dentro da app.',
        ),
        canRetry: true,
      );
      return;
    }
    final installed = await webView2Installed();
    if (installed == false) {
      fail(
        tr(
          'Falta o WebView2 da Microsoft neste PC. Instale-o (grátis, em microsoft.com/edge/webview2) ou abra o trailer no YouTube.',
        ),
      );
      return;
    }
    final e = await trailerWebViewEnvironment(fresh: fresh);
    if (!mounted) return;
    await setTrailerOpen(true);
    marked = true;
    if (!mounted) return;
    setState(() {
      env = e;
      envReady = true;
    });
  }

  @override
  void dispose() {
    watchdog?.cancel();
    hideTimer?.cancel();
    if (marked) unawaited(setTrailerOpen(false));
    if (!widget.compact) unawaited(desktopFullScreen.release());
    super.dispose();
  }

  void showControls() {
    hideTimer?.cancel();
    if (!controls && mounted) setState(() => controls = true);
    hideTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && error == null) setState(() => controls = false);
    });
  }

  void fail(String reason, {bool canRetry = false}) {
    if (!mounted || error != null) return;
    watchdog?.cancel();
    setState(() {
      error = reason;
      retryable = canRetry;
      controls = true;
    });
  }

  Future<void> retry() async {
    setState(() {
      error = null;
      retryable = false;
      created = false;
      envReady = !Platform.isWindows;
      attempt++;
    });
    if (Platform.isWindows && widget.viewBuilder == null) {
      await prepareWindows(fresh: true);
    }
  }

  void close() => Navigator.maybePop(context);

  Future<void> openOutside() async {
    await launchUrl(widget.url, mode: LaunchMode.externalApplication);
    if (mounted) close();
  }

  Widget webView(
    TrailerContent content,
    void Function(String reason) onError,
    void Function(TrailerCommand send) onReady,
  ) => InAppWebView(
    key: ValueKey('trailer-web-$attempt'),
    webViewEnvironment: env,
    initialData: content.html == null
        ? null
        : InAppWebViewInitialData(
            data: content.html!,
            baseUrl: WebUri('https://www.youtube-nocookie.com'),
          ),
    initialUrlRequest: content.page == null
        ? null
        : URLRequest(url: WebUri.uri(content.page!)),
    initialSettings: InAppWebViewSettings(
      mediaPlaybackRequiresUserGesture: false,
      allowsInlineMediaPlayback: true,
      transparentBackground: true,
      supportZoom: false,
    ),
    // Na pesquisa, só páginas do YouTube (o resto abre fora da app).
    shouldOverrideUrlLoading: (_, action) async {
      final host = action.request.url?.host ?? '';
      if (content.page == null ||
          host.endsWith('youtube.com') ||
          host.endsWith('youtube-nocookie.com') ||
          host.endsWith('google.com') ||
          host.endsWith('gstatic.com')) {
        return NavigationActionPolicy.ALLOW;
      }
      return NavigationActionPolicy.CANCEL;
    },
    onWebViewCreated: (c) {
      created = true;
      watchdog?.cancel();
      c.addJavaScriptHandler(
        handlerName: 'error',
        callback: (args) {
          final code = args.isEmpty ? null : args.first;
          onError(
            code == 101 || code == 150 || code == 153
                ? tr('O dono deste trailer não deixa vê-lo fora do YouTube.')
                : tr('Não foi possível tocar o trailer aqui.'),
          );
        },
      );
      onReady((js) => unawaited(c.evaluateJavascript(source: js)));
    },
    onReceivedError: (_, request, _) {
      if (request.isForMainFrame ?? false) {
        onError(tr('Sem ligação ao YouTube.'));
      }
    },
  );

  Widget player() {
    final TrailerContent content = id != null
        ? (html: trailerEmbedHtml(id!), page: null)
        : (html: null, page: widget.url);
    void ready(TrailerCommand s) => send = s;
    final build = widget.viewBuilder;
    if (build != null) return build(content, fail, ready);
    if (!envReady) {
      return const Center(child: CircularProgressIndicator());
    }
    // Se o WebView não arrancar (erro só aparece no registo), não fica um
    // ecrã preto: ao fim de 10 s mostra o erro com "Tentar de novo".
    if (!created && (watchdog == null || !watchdog!.isActive)) {
      watchdog = Timer(const Duration(seconds: 10), () {
        if (!created) {
          fail(tr('O leitor do trailer não arrancou.'), canRetry: true);
        }
      });
    }
    try {
      return webView(content, fail, ready);
    } catch (_) {
      // Box sem WebView: fica a opção de abrir no YouTube.
      scheduleMicrotask(
        () =>
            fail(tr('Este aparelho não consegue mostrar o leitor do YouTube.')),
      );
      return const SizedBox.shrink();
    }
  }

  void command(String js) {
    // Na página de pesquisa as teclas são da própria página.
    if (id != null) send?.call(js);
  }

  @override
  Widget build(BuildContext context) {
    final titleText = youtubePage
        ? tr('Trailer   {0} (pesquisa no YouTube)', [widget.title])
        : 'Trailer   ${widget.title}';
    // Barra por cima do vídeo, como na app da TV: fechar, título, ecrã
    // inteiro/recolher e abrir no YouTube.
    final bar = DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xCC000000), Color(0x00000000)],
        ),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(8, widget.compact ? 4 : 8, 8, 24),
        child: Row(
          children: [
            IconButton(
              key: const ValueKey('trailer-fechar'),
              tooltip: tr('Fechar (Voltar)'),
              onPressed: close,
              color: Colors.white,
              icon: Icon(widget.compact ? Icons.close : Icons.arrow_back),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                titleText,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: widget.compact ? 15 : 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (widget.onToggleSize != null)
              IconButton(
                key: const ValueKey('trailer-tamanho'),
                tooltip: widget.compact ? tr('Ecrã inteiro') : tr('Recolher'),
                onPressed: widget.onToggleSize,
                color: Colors.white,
                icon: Icon(
                  widget.compact ? Icons.fullscreen : Icons.fullscreen_exit,
                ),
              ),
            if (error == null)
              IconButton(
                key: const ValueKey('trailer-abrir-fora'),
                tooltip: tr('Abrir na app do YouTube'),
                onPressed: () => unawaited(openOutside()),
                color: Colors.white,
                icon: const Icon(Icons.open_in_new, size: 20),
              ),
            if (!widget.compact)
              IconButton(
                key: const ValueKey('trailer-fechar-canto'),
                tooltip: tr('Fechar'),
                onPressed: close,
                color: Colors.white,
                icon: const Icon(Icons.close),
              ),
          ],
        ),
      ),
    );
    final body = Listener(
      behavior: HitTestBehavior.translucent,
      onPointerHover: (_) => showControls(),
      onPointerDown: (_) => showControls(),
      child: Stack(
        fit: StackFit.expand,
        children: [
          error == null ? player() : failure(),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: IgnorePointer(
              ignoring: !controls,
              child: AnimatedOpacity(
                opacity: controls ? 1 : 0,
                duration: const Duration(milliseconds: 200),
                child: bar,
              ),
            ),
          ),
        ],
      ),
    );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): close,
        const SingleActivator(LogicalKeyboardKey.arrowUp): showControls,
        const SingleActivator(LogicalKeyboardKey.arrowDown): showControls,
        const SingleActivator(LogicalKeyboardKey.keyF): () =>
            widget.onToggleSize?.call(),
        const SingleActivator(LogicalKeyboardKey.goBack): close,
        const SingleActivator(LogicalKeyboardKey.select): () =>
            command('toggle()'),
        const SingleActivator(LogicalKeyboardKey.enter): () =>
            command('toggle()'),
        const SingleActivator(LogicalKeyboardKey.space): () =>
            command('toggle()'),
        const SingleActivator(LogicalKeyboardKey.mediaPlayPause): () =>
            command('toggle()'),
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
            command('jump(-10)'),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
            command('jump(10)'),
      },
      child: Focus(
        autofocus: true,
        child: widget.compact
            ? Material(color: Colors.black, child: body)
            : Scaffold(
                backgroundColor: Colors.black,
                body: SafeArea(child: body),
              ),
      ),
    );
  }

  Widget failure() => Center(
    key: const ValueKey('trailer-erro'),
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.smart_display_outlined, size: 48),
          const SizedBox(height: 12),
          Text(error!, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              if (retryable)
                FilledButton.icon(
                  key: const ValueKey('trailer-tentar'),
                  autofocus: true,
                  onPressed: () => unawaited(retry()),
                  icon: const Icon(Icons.refresh),
                  label: Text(tr('Tentar de novo')),
                ),
              FilledButton.icon(
                key: const ValueKey('trailer-youtube'),
                autofocus: !retryable,
                onPressed: () => unawaited(openOutside()),
                icon: const Icon(Icons.open_in_new),
                label: Text(tr('Abrir no YouTube')),
              ),
              OutlinedButton(
                key: const ValueKey('trailer-fechar-erro'),
                onPressed: close,
                child: Text(tr('Fechar')),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
