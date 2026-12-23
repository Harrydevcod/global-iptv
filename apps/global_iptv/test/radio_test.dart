// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:global_iptv/core/profile_scope.dart';
import 'package:global_iptv/core/profiles.dart';
import 'package:global_iptv/core/audio_session.dart';
import 'package:global_iptv/core/radio.dart';
import 'package:global_iptv/tv/radio_screen.dart';

const station = RadioStation(
  id: 'cv1',
  name: 'Rádio Exemplo',
  url: 'https://example.test/live',
  country: 'CV',
  tags: 'morabeza',
);

class FakeDirectory extends RadioDirectory {
  String? selectedCountry;
  bool fail = false;
  List<RadioStation> stations = [station];
  @override
  Future<List<RadioStation>> search({
    String country = 'CV',
    String name = '',
    String tag = '',
  }) async {
    selectedCountry = country;
    if (fail) throw Exception('offline');
    return stations;
  }
}

class FakeAudioBackend implements AudioBackend {
  String? opened;
  Duration? start;
  Map<String, String> metadata = {};
  @override
  Stream<Duration> get position => const Stream.empty();
  @override
  Stream<Duration> get duration => const Stream.empty();
  @override
  Stream<bool> get playing => const Stream.empty();
  @override
  Stream<bool> get completed => const Stream.empty();
  @override
  Future<void> open(String path, {Duration start = Duration.zero}) async {
    opened = path;
    this.start = start;
  }

  @override
  Future<void> play() async {}
  @override
  Future<void> pause() async {}
  @override
  Future<void> seek(Duration to) async {}
  @override
  Future<void> setRate(double rate) async {}
  @override
  Future<Map<String, String>> tags() async => metadata;
  @override
  Future<void> dispose() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    activeProfileId = 'default';
    kidsProfileActive = false;
  });
  tearDown(() {
    activeProfileId = 'default';
    kidsProfileActive = false;
  });

  test('valida URLs e usa URL resolvido para o leitor', () {
    expect(
      RadioStation.fromJson({
        'stationuuid': 'a',
        'name': 'A',
        'url_resolved': 'file:///private',
      }),
      isNull,
    );
    expect(
      RadioStation.fromJson({
        'stationuuid': 'a',
        'name': 'A',
        'url_resolved': 'https://user:pass@example.test/live',
      }),
      isNull,
    );
    final parsed = RadioStation.fromJson(station.toJson());
    expect(parsed!.toTrack().path, 'https://example.test/live');
    final untrusted = RadioStation.fromJson({
      ...station.toJson(),
      'favicon': 'C:\\Users\\user\\private.png',
    });
    expect(untrusted!.image, isEmpty);
  });

  test('favoritos e cache são isolados por perfil', () async {
    final first = RadioStore();
    await first.toggle(station);
    first.cached = [station];
    first.cacheKey = 'CV||';
    await first.save();
    activeProfileId = 'other';
    final other = RadioStore();
    await other.load();
    expect(other.favorites, isEmpty);
    activeProfileId = 'default';
    final restored = RadioStore();
    await restored.load();
    expect(restored.favorites.single.name, 'Rádio Exemplo');
    expect(restored.cached.single.id, 'cv1');
  });

  test(
    'ao mudar para Crianças a rádio para e ao apagar o perfil os dados são apagados',
    () async {
      final backend = FakeAudioBackend();
      final session = AudioSession(backend: () => backend);
      final profiles = ProfileStore(audio: session);
      final kids = await profiles.add('Crianças', kids: true);
      activeProfileId = kids.id;
      await RadioStore().toggle(station);
      activeProfileId = 'default';
      await session.playQueue([station.toTrack()], 0);
      await profiles.select(kids.id);
      expect(session.active, isFalse);
      await profiles.select('default');
      await profiles.remove(kids.id);
      activeProfileId = kids.id;
      final removed = RadioStore();
      await removed.load();
      expect(removed.favorites, isEmpty);
    },
  );

  testWidgets('abre Cabo Verde, guarda favorita e recupera cache sem rede', (
    tester,
  ) async {
    final directory = FakeDirectory();
    await tester.pumpWidget(
      MaterialApp(home: RadioScreen(directory: directory)),
    );
    await tester.pumpAndSettle();
    expect(directory.selectedCountry, 'CV');
    expect(find.text('Rádio Exemplo'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.star_border));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.star), findsOneWidget);
    directory.fail = true;
    await tester.tap(find.text('Pesquisar'));
    await tester.pumpAndSettle();
    expect(find.text('Rádio Exemplo'), findsOneWidget);
    expect(find.textContaining('Diretório indisponível'), findsOneWidget);
  });

  testWidgets('perfil Crianças não abre diretório sem classificação', (
    tester,
  ) async {
    kidsProfileActive = true;
    final directory = FakeDirectory();
    await tester.pumpWidget(
      MaterialApp(home: RadioScreen(directory: directory)),
    );
    await tester.pumpAndSettle();
    expect(directory.selectedCountry, isNull);
    expect(find.text('Rádio indisponível no perfil Crianças.'), findsOneWidget);
  });

  testWidgets('abre a rádio no leitor de áudio partilhado', (tester) async {
    final backend = FakeAudioBackend();
    final session = AudioSession(backend: () => backend);
    await tester.pumpWidget(
      MaterialApp(
        home: RadioScreen(directory: FakeDirectory(), session: session),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rádio Exemplo'));
    await tester.pumpAndSettle();
    expect(backend.opened, station.url);
    expect(session.current?.title, station.name);
    backend.metadata = {'title': 'Música atual'};
    await tester.pump(const Duration(seconds: 16));
    await tester.pump();
    expect(session.title, 'Música atual');
    await session.stop();
  });

  testWidgets('o comando foca e navega entre estações', (tester) async {
    final directory = FakeDirectory()
      ..stations = [
        station,
        const RadioStation(
          id: 'cv2',
          name: 'Outra rádio',
          url: 'https://example.test/second',
        ),
      ];
    await tester.pumpWidget(
      MaterialApp(home: RadioScreen(directory: directory)),
    );
    await tester.pumpAndSettle();
    ListTile? focusedTile() => FocusManager.instance.primaryFocus?.context
        ?.findAncestorWidgetOfExactType<ListTile>();
    expect(focusedTile()?.key, const ValueKey('radio-cv1'));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(focusedTile()?.key, const ValueKey('radio-cv2'));
  });
}
