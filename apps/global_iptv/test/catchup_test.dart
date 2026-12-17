// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/catchup.dart';
import 'package:global_iptv/core/channel_library.dart';
import 'package:global_iptv/core/epg.dart';
import 'package:global_iptv/core/m3u.dart';
import 'package:global_iptv/core/xmltv.dart';
import 'package:global_iptv/tv/epg_grid.dart';

EpgProgram _p(DateTime start, DateTime end) =>
    EpgProgram(title: 'P', start: start, end: end);

void main() {
  final now = DateTime.utc(2026, 12, 17, 20, 50);

  test('dias de arquivo vêm de tv_archive e tv_archive_duration', () {
    expect(archiveDaysOf({'tv_archive': 1, 'tv_archive_duration': '7'}), 7);
    expect(archiveDaysOf({'tv_archive': '0', 'tv_archive_duration': 7}), 0);
    expect(archiveDaysOf({'name': 'x'}), 0);
    expect(archiveDaysOf({'tv_archive': 1, 'tv_archive_duration': 90}), 30);
  });

  test('só programas já terminados e dentro do arquivo', () {
    final ended = _p(
      DateTime.utc(2026, 12, 17, 20),
      DateTime.utc(2026, 12, 17, 20, 40),
    );
    final onAir = _p(
      DateTime.utc(2026, 12, 17, 20, 40),
      DateTime.utc(2026, 12, 17, 21, 30),
    );
    final old = _p(DateTime.utc(2026, 12, 9), DateTime.utc(2026, 12, 9, 1));
    expect(canCatchUp(ended, now, 3), isTrue);
    expect(canCatchUp(ended, now, 0), isFalse);
    expect(canCatchUp(onAir, now, 3), isFalse);
    expect(canCatchUp(old, now, 3), isFalse);
  });

  test('fuso do servidor e formato do timeshift', () {
    // Servidor em UTC+1: time_now está 1 h à frente do epoch.
    final epoch = now.millisecondsSinceEpoch ~/ 1000;
    final offset = serverOffsetFrom({
      'time_now': '2026-12-17 21:50:02',
      'timestamp_now': epoch,
    });
    expect(offset, const Duration(hours: 1));
    expect(serverOffsetFrom(null), Duration.zero);
    expect(
      formatTimeshiftStart(DateTime.utc(2026, 12, 17, 20, 5), offset),
      '2026-12-17:21-05',
    );
    expect(
      timeshiftMinutes(
        _p(DateTime.utc(2026, 1, 1, 20), DateTime.utc(2026, 1, 1, 20, 44, 30)),
      ),
      45,
    );
  });

  testWidgets('grelha mostra "Ver de novo" num programa que já passou', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(1280, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const xml = '''<tv>
<programme start="20261217200000 +0000" stop="20261217204000 +0000" channel="rtc.cv"><title>Antes</title></programme>
<programme start="20261217204000 +0000" stop="20261217213000 +0000" channel="rtc.cv"><title>Agora</title></programme>
</tv>''';
    final entry = PlaylistEntry(
      title: 'RTC',
      url: Uri.parse('http://tv.example.invalid/live/u/p/7.ts'),
      epgId: '7',
    );
    EpgProgram? replayed;
    await tester.pumpWidget(
      MaterialApp(
        home: EpgGridScreen(
          channels: [GuideChannel(entry, 'rtc.cv')],
          library: ChannelLibrary(),
          clock: () => now,
          load: ({bool refresh = false}) async => parseXmltv(xml),
          onPlay: (_, _) {},
          canReplay: (channel, program) => canCatchUp(program, now, 3),
          onReplay: (_, channel, program) => replayed = program,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Ver de novo'), findsOneWidget);
    expect(find.text('Ver agora'), findsNothing);
    await tester.tap(find.text('Ver de novo'));
    await tester.pumpAndSettle();
    expect(replayed?.title, 'Antes');
  });
}
