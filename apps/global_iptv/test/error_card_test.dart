// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/tv/error_card.dart';
import 'package:global_iptv/tv/tv_navigation.dart';

Widget _app(Widget card) => MaterialApp(
  builder: (context, child) => TvNavigation(child: child!),
  home: Scaffold(body: card),
);

void main() {
  testWidgets('sem internet: mensagem própria e foco em Tentar outra vez', (
    tester,
  ) async {
    final actions = <String>[];
    await tester.pumpWidget(
      _app(
        PlaybackErrorCard(
          offline: true,
          onRetry: () => actions.add('retry'),
          onPrevious: () => actions.add('previous'),
          onLeave: () => actions.add('leave'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sem ligação à internet'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump();
    expect(actions, ['retry']);

    await tester.tap(find.text('Canal anterior'));
    await tester.tap(find.text('Ver outro canal'));
    expect(actions, ['retry', 'previous', 'leave']);
  });

  testWidgets('canal sem resposta; sem canal anterior esconde o botão', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(PlaybackErrorCard(offline: false, onRetry: () {}, onLeave: () {})),
    );
    await tester.pumpAndSettle();
    expect(find.text('Este canal não está a responder'), findsOneWidget);
    expect(find.text('Canal anterior'), findsNothing);
  });

  testWidgets('filme: botão Voltar', (tester) async {
    await tester.pumpWidget(
      _app(
        PlaybackErrorCard(
          offline: null,
          live: false,
          onRetry: () {},
          onLeave: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Voltar'), findsOneWidget);
    expect(
      find.text('Não foi possível reproduzir este conteúdo'),
      findsOneWidget,
    );
  });
}
