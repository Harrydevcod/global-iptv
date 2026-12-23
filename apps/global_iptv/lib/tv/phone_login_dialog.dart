import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../core/phone_login.dart';
import '../core/phone_relay.dart';
import '../l10n/strings.dart';

PhoneLoginTexts phoneLoginTexts() => PhoneLoginTexts(
  title: tr('Entrar na GLOBAL IPTV'),
  intro: tr(
    'Escreva os dados da conta. Vão diretamente para a TV, pela sua rede Wi-Fi.',
  ),
  name: tr('Nome da fonte (opcional)'),
  server: tr('Servidor'),
  username: tr('Utilizador'),
  password: tr('Palavra-passe'),
  send: tr('Enviar para a TV'),
  done: tr('Pronto. Veja a TV: a conta está a ser ligada.'),
  missing: tr('Preencha o servidor, o utilizador e a palavra-passe.'),
);

/// Mostra o QR; devolve a conta escrita no telemóvel (null se cancelar).
///
/// Primeiro pela internet (intermediário cifrado, o telemóvel pode estar em
/// qualquer rede, como na app Samsung). Sem internet ou sem intermediário,
/// volta ao servidor na rede local (telemóvel no mesmo Wi-Fi).
Future<PhoneLoginData?> showPhoneLogin(
  BuildContext context, {
  String defaultServer = '',
  PhoneLoginServer? server,
  String relay = loginRelay,
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  PhoneRelaySession? online;
  PhoneLoginServer? local;
  String? address;
  if (server == null && relay.isNotEmpty) {
    try {
      online = await PhoneRelaySession.start(
        base: relay,
        server: defaultServer,
        lang: appLanguage.value,
      );
      address = online.url;
    } catch (_) {
      online = null;
    }
  }
  if (online == null) {
    local =
        server ??
        PhoneLoginServer(
          texts: phoneLoginTexts(),
          defaultServer: defaultServer,
        );
    address = (await local.start())?.toString();
  }
  Future<void> closeAll() async {
    online?.stop();
    await local?.close();
  }

  if (!context.mounted) {
    await closeAll();
    return null;
  }
  if (address == null) {
    await closeAll();
    messenger?.showSnackBar(
      SnackBar(
        content: Text(
          tr(
            'Sem rede local: ligue a TV ao Wi-Fi ou ao cabo e tente outra vez.',
          ),
        ),
      ),
    );
    return null;
  }
  final shown = address;
  var dialogOpen = true;
  void finish(PhoneLoginData? data) {
    if (data != null && dialogOpen && context.mounted) {
      Navigator.of(context).pop(data);
    }
  }

  if (online != null) {
    final session = online;
    unawaited(
      session.wait().then((end) {
        if (end is PhoneLoginData) {
          finish(end);
          return;
        }
        if (end == RelayEnd.stopped || !dialogOpen) return;
        messenger?.showSnackBar(
          SnackBar(
            content: Text(
              end == RelayEnd.bad
                  ? tr('Os dados do telemóvel não se leram. Tente outra vez.')
                  : tr('O código expirou. Abra outra vez o código QR.'),
            ),
          ),
        );
        if (dialogOpen && context.mounted) Navigator.of(context).pop();
      }),
    );
  } else {
    unawaited(local!.result.then(finish));
  }
  // Endereço do intermediário é longo (chave no #): no ecrã só o domínio.
  final label = online != null ? Uri.parse(shown).host : shown;
  final data = await showDialog<PhoneLoginData>(
    context: context,
    builder: (context) => AlertDialog(
      key: const ValueKey('dialogo-qr-telemovel'),
      title: Text(tr('Entrar com o telemóvel')),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              online != null
                  ? tr(
                      'Aponte a câmara do telemóvel para o código e preencha os dados lá. Funciona em qualquer rede, também com dados móveis.',
                    )
                  : tr(
                      'Ligue o telemóvel à mesma rede Wi-Fi da TV, aponte a câmara para o código e preencha os dados lá.',
                    ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            Container(
              color: Colors.white,
              padding: const EdgeInsets.all(12),
              child: QrImageView(
                data: shown,
                size: 220,
                backgroundColor: Colors.white,
              ),
            ),
            const SizedBox(height: 12),
            SelectableText(
              label,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 10),
                Text(tr('À espera do telemóvel…')),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          autofocus: true,
          onPressed: () => Navigator.of(context).pop(),
          child: Text(tr('Cancelar')),
        ),
      ],
    ),
  );
  dialogOpen = false;
  await closeAll();
  return data;
}
