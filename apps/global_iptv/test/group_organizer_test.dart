// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/channel_library.dart';
import 'package:global_iptv/core/xtream.dart';
import 'package:global_iptv/tv/group_organizer.dart';

const _groups = [
  XtreamCategory('1', 'PT | Generalistas'),
  XtreamCategory('2', 'PT | Desporto'),
  XtreamCategory('3', 'CV | Nacionais'),
  XtreamCategory('4', 'Adultos'),
];

String _key(String id) => 'tv:80|u|0|$id';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('fixados primeiro, ocultos fora, e fica guardado', () async {
    final library = ChannelLibrary();
    await library.setGroupPinned(_key('3'), true);
    await library.setGroupPinned(_key('2'), true);
    await library.movePinnedGroup(_key('2'), -1);
    await library.setGroupHidden(_key('4'), true);

    final reopened = ChannelLibrary();
    await reopened.load();
    expect(arrangeGroups(_groups, _key, reopened).map((g) => g.id), [
      '2',
      '3',
      '1',
    ]);
    // Fixar um oculto volta a mostrá-lo.
    await reopened.setGroupPinned(_key('4'), true);
    expect(reopened.isGroupHidden(_key('4')), isFalse);
  });

  testWidgets('ecrã: fixar e ocultar com botões', (tester) async {
    final library = ChannelLibrary();
    await tester.pumpWidget(
      MaterialApp(
        home: OrganizeGroupsScreen(
          groups: _groups,
          keyOf: _key,
          library: library,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Ocultar').last);
    await tester.pumpAndSettle();
    expect(library.isGroupHidden(_key('4')), isTrue);
    expect(find.text('Oculto'), findsOneWidget);

    await tester.tap(find.byTooltip('Fixar no topo').at(2));
    await tester.pumpAndSettle();
    expect(library.groupPinRank(_key('3')), 0);
    // O fixado passa para o topo da lista.
    expect(
      tester.getTopLeft(find.text('CV | Nacionais')).dy,
      lessThan(tester.getTopLeft(find.text('PT | Generalistas')).dy),
    );
  });
}
