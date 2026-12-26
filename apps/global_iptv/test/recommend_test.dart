import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/recommend.dart';
import 'package:global_iptv/core/xtream.dart';

XtreamItem m(String id, String cat, String rating) => XtreamItem(
  id: id,
  name: 'Filme $id',
  kind: XtreamKind.movie,
  categoryId: cat,
  rating: rating,
);

void main() {
  final all = [
    m('1', 'drama', '6'),
    m('2', 'drama', '8'),
    m('3', 'drama', '7'),
    m('4', 'acao', '9'),
    m('5', 'acao', '5'),
    m('6', 'comedia', '9'),
  ];

  test('"Porque viu" fica na categoria e tira o que já viu', () {
    final seed = Watched('1', 'drama', 'Filme 1', DateTime(2026));
    final out = becauseYouWatched(seed, all, {'1', '3'});
    expect(out.map((i) => i.id), ['2']);
  });

  test('"Escolhidos para si" mistura as categorias preferidas', () {
    final history = [
      Watched('1', 'drama', '', DateTime(2026, 2)),
      Watched('5', 'acao', '', DateTime(2026, 1)),
    ];
    final affinity = categoryAffinity(history);
    expect(affinity['drama']! > affinity['acao']!, isTrue);
    final out = pickedForYou(all, affinity, {'1', '5'});
    expect(out.map((i) => i.id), ['2', '4', '3']);
  });

  test('histórico guarda o mais recente primeiro', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final h = WatchHistory();
    await h.add(all[0]);
    await h.add(all[3]);
    await h.add(all[0]);
    final again = WatchHistory();
    await again.load();
    expect(again.items.map((w) => w.id), ['1', '4']);
    await again.clear();
    expect(again.items, isEmpty);
  });
}
