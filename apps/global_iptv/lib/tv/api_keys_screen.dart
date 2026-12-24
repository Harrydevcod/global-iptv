import 'dart:async';
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/api_keys.dart';
import '../core/keys_share.dart';
import '../core/trailer_finder.dart';
import '../l10n/strings.dart';
import '../subtitles/subtitle_settings.dart';
import 'brand.dart';
import 'home_widgets.dart';

/// Definições > Chaves de API: todas as chaves num só sítio. Cola-se a chave
/// e a app reconhece de que serviço é, testa-a, guarda-a no cofre do sistema
/// e limpa a área de transferência.
class ApiKeysScreen extends StatefulWidget {
  const ApiKeysScreen({super.key, this.vault, this.subtitles, this.trailers});
  final ApiKeyVault? vault;
  final SubtitleSettings? subtitles;
  final TrailerFinder? trailers;

  @override
  State<ApiKeysScreen> createState() => _ApiKeysScreenState();
}

class _ApiKeysScreenState extends State<ApiKeysScreen> {
  ApiKeyVault get vault => widget.vault ?? apiKeys;
  bool ready = false;
  final testing = <ApiService>{};

  @override
  void initState() {
    super.initState();
    unawaited(
      vault.load().then((_) {
        if (mounted) setState(() => ready = true);
      }),
    );
  }

  /// Abre o envio pela rede local e mostra endereço e código para a TV.
  Future<void> sendToTv() async {
    final keys = {
      for (final s in ApiService.values)
        if (vault.has(s)) s: vault.key(s),
    };
    if (keys.isEmpty) {
      notify(tr('Ainda não há chaves guardadas neste aparelho.'));
      return;
    }
    final subs = widget.subtitles ?? subtitleSettings;
    final KeyShareServer share;
    try {
      share = await KeyShareServer.start(
        keys,
        extra: {'translate': subs.translateWith},
      );
    } on SocketException {
      notify(
        tr(
          'Não foi possível abrir o envio: este PC não está numa rede local, ou a porta {0} está ocupada.',
          [KeyShareServer.port],
        ),
      );
      return;
    }
    if (!mounted) {
      unawaited(share.close());
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (context) => _SendKeysDialog(share: share, count: keys.length),
    );
    unawaited(share.close());
  }

  void notify(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  /// Passa as chaves do cofre para as partes da app que as usam.
  void syncApp() {
    (widget.subtitles ?? subtitleSettings).reloadKeys();
    (widget.trailers ?? trailerFinder).reloadKeys();
  }

  Future<void> store(ApiService s, String key) async {
    await vault.set(s, key);
    syncApp();
    if (!mounted) return;
    setState(() {});
    await showKeysSaved(context, [s], vault: vault);
    if (mounted) setState(() {});
  }

  Future<void> test(ApiService s) async {
    if (!vault.has(s)) return;
    setState(() => testing.add(s));
    final result = await vault.check(s);
    if (!mounted) return;
    setState(() => testing.remove(s));
    notify('${apiServiceInfo[s]!.name}: ${statusText(result)}');
  }

  /// Lê a área de transferência, reconhece o serviço e guarda.
  Future<void> pasteSmart() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final raw = ApiKeyVault.cleanKey(data?.text ?? '');
    if (raw.isEmpty) {
      notify(tr('Copie primeiro a chave no site do serviço.'));
      return;
    }
    if (!mounted) return;
    final options = ApiKeyVault.detect(raw);
    final ApiService? service = options.length == 1
        ? options.first
        : await pickService(options.isEmpty ? ApiService.values : options);
    if (service == null) return;
    await clearClipboardIf(raw);
    await store(service, raw);
  }

  /// Apaga a chave da área de transferência (se ainda for a mesma), para
  /// não ficar no histórico do sistema.
  Future<void> clearClipboardIf(String key) async {
    try {
      final now = await Clipboard.getData(Clipboard.kTextPlain);
      if (ApiKeyVault.cleanKey(now?.text ?? '') == key) {
        await Clipboard.setData(const ClipboardData(text: ''));
      }
    } catch (_) {}
  }

