import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/channel_library.dart';
import 'package:global_iptv/core/m3u.dart';
import 'package:global_iptv/core/profile_scope.dart';
import 'package:global_iptv/core/profiles.dart';
import 'package:global_iptv/core/watch_progress.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  tearDown(() {
    activeProfileId = 'default';
    kidsProfileActive = false;
  });

  test('cada perfil tem os seus vistos; Crianças fica ativo', () async {
    final library = ChannelLibrary();
    final progress = WatchProgress();
    final store = ProfileStore(library: library, progress: progress);
    await store.load();
    expect(scopedKey('k'), 'k');

    await library.addRecent(
      PlaylistEntry(
        title: 'RTC',
        url: Uri.parse('https://tv.example.invalid/live/u/p/1.ts'),
      ),
    );
    final kids = await store.add('Miúdos', kids: true);
    await store.select(kids.id);
    expect(kidsProfileActive, isTrue);
    expect(scopedKey('k'), 'k@${kids.id}');
    expect(library.recents, isEmpty);

    await store.select('default');
    expect(kidsProfileActive, isFalse);
    expect(library.recents.map((e) => e.title), ['RTC']);
  });

  test('looksForKids reconhece categorias infantis', () {
    expect(looksForKids('|PT| Infantil'), isTrue);
    expect(looksForKids('Kids'), isTrue);
    expect(looksForKids('|PT| Notícias'), isFalse);
  });
}
