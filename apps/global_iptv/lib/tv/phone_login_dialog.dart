import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../core/phone_login.dart';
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
  done: tr('Pronto! Veja a TV: a conta está a ser ligada.'),
  missing: tr('Preencha o servidor, o utilizador e a palavra-passe.'),
);

/// Mostra o QR; devolve a conta escrita no telemóvel (null se cancelar).
Future<PhoneLoginData?> showPhoneLogin(
  BuildContext context, {
  String defaultServer = '',
  PhoneLoginServer? server,
}) async {
  final login =
      server ??
      PhoneLoginServer(texts: phoneLoginTexts(), defaultServer: defaultServer);
  final messenger = ScaffoldMessenger.maybeOf(context);
  final address = await login.start();
  if (!context.mounted) {
    await login.close();
    return null;
  }
  if (address == null) {
    await login.close();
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
  unawaited(
    login.result.then((data) {
      if (data != null && context.mounted) Navigator.of(context).pop(data);
    }),
  );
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
              tr(
                'Ligue o telemóvel à mesma rede Wi-Fi da TV, aponte a câmara para o código e preencha os dados lá.',
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            Container(
              color: Colors.white,
              padding: const EdgeInsets.all(12),
              child: QrImageView(
                data: '$address',
                size: 220,
                backgroundColor: Colors.white,
              ),
            ),
            const SizedBox(height: 12),
            SelectableText(
              '$address',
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
  await login.close();
  return data;
}