  Future<ApiService?> pickService(List<ApiService> options) =>
      showDialog<ApiService>(
        context: context,
        builder: (context) => SimpleDialog(
          title: Text(tr('De que serviço é esta chave?')),
          children: [
            for (final s in options)
              SimpleDialogOption(
                key: ValueKey('servico-${s.name}'),
                onPressed: () => Navigator.pop(context, s),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(apiServiceInfo[s]!.name),
                ),
              ),
          ],
        ),
      );

  Future<void> typeKey(ApiService s) async {
    final field = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(apiServiceInfo[s]!.name),
        content: TextField(
          key: const ValueKey('campo-chave'),
          controller: field,
          autofocus: true,
          obscureText: true,
          decoration: InputDecoration(
            labelText: tr('Chave'),
            helperText: apiServiceInfo[s]!.where,
          ),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(tr('Cancelar')),
          ),
          FilledButton(
            key: const ValueKey('guardar-chave'),
            onPressed: () => Navigator.pop(context, field.text),
            child: Text(tr('Guardar')),
          ),
        ],
      ),
    );
    field.dispose();
    if (value == null || ApiKeyVault.cleanKey(value).isEmpty) return;
    // Colada no sítio errado? Avisa em vez de guardar às cegas.
    final kinds = ApiKeyVault.detect(value);
    if (kinds.isNotEmpty && !kinds.contains(s)) {
      final target = kinds.first;
      notify(
        tr('Esta chave parece ser de {0}. Guardada aí.', [
          apiServiceInfo[target]!.name,
        ]),
      );
      await store(target, value);
      return;
    }
    await store(s, value);
  }

  Future<void> remove(ApiService s) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('Apagar a chave {0}?', [apiServiceInfo[s]!.name])),
        content: Text(
          tr('{0} deixa de funcionar até colar outra chave.', [
            tr(apiServiceInfo[s]!.purpose),
          ]),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr('Cancelar')),
          ),
          FilledButton(
            key: const ValueKey('confirmar-apagar'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(tr('Apagar')),
          ),
        ],
      ),
    );
    if (yes != true) return;
    await vault.set(s, '');
    syncApp();
    if (mounted) setState(() {});
  }

  String statusText(KeyStatus status) => keyStatusText(status);

  Widget statusIcon(ApiService s) {
    if (testing.contains(s)) {
      return const SizedBox(
        width: 22,
        height: 22,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    }
    if (!vault.has(s)) return Icon(Icons.key_off_outlined, color: Brand.dim);
    return switch (vault.status(s)) {
      KeyStatus.ok => const Icon(Icons.check_circle, color: Colors.green),
      KeyStatus.invalid => Icon(Icons.error, color: Colors.red.shade300),
      KeyStatus.limited => Icon(Icons.hourglass_bottom, color: Brand.accent),
      _ => Icon(Icons.help_outline, color: Brand.dim),
    };
  }

  Widget serviceTile(ApiService s) {
    final info = apiServiceInfo[s]!;
    final has = vault.has(s);
    final subtitle = has
        ? '${ApiKeyVault.mask(vault.key(s))}  ${statusText(vault.status(s))}'
        : '${tr(info.purpose)}. ${tr('Onde obter: {0}', [info.where])}';
    return ListTile(
      key: ValueKey('chave-${s.name}'),
      leading: statusIcon(s),
      title: Text(info.name),
      subtitle: Text(subtitle),
      onTap: () => typeKey(s),
      trailing: Wrap(
        spacing: 4,
        children: [
          if (has)
            IconButton(
              key: ValueKey('testar-${s.name}'),
              tooltip: tr('Testar'),
              icon: const Icon(Icons.network_check),
              onPressed: testing.contains(s) ? null : () => test(s),
            ),
          if (has)
            IconButton(
              key: ValueKey('apagar-${s.name}'),
              tooltip: tr('Apagar'),
              icon: const Icon(Icons.delete_outline),
              onPressed: () => remove(s),
            ),
          if (!has)
            IconButton(
              tooltip: tr('Escrever a chave'),
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => typeKey(s),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(tr('Chaves de API'))),
    body: !ready
        ? const Center(child: CircularProgressIndicator())
        : Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: ListView(
                padding: homeSafePaddingOf(context),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: Text(
                      tr(
                        'Copie a chave no site do serviço e carregue em "Colar chave". A app reconhece o serviço, testa a chave e guarda-a cifrada neste aparelho. A chave nunca aparece inteira, nem no registo de erros nem no envio ao suporte.',
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FilledButton.icon(
                        key: const ValueKey('colar-chave'),
                        autofocus: true,
                        onPressed: pasteSmart,
                        icon: const Icon(Icons.content_paste),
                        label: Text(tr('Colar chave')),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        key: const ValueKey('enviar-chaves-tv'),
                        onPressed: sendToTv,
                        icon: const Icon(Icons.tv),
                        label: Text(tr('Enviar para a TV')),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final s in ApiService.values) serviceTile(s),
                ],
              ),
            ),
          ),
  );
}

String keyStatusText(KeyStatus status) => switch (status) {
  KeyStatus.ok => tr('a funcionar'),
  KeyStatus.invalid => tr('recusada pelo serviço'),
  KeyStatus.limited => tr('válida, mas chegou ao limite de hoje'),
  KeyStatus.offline => tr('não foi possível testar (sem internet?)'),
  KeyStatus.untested => tr('por testar'),
};

/// Confirmação depois de guardar chaves: diz o que ficou guardado (sempre
/// mascarado), testa cada chave no serviço e mostra o resultado. Sem
/// serviços, avisa que nada mudou.
Future<void> showKeysSaved(
  BuildContext context,
  List<ApiService> services, {
  ApiKeyVault? vault,
}) => showDialog<void>(
  context: context,
  builder: (_) => _KeysSavedDialog(services, vault ?? apiKeys),
);

/// Serviços cuja chave mudou entre dois retratos do cofre.
List<ApiService> changedKeys(
  Map<ApiService, String> before,
  ApiKeyVault vault,
) => [
  for (final s in ApiService.values)
    if ((before[s] ?? '') != vault.key(s)) s,
];

Map<ApiService, String> keysSnapshot(ApiKeyVault vault) => {
  for (final s in ApiService.values) s: vault.key(s),
};

class _KeysSavedDialog extends StatefulWidget {
  const _KeysSavedDialog(this.services, this.vault);
  final List<ApiService> services;
  final ApiKeyVault vault;

  @override
  State<_KeysSavedDialog> createState() => _KeysSavedDialogState();
}

class _KeysSavedDialogState extends State<_KeysSavedDialog> {
  final results = <ApiService, KeyStatus>{};

  @override
  void initState() {
    super.initState();
    for (final s in widget.services) {
      if (!widget.vault.has(s)) continue;
      unawaited(
        widget.vault.check(s).then((r) {
          if (mounted) setState(() => results[s] = r);
        }),
      );
    }
  }

  Widget row(ApiService s) {
    final name = apiServiceInfo[s]!.name;
    if (!widget.vault.has(s)) {
      return ListTile(
        key: ValueKey('guardada-${s.name}'),
        leading: Icon(Icons.delete_outline, color: Brand.dim),
        title: Text(name),
        subtitle: Text(tr('apagada')),
      );
    }
    final r = results[s];
    return ListTile(
      key: ValueKey('guardada-${s.name}'),
      leading: r == null
          ? const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(
              r == KeyStatus.ok
                  ? Icons.check_circle
                  : r == KeyStatus.invalid
                  ? Icons.error
                  : Icons.help_outline,
              color: r == KeyStatus.ok
                  ? Colors.green
                  : r == KeyStatus.invalid
                  ? Colors.red.shade300
                  : Brand.accent,
            ),
      title: Text(name),
      subtitle: Text(
        '${ApiKeyVault.mask(widget.vault.key(s))}  '
        '${r == null ? tr('a testar…') : keyStatusText(r)}',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final empty = widget.services.isEmpty;
    final anyBad = results.values.any((r) => r == KeyStatus.invalid);
    return AlertDialog(
      key: const ValueKey('chaves-guardadas'),
      title: Text(empty ? tr('Nada mudou') : tr('Chaves guardadas')),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                empty
                    ? tr('As chaves já estavam guardadas assim.')
                    : tr(
                        'Ficaram guardadas cifradas neste aparelho. A testar cada uma no serviço:',
                      ),
              ),
              const SizedBox(height: 8),
              for (final s in widget.services) row(s),
              if (anyBad)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    tr(
                      'Uma chave recusada fica guardada na mesma. Confirme se a copiou inteira, sem espaços, e se a API está ativa na conta.',
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        FilledButton(
          key: const ValueKey('ok-chaves'),
          autofocus: true,
          onPressed: () => Navigator.pop(context),
          child: Text(tr('OK')),
        ),
      ],
    );
  }
}

/// Endereço e código para escrever na TV; fecha sozinho quando a TV recebe.
class _SendKeysDialog extends StatefulWidget {
  const _SendKeysDialog({required this.share, required this.count});
  final KeyShareServer share;
  final int count;

  @override
  State<_SendKeysDialog> createState() => _SendKeysDialogState();
}

class _SendKeysDialogState extends State<_SendKeysDialog> {
  bool? sent;
  late final ends = DateTime.now().add(KeyShareServer.ttl);
  Timer? tick;

  @override
  void initState() {
    super.initState();
    tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    unawaited(
      widget.share.sent.then((ok) {
        if (mounted) setState(() => sent = ok);
      }),
    );
  }

  @override
  void dispose() {
    tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final left = ends.difference(DateTime.now());
    final big = Theme.of(
      context,
    ).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700);
    final share = widget.share;
    return AlertDialog(
      title: Text(tr('Enviar chaves para a TV')),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (sent == true)
              Text(
                tr('A TV recebeu {0} chaves.', [widget.count]),
                key: const ValueKey('chaves-enviadas'),
              )
            else if (sent == false)
              Text(tr('O envio terminou sem a TV receber as chaves.'))
            else ...[
              Text(
                tr(
                  'Na TV, abra Definições > Chaves de API > Receber do PC e escreva:',
                ),
              ),
              const SizedBox(height: 12),
              Text(tr('Endereço do PC')),
              SelectableText(share.ip, style: big),
              const SizedBox(height: 8),
              Text(tr('Código')),
              SelectableText(
                share.pin,
                key: const ValueKey('codigo-envio'),
                style: big,
              ),
              const SizedBox(height: 12),
              Text(
                tr(
                  'A TV e o PC têm de estar na mesma rede. Se o Windows perguntar, permita o acesso em redes privadas. Fecha em {0}:{1}.',
                  [
                    left.inMinutes,
                    (left.inSeconds % 60).toString().padLeft(2, '0'),
                  ],
                ),
                style: TextStyle(color: Brand.muted),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(sent == null ? tr('Cancelar') : tr('Fechar')),
        ),
      ],
    );
  }
}
