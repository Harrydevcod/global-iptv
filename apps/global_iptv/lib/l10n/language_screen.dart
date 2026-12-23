// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../core/content_language.dart';
import '../tv/focus_visuals.dart';
import '../core/user_country.dart';
import 'strings.dart';

/// Mostra a escolha da língua no 1.º arranque; depois, o [child].
class LanguageGate extends StatelessWidget {
  const LanguageGate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: appLanguageChosen,
    builder: (context, chosen, _) =>
        chosen ? child : const LanguagePickScreen(),
  );
}

/// Ecrã "Escolha a língua / Choose your language" (funciona com comando).
class LanguagePickScreen extends StatelessWidget {
  const LanguagePickScreen({super.key});

  Future<void> _pick(String code) async {
    // Em inglês, os títulos e descrições também passam a inglês (pode
    // mudar-se depois em Definições > Idioma).
    // Com o país conhecido, a língua dos títulos segue o país (ex.: Brasil
    // → pt-BR, França → fr-FR).
    final byCountry = userCountry.known
        ? contentLanguageForCountry(userCountry.code)
        : null;
    if (code == 'en' && contentLanguage.code == 'pt-PT') {
      await contentLanguage.setCode(
        byCountry != null && !byCountry.startsWith('pt') ? byCountry : 'en-US',
      );
    } else if (code == 'pt' && byCountry == 'pt-BR') {
      await contentLanguage.setCode('pt-BR');
    }
    await setAppLanguage(code);
  }

  @override
  Widget build(BuildContext context) {
    final suggested = systemAppLanguage();
    final theme = Theme.of(context);
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.language, size: 56, color: tvAccent),
                const SizedBox(height: 16),
                Text(
                  'GLOBAL IPTV',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: 2,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Escolha a língua da aplicação\nChoose the app language',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 28),
                for (final entry in appLanguages.entries) ...[
                  SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: FilledButton.tonal(
                      key: ValueKey('escolher-lingua-${entry.key}'),
                      autofocus: entry.key == suggested,
                      onPressed: () => _pick(entry.key),
                      child: Text(
                        entry.value,
                        style: const TextStyle(fontSize: 18),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                const SizedBox(height: 8),
                Text(
                  'Pode mudar depois em Definições > Idioma.\n'
                  'You can change it later in Settings > Language.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
