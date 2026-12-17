import 'dart:async';

// Mesma biblioteca Material usada pelo resto da app durante a migração.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../core/source_store.dart';
import '../core/xtream.dart';
import 'app_config.dart';

enum _Stage { loading, login, blocked, offline, ready }

typedef ClientFactory =
    XtreamClient Function(String server, String username, String password);

/// Entrada da app: pede utilizador e palavra-passe IPTV, confirma a conta no
/// servidor e abre o catálogo. Não depende de nenhum sistema externo.
class AccountGate extends StatefulWidget {
  const AccountGate({
    super.key,
    required this.config,
    required this.homeBuilder,
    this.store,
    this.clientFactory,
    this.devToolsBuilder,
    this.now = DateTime.now,
  });

  final AppConfig config;

  /// Catálogo do cliente. `accountMenu` deve ir para a barra superior.
  final Widget Function(
    BuildContext context,
    SavedSource source,
    Widget accountMenu,
  )
  homeBuilder;
  final SourceStore? store;
  final ClientFactory? clientFactory;
  final WidgetBuilder? devToolsBuilder;
  final DateTime Function() now;

  @override
  State<AccountGate> createState() => _AccountGateState();
}

class _AccountGateState extends State<AccountGate> {
  late final SourceStore store = widget.store ?? SourceStore.account();
  final username = TextEditingController();
  final password = TextEditingController();
  late final server = TextEditingController(
    text: widget.config.defaultServer.trim(),
  );
  _Stage stage = _Stage.loading;
  SavedSource? source;
  XtreamAccount? account;
  String? notice;
  bool busy = false;
  late bool showServer = !widget.config.hasDefaultServer;

  @override
  void initState() {
    super.initState();
    unawaited(start());
  }

  @override
  void dispose() {
    username.dispose();
    password.dispose();
    server.dispose();
    super.dispose();
  }

  XtreamClient makeClient(String url, String user, String pass) =>
      widget.clientFactory?.call(url, user, pass) ??
      XtreamClient(server: url, username: user, password: pass);

  Future<void> start() async {
    SavedSource? saved;
    try {
      final all = await store.read();
      saved = all.isEmpty ? null : all.last;
    } catch (_) {
      saved = null;
    }
    if (!mounted) return;
    if (saved == null) {
      setState(() => stage = _Stage.login);
      return;
    }
    source = saved;
    await verify();
  }

  /// Confirma a conta guardada no servidor.
  Future<void> verify() async {
    final current = source;
    if (current == null) return;
    setState(() => busy = true);
    XtreamClient? client;
    try {
      client = makeClient(current.server, current.username, current.password);
      final info = await client.accountInfo(now: widget.now());
      if (!mounted) return;
      setState(() {
        account = info;
        busy = false;
        notice = null;
        stage = info.status == XtreamAccountStatus.active
            ? _Stage.ready
            : _Stage.blocked;
      });
    } on XtreamAuthException {
      // A palavra-passe mudou ou a conta foi apagada: volta a pedir login.
      await store.save([]);
      if (!mounted) return;
      setState(() {
        source = null;
        busy = false;
        username.text = current.username;
        notice = 'A sua palavra-passe deixou de ser aceite. Entre novamente.';
        stage = _Stage.login;
      });
    } on XtreamException catch (e) {
      if (!mounted) return;
      setState(() {
        busy = false;
        notice = e.message;
        stage = _Stage.offline;
      });
    } finally {
      client?.close();
    }
  }

