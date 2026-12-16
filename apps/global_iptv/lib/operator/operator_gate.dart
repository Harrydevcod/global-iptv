import 'dart:async';

// Mesma biblioteca Material usada pelo resto da app durante a migração.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'activation_api.dart';
import 'operator_config.dart';
import 'session_store.dart';

enum _Stage { loading, notConfigured, activation, suspended, offline, ready }

/// Porta de entrada da app do operador: só deixa ver o catálogo a
/// dispositivos ativados com conta ativa no ISPM.
class OperatorGate extends StatefulWidget {
  const OperatorGate({
    super.key,
    required this.config,
    required this.api,
    required this.store,
    required this.homeBuilder,
    this.devToolsBuilder,
    this.deviceName = 'Android TV',
    this.now = DateTime.now,
  });

  final OperatorConfig config;
  final ActivationApi? api;
  final SessionStore store;

  /// Catálogo do cliente. `accountMenu` deve ir para a barra superior.
  final Widget Function(
    BuildContext context,
    OperatorSession session,
    Widget accountMenu,
  )
  homeBuilder;
  final WidgetBuilder? devToolsBuilder;
  final String deviceName;
  final DateTime Function() now;

  @override
  State<OperatorGate> createState() => _OperatorGateState();
}

class _OperatorGateState extends State<OperatorGate>
    with WidgetsBindingObserver {
  static const _recheckAfter = Duration(hours: 1);
  _Stage stage = _Stage.loading;
  OperatorSession? session;
  String? notice;
  bool busy = false;
  final code = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(start());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    code.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final current = session;
    if (state == AppLifecycleState.resumed &&
        current != null &&
        widget.now().toUtc().difference(current.lastCheckedAt) >
            _recheckAfter) {
      unawaited(verify(current));
    }
  }

  Future<void> start() async {
    if (!widget.config.hasPortal || widget.api == null) {
      setState(() => stage = _Stage.notConfigured);
      return;
    }
    OperatorSession? saved;
    try {
      saved = await widget.store.read();
    } catch (_) {
      saved = null;
    }
    if (!mounted) return;
    if (saved == null) {
      setState(() => stage = _Stage.activation);
      return;
    }
    setState(() => session = saved);
    await verify(saved);
  }

  /// Confirma a conta no portal. Sem rede, usa o último estado conhecido
  /// durante o período de tolerância definido na configuração.
  Future<void> verify(OperatorSession current) async {
    setState(() => busy = true);
    try {
      final check = await widget.api!.check(current.token);
      final updated = current.copyWith(
        status: check.status,
        service: check.service,
        accountName: check.accountName,
        message: check.message,
        supportContact: check.supportContact,
        lastCheckedAt: widget.now().toUtc(),
      );
      await widget.store.save(updated);
      if (!mounted) return;
      setState(() {
        session = updated;
        busy = false;
        notice = null;
        stage = updated.status == AccountStatus.active
            ? _Stage.ready
            : _Stage.suspended;
      });
    } on ActivationException catch (e) {
      if (e.kind == ActivationError.unauthorized) {
        await widget.store.clear();
        if (!mounted) return;
        setState(() {
          session = null;
          busy = false;
          notice = 'Este dispositivo foi removido da conta. Ative-o novamente.';
          stage = _Stage.activation;
        });
        return;
      }
      final age = widget.now().toUtc().difference(current.lastCheckedAt);
      if (!mounted) return;
      setState(() {
        busy = false;
        notice = e.message;
        stage = current.status != AccountStatus.active
            ? _Stage.suspended
            : age <= widget.config.offlineGrace
            ? _Stage.ready
            : _Stage.offline;
      });
    }
  }

  Future<void> activateDevice() async {
    final normalized = normalizeActivationCode(code.text);
    if (normalized == null) {
      setState(
        () => notice = 'O código tem de ter entre 6 e 12 letras ou números.',
      );
      return;
    }
    setState(() {
      busy = true;
      notice = null;
    });
    try {
      final deviceId = await widget.store.deviceId();
      final activated = await widget.api!.activate(
        code: normalized,
        deviceId: deviceId,
        deviceName: widget.deviceName,
      );
      await widget.store.save(activated);
      if (!mounted) return;
      code.clear();
      setState(() {
        session = activated;
        busy = false;
        stage = activated.status == AccountStatus.active
            ? _Stage.ready
            : _Stage.suspended;
      });
    } on ActivationException catch (e) {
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
          notice = 'Não foi possível guardar a ativação neste dispositivo.';
        });
      }
    }
  }

  Future<void> deactivateDevice() async {
    final current = session;
    if (current == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Desativar este dispositivo?'),
        content: const Text(
          'Vai precisar de um novo código de ativação para voltar a ver.',
        ),
        actions: [
          TextButton(
            autofocus: true,
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Desativar'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.api?.deactivate(current.token);
    } on ActivationException {
      // O portal pode estar indisponível; a sessão local é removida na mesma.
    }
    await widget.store.clear();
    if (!mounted) return;
    setState(() {
      session = null;
      notice = null;
      stage = _Stage.activation;
    });
  }

  String get support {
    final fromPortal = session?.supportContact ?? '';
    return fromPortal.isNotEmpty ? fromPortal : widget.config.supportContact;
  }

  Widget accountMenu() => PopupMenuButton<String>(
    tooltip: 'Conta',
    icon: const Icon(Icons.account_circle_outlined),
    onSelected: (value) {
      if (value == 'deactivate') unawaited(deactivateDevice());
    },
    itemBuilder: (_) => [
      PopupMenuItem<String>(
        enabled: false,
        child: Text(
          session?.accountName.isNotEmpty == true
              ? session!.accountName
              : 'Conta ativa',
        ),
      ),
      const PopupMenuItem<String>(
        value: 'deactivate',
        child: Text('Desativar este dispositivo'),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => switch (stage) {
    _Stage.loading => const Scaffold(
      body: Center(child: CircularProgressIndicator()),
    ),
    _Stage.ready => widget.homeBuilder(context, session!, accountMenu()),
    _Stage.notConfigured => _MessageScreen(
      icon: Icons.settings_outlined,
      title: 'Serviço por configurar',
      message:
          'Esta versão da app não tem o endereço do portal do operador. '
          'Compile com --dart-define=GLOBAL_PORTAL_URL=https://…',
      footer: devToolsButton(),
    ),
    _Stage.suspended => _MessageScreen(
      icon: Icons.pause_circle_outline,
      title: session?.status == AccountStatus.cancelled
          ? 'Serviço cancelado'
          : 'Serviço suspenso',
      message: session?.message.isNotEmpty == true
          ? session!.message
          : 'A sua subscrição ${widget.config.operatorName} não está ativa. '
                'Regularize a situação para voltar a ver.',
      support: support,
      notice: notice,
      busy: busy,
      actionLabel: 'Verificar novamente',
      onAction: session == null ? null : () => verify(session!),
    ),
    _Stage.offline => _MessageScreen(
      icon: Icons.wifi_off,
      title: 'Sem ligação ao serviço',
      message:
          'Não foi possível confirmar a sua conta. '
          'Verifique a ligação à internet e tente novamente.',
      support: support,
      notice: notice,
      busy: busy,
      actionLabel: 'Tentar novamente',
      onAction: session == null ? null : () => verify(session!),
    ),
    _Stage.activation => activationView(),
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

  Widget activationView() => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  widget.config.operatorName.toUpperCase(),
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(height: 28),
                const Text(
                  'Ativar este dispositivo',
                  style: TextStyle(fontSize: 30, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Introduza o código de ativação que recebeu do operador '
                  '(área de cliente, SMS ou fatura).',
                  style: TextStyle(fontSize: 17, color: Color(0xffb6bfd3)),
                ),
                const SizedBox(height: 28),
                TextField(
                  controller: code,
                  autofocus: true,
                  enabled: !busy,
                  textCapitalization: TextCapitalization.characters,
                  autocorrect: false,
                  enableSuggestions: false,
                  textInputAction: TextInputAction.go,
                  style: const TextStyle(fontSize: 26, letterSpacing: 4),
                  onSubmitted: (_) {
                    if (!busy) unawaited(activateDevice());
                  },
                  decoration: const InputDecoration(
                    labelText: 'Código de ativação',
                    hintText: 'ABCD-1234',
                    border: OutlineInputBorder(),
                  ),
                ),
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
                  onPressed: busy ? null : activateDevice,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(56),
                  ),
                  child: Text(
                    busy ? 'A ativar…' : 'Ativar',
                    style: const TextStyle(fontSize: 18),
                  ),
                ),
                if (support.isNotEmpty) ...[
                  const SizedBox(height: 22),
                  Text(
                    'Apoio ao cliente: $support',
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
  );
}

class _MessageScreen extends StatelessWidget {
  const _MessageScreen({
    required this.icon,
    required this.title,
    required this.message,
    this.support = '',
    this.notice,
    this.busy = false,
    this.actionLabel,
    this.onAction,
    this.footer,
  });

  final IconData icon;
  final String title, message, support;
  final String? notice, actionLabel;
  final bool busy;
  final VoidCallback? onAction;
  final Widget? footer;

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
                if (notice != null) ...[
                  const SizedBox(height: 14),
                  Text(
                    notice!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.orangeAccent),
                  ),
                ],
                if (actionLabel != null) ...[
                  const SizedBox(height: 26),
                  FilledButton(
                    autofocus: true,
                    onPressed: busy ? null : onAction,
                    child: Text(busy ? 'A verificar…' : actionLabel!),
                  ),
                ],
                ?footer,
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
