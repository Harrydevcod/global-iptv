// Mesma biblioteca Material usada pelo resto da app durante a migração.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';

import '../l10n/strings.dart';
import 'brand.dart';
import 'floating_player.dart';
import '../core/player_factory.dart';

/// Cor do contorno do elemento focado (visível a 3 metros da TV).
const tvFocusColor = Color(0xffffffff);

/// Setas cima/baixo mudam sempre de elemento, mesmo dentro de campos de
/// texto de uma linha (por defeito o Flutter "prende" o foco no campo, o que
/// bloqueia a navegação com o comando da TV). Esquerda/direita continuam a
/// mover o cursor no texto.
class TvNavigation extends StatelessWidget {
  const TvNavigation({super.key, required this.child});
  final Widget child;

  static const shortcuts = <ShortcutActivator, Intent>{
    SingleActivator(LogicalKeyboardKey.arrowUp): DirectionalFocusIntent(
      TraversalDirection.up,
      ignoreTextFields: false,
    ),
    SingleActivator(LogicalKeyboardKey.arrowDown): DirectionalFocusIntent(
      TraversalDirection.down,
      ignoreTextFields: false,
    ),
  };

  /// PC: Esc fecha o que estiver aberto (janela, menu) e, se não houver
  /// nada, faz o mesmo que Voltar (sai do ecrã inteiro, volta à lista…).
  static bool get escapeGoesBack =>
      defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.linux ||
      defaultTargetPlatform == TargetPlatform.macOS;

  @override
  Widget build(BuildContext context) => Actions(
    actions: {EscapeBackIntent: EscapeBackAction()},
    child: Shortcuts(
      shortcuts: {
        ...shortcuts,
        if (escapeGoesBack)
          const SingleActivator(LogicalKeyboardKey.escape):
              const EscapeBackIntent(),
      },
      child: child,
    ),
  );
}

class EscapeBackIntent extends Intent {
  const EscapeBackIntent();
}

/// Primeiro tenta fechar (DismissIntent, como o Flutter faz por omissão);
/// sem nada para fechar, Voltar no ecrã atual.
class EscapeBackAction extends Action<EscapeBackIntent> {
  @override
  Object? invoke(EscapeBackIntent intent) {
    final focused = FocusManager.instance.primaryFocus?.context;
    if (focused == null) return null;
    final dismissed = Actions.maybeInvoke(focused, const DismissIntent());
    if (dismissed != null) return dismissed;
    final navigator = Navigator.maybeOf(focused);
    if (navigator == null) return null;
    // Esc repetido logo depois de sair do leitor: não sai também da lista.
    if (playerGate.justChanged) return null;
    if (floatingPlayer.session.value != null && !navigator.canPop()) {
      // Como na TV: no Início, Esc fecha primeiro o mini-leitor.
      floatingPlayer.close();
    } else if (navigator.canPop()) {
      unawaited(navigator.maybePop());
    } else {
      // No Início, como o Return da TV: pergunta antes de fechar.
      unawaited(askExit(navigator.context));
    }
    return null;
  }
}

/// Teclas que abrem a pesquisa em qualquer ecrã de catálogo: botão de
/// pesquisa do comando (no Android chega como browserSearch), Ctrl+F e F3
/// no PC.
Map<ShortcutActivator, VoidCallback> searchShortcuts(VoidCallback open) => {
  const SingleActivator(LogicalKeyboardKey.find): open,
  const SingleActivator(LogicalKeyboardKey.browserSearch): open,
  const SingleActivator(LogicalKeyboardKey.keyF, control: true): open,
  const SingleActivator(LogicalKeyboardKey.f3): open,
};

/// Foco vindo do comando ou do teclado. No telemóvel (toque) o foco não se
/// desenha: o botão escolhido sozinho ao abrir não deve parecer carregado.
bool remoteFocus(Set<WidgetState> states) =>
    states.contains(WidgetState.focused) &&
    (FocusManager.instance.highlightMode == FocusHighlightMode.traditional ||
        !_phoneScreen());

bool _phoneScreen() {
  final views = WidgetsBinding.instance.platformDispatcher.views;
  if (views.isEmpty) return false;
  final v = views.first;
  return v.physicalSize.shortestSide / v.devicePixelRatio < 600;
}

WidgetStateProperty<BorderSide?> _focusSide(BorderSide? normal) =>
    WidgetStateProperty.resolveWith(
      (states) => remoteFocus(states)
          ? const BorderSide(color: tvFocusColor, width: 3)
          : normal,
    );

/// Acrescenta ao tema um foco bem visível para uso com comando.
ThemeData tvTheme(ThemeData base) {
  final outline = BorderSide(color: base.colorScheme.outline);
  return base.copyWith(
    focusColor: base.colorScheme.primary.withValues(alpha: 0.35),
    // Listas (canais, episódios): escolhido em laranja, como a barra lateral.
    listTileTheme: base.listTileTheme.copyWith(
      selectedColor: Colors.white,
      selectedTileColor: Brand.accent.withAlpha(0x29),
    ),
    // Botão principal azul; com o foco passa a laranja (assinatura da marca).
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        side: _focusSide(null),
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? null
              : remoteFocus(states)
              ? Brand.accent
              : Brand.primaryFill,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) =>
              remoteFocus(states) && !states.contains(WidgetState.disabled)
              ? const Color(0xff1a0c00)
              : null,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(side: _focusSide(outline)),
    ),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(side: _focusSide(null)),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: ButtonStyle(side: _focusSide(null)),
    ),
    // Segmentos (TV/Filmes/Séries, Mosaico/Lista): o cinzento por defeito
    // quase não se vê na TV; contorno branco e segmento em laranja.
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        side: _focusSide(outline),
        overlayColor: WidgetStateProperty.resolveWith(
          (states) => !states.contains(WidgetState.focused)
              ? null
              : states.contains(WidgetState.selected)
              // Já escolhido: só clarear.
              ? Colors.white.withValues(alpha: 0.3)
              : Brand.accent.withAlpha(0x73),
        ),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      side: WidgetStateBorderSide.resolveWith(
        (states) => states.contains(WidgetState.focused)
            ? const BorderSide(color: tvFocusColor, width: 3)
            : BorderSide(color: base.colorScheme.outlineVariant),
      ),
    ),
  );
}

/// "Sair da app?" (foco em Ficar). Esc outra vez fecha a pergunta.
Future<void> askExit(BuildContext context) async {
  final leave = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(tr('Sair da app?')),
      actions: [
        TextButton(
          key: const ValueKey('sair-app'),
          onPressed: () => Navigator.pop(context, true),
          child: Text(tr('Sair')),
        ),
        FilledButton(
          key: const ValueKey('ficar-app'),
          autofocus: true,
          onPressed: () => Navigator.pop(context, false),
          child: Text(tr('Ficar')),
        ),
      ],
    ),
  );
  if (leave == true) await windowManager.close();
}