  Future<void> login() async {
    final user = username.text.trim();
    final pass = password.text;
    final url = server.text.trim();
    if (user.isEmpty || pass.isEmpty) {
      setState(() => notice = 'Preencha o utilizador e a palavra-passe.');
      return;
    }
    if (url.isEmpty) {
      setState(() {
        showServer = true;
        notice = 'Indique o endereço do servidor.';
      });
      return;
    }
    setState(() {
      busy = true;
      notice = null;
    });
    XtreamClient? client;
    try {
      client = makeClient(url, user, pass);
      final info = await client.accountInfo(now: widget.now());
      if (info.status != XtreamAccountStatus.active) {
        throw XtreamException(blockedMessage(info));
      }
      final saved = SavedSource(
        name: widget.config.appName,
        server: client.base.toString(),
        username: user,
        password: pass,
      );
      await store.save([saved]);
      if (!mounted) return;
      password.clear();
      setState(() {
        source = saved;
        account = info;
        busy = false;
        stage = _Stage.ready;
      });
    } on XtreamException catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          notice = e.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          notice = 'Não foi possível guardar a sessão neste dispositivo.';
        });
      }
    } finally {
      client?.close();
    }
  }

  Future<void> signOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Terminar sessão?'),
        content: const Text(
          'Vai precisar do utilizador e da palavra-passe para voltar a ver.',
        ),
        actions: [
          TextButton(
            autofocus: true,
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Terminar'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await forget();
  }

  Future<void> forget() async {
    try {
      await store.save([]);
    } catch (_) {
      // Mesmo sem armazenamento, a sessão em memória é descartada.
    }
    if (!mounted) return;
    setState(() {
      username.text = source?.username ?? '';
      source = null;
      account = null;
      notice = null;
      stage = _Stage.login;
    });
  }

  static String formatDate(DateTime date) {
    final local = date.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(local.day)}/${two(local.month)}/${local.year}';
  }

  String blockedMessage(XtreamAccount info) => switch (info.status) {
    XtreamAccountStatus.expired =>
      info.expiresAt == null
          ? 'A sua subscrição expirou. Renove para voltar a ver.'
          : 'A sua subscrição expirou em ${formatDate(info.expiresAt!)}. '
                'Renove para voltar a ver.',
    XtreamAccountStatus.suspended =>
      'A sua conta está suspensa. Contacte o apoio ao cliente.',
    XtreamAccountStatus.active => '',
  };

  Widget accountMenu() => PopupMenuButton<String>(
    tooltip: 'Conta',
    icon: const Icon(Icons.account_circle_outlined),
    onSelected: (value) {
      if (value == 'signout') unawaited(signOut());
    },
    itemBuilder: (_) => [
      PopupMenuItem<String>(
        enabled: false,
        child: Text(source?.username ?? ''),
      ),
      PopupMenuItem<String>(
        enabled: false,
        child: Text(
          account?.expiresAt == null
              ? 'Subscrição sem data de fim'
              : 'Válida até ${formatDate(account!.expiresAt!)}',
        ),
      ),
      const PopupMenuItem<String>(
        value: 'signout',
        child: Text('Terminar sessão'),
      ),
    ],
  );

  /// Aviso de renovação quando faltam 7 dias ou menos.
  String? get expiryWarning {
    final expires = account?.expiresAt;
    if (expires == null) return null;
    final left = expires.difference(widget.now().toUtc());
    if (left > const Duration(days: 7) || left.isNegative) return null;
    final days = left.inDays;
    return days == 0
        ? 'A sua subscrição termina hoje.'
        : 'A sua subscrição termina em $days ${days == 1 ? 'dia' : 'dias'}.';
  }

  @override
  Widget build(BuildContext context) => switch (stage) {
    _Stage.loading => const Scaffold(
      body: Center(child: CircularProgressIndicator()),
    ),
    _Stage.ready => Column(
      children: [
        if (expiryWarning != null)
          Material(
            color: const Color(0xff7a4a00),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline, size: 18),
                    const SizedBox(width: 10),
                    Expanded(child: Text(expiryWarning!)),
                  ],
                ),
              ),
            ),
          ),
        Expanded(child: widget.homeBuilder(context, source!, accountMenu())),
      ],
    ),
    _Stage.blocked => _MessageScreen(
      icon: account?.status == XtreamAccountStatus.expired
          ? Icons.event_busy
          : Icons.pause_circle_outline,
      title: account?.status == XtreamAccountStatus.expired
          ? 'Subscrição expirada'
          : 'Conta suspensa',
      message: account == null ? '' : blockedMessage(account!),
      support: widget.config.supportContact,
      busy: busy,
      onRetry: verify,
      onSignOut: forget,
    ),
    _Stage.offline => _MessageScreen(
      icon: Icons.wifi_off,
      title: 'Sem ligação ao servidor',
      message: notice ?? 'Verifique a ligação à internet e tente novamente.',
      support: widget.config.supportContact,
      busy: busy,
      onRetry: verify,
      onSignOut: forget,
    ),
    _Stage.login => loginView(),
  };

  Widget? devToolsButton() {
    final builder = widget.devToolsBuilder;
    if (!widget.config.devTools || builder == null) return null;
    return TextButton.icon(
      onPressed: () =>
          Navigator.push(context, MaterialPageRoute<void>(builder: builder)),
      icon: const Icon(Icons.build_outlined),
      label: const Text('Ferramentas de teste'),
    );
  }

  Widget loginView() => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: AutofillGroup(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    widget.config.appName.toUpperCase(),
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1,
                    ),
                  ),
                  const SizedBox(height: 28),
                  const Text(
                    'Entrar',
                    style: TextStyle(fontSize: 30, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Use o utilizador e a palavra-passe da sua subscrição IPTV.',
                    style: TextStyle(fontSize: 17, color: Color(0xffb6bfd3)),
                  ),
                  const SizedBox(height: 26),
                  TextField(
                    controller: username,
                    autofocus: true,
                    enabled: !busy,
                    autocorrect: false,
                    enableSuggestions: false,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.username],
                    decoration: const InputDecoration(
                      labelText: 'Utilizador',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: password,
                    enabled: !busy,
                    obscureText: true,
                    autocorrect: false,
                    enableSuggestions: false,
                    textInputAction: TextInputAction.go,
                    autofillHints: const [AutofillHints.password],
                    onSubmitted: (_) {
                      if (!busy) unawaited(login());
                    },
                    decoration: const InputDecoration(
                      labelText: 'Palavra-passe',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  if (showServer) ...[
                    const SizedBox(height: 14),
                    TextField(
                      controller: server,
                      enabled: !busy,
                      keyboardType: TextInputType.url,
                      autocorrect: false,
                      decoration: const InputDecoration(
                        labelText: 'Servidor',
                        hintText: 'https://servidor:porta',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],
                  if (notice != null) ...[
                    const SizedBox(height: 14),
                    Text(
                      notice!,
                      style: const TextStyle(
                        color: Colors.orangeAccent,
                        fontSize: 16,
                      ),
                    ),
                  ],
                  const SizedBox(height: 22),
                  FilledButton(
                    onPressed: busy ? null : login,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(56),
                    ),
                    child: Text(
                      busy ? 'A entrar…' : 'Entrar',
                      style: const TextStyle(fontSize: 18),
                    ),
                  ),
                  if (!showServer) ...[
                    const SizedBox(height: 10),
                    TextButton(
                      onPressed: () => setState(() => showServer = true),
                      child: const Text('Opções avançadas'),
                    ),
                  ],
                  if (widget.config.supportContact.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text(
                      'Apoio ao cliente: ${widget.config.supportContact}',
                      style: const TextStyle(color: Color(0xffb6bfd3)),
                    ),
                  ],
                  ?devToolsButton(),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _MessageScreen extends StatelessWidget {
  const _MessageScreen({
    required this.icon,
    required this.title,
    required this.message,
    required this.onRetry,
    required this.onSignOut,
    this.support = '',
    this.busy = false,
  });

  final IconData icon;
  final String title, message, support;
  final bool busy;
  final Future<void> Function() onRetry;
  final Future<void> Function() onSignOut;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 72, color: const Color(0xffa77cff)),
                const SizedBox(height: 20),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 18,
                    color: Color(0xffb6bfd3),
                  ),
                ),
                if (support.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  Text(
                    'Apoio ao cliente: $support',
                    style: const TextStyle(fontSize: 17),
                  ),
                ],
                const SizedBox(height: 26),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  alignment: WrapAlignment.center,
                  children: [
                    FilledButton(
                      autofocus: true,
                      onPressed: busy ? null : onRetry,
                      child: Text(
                        busy ? 'A verificar…' : 'Verificar novamente',
                      ),
                    ),
                    OutlinedButton(
                      onPressed: busy ? null : onSignOut,
                      child: const Text('Usar outra conta'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
