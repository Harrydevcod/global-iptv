import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/backup_sources.dart';
import 'package:global_iptv/core/m3u.dart';

PlaylistEntry _xt(String id, String name) => PlaylistEntry(
  title: name,
  url: Uri.parse('http://tv.example.invalid:8080/live/u/p/$id.ts'),
  epgId: id,
);

void main() {
  test('reserva por stream_id ou pelo nome; ignora URLs inválidos', () {
    final sources = BackupSources.parse({
      'channels': [
        {'stream_id': '10', 'url': 'https://reserva.example.invalid/rtc.m3u8'},
        {'name': 'TCV Internacional', 'url': 'https://r.example.invalid/tcv'},
        {'name': 'Mau', 'url': 'ftp://x.invalid/a'},
        {'stream_id': '12'},
      ],
    });
    expect(
      sources.backupFor(_xt('10', 'RTC')).toString(),
      'https://reserva.example.invalid/rtc.m3u8',
    );
    expect(
      sources.backupFor(_xt('99', 'tcv internacional')).toString(),
      'https://r.example.invalid/tcv',
    );
    expect(sources.backupFor(_xt('11', 'Mau')), isNull);
    expect(sources.backupFor(_xt('12', 'Outro')), isNull);
  });

  test('lista vazia ou malformada não rebenta', () {
    expect(BackupSources.parse(null).isEmpty, isTrue);
    expect(BackupSources.parse({'channels': 'x'}).isEmpty, isTrue);
  });

  test('sem lista configurada não faz pedidos', () async {
    await loadBackupSources(url: '');
    expect(backupSources.isEmpty, isTrue);
  });
}
