import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/app_update.dart';

void main() {
  Map<String, Object> r(String v, {String name = '', bool pre = false}) => {
    'tag_name': 'v$v',
    'name': name.isEmpty ? 'GLOBAL IPTV $v' : name,
    'prerelease': pre,
    'draft': false,
  };

  test('beta recebe a mais nova; estável só a aprovada', () {
    final list = [
      r('0.32.0'),
      r('0.31.0', name: 'GLOBAL IPTV 0.31.0 (estável)'),
      r('0.30.0'),
    ];
    expect(
      (pickChannelRelease(list, UpdateChannel.beta) as Map)['tag_name'],
      'v0.32.0',
    );
    expect(
      (pickChannelRelease(list, UpdateChannel.stable) as Map)['tag_name'],
      'v0.31.0',
    );
  });

  test('sem nenhuma aprovada, o estável recebe a última publicada', () {
    final list = [r('0.33.0', pre: true), r('0.32.0')];
    expect(
      (pickChannelRelease(list, UpdateChannel.stable) as Map)['tag_name'],
      'v0.32.0',
    );
    expect(pickChannelRelease(const [], UpdateChannel.beta), isNull);
  });

  test('estável: lista cheia sem aprovada não dá a última', () {
    final full = [
      for (var i = 0; i < releasePage; i++)
        {'tag_name': 'v0.$i.0', 'name': 'GLOBAL IPTV 0.$i.0'},
    ];
    expect(pickChannelRelease(full, UpdateChannel.stable), isNull);
    expect(pickChannelRelease(full, UpdateChannel.beta), isNotNull);
  });
}
