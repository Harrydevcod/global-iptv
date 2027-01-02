import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/subtitles/subtitle_file.dart';

void main() {
  test('legenda vai para um .srt com caminho normal (não file://)', () async {
    final base = await Directory.systemTemp.createTemp('legendas');
    addTearDown(() => base.delete(recursive: true));
    const srt = '1\n00:00:01,000 --> 00:00:02,000\nOlá\n';
    final path = await writeSubtitleFile(srt, base: base);
    expect(path, isNotNull);
    expect(path, endsWith('.srt'));
    expect(path, isNot(startsWith('file:')));
    expect(File(path!).readAsStringSync(), srt);
  });

  test('apaga legendas temporárias antigas', () async {
    final base = await Directory.systemTemp.createTemp('legendas');
    addTearDown(() => base.delete(recursive: true));
    final dir = Directory('${base.path}/global_iptv_legendas')..createSync();
    final old = File('${dir.path}/velha.srt')..writeAsStringSync('x');
    old.setLastModifiedSync(DateTime.now().subtract(const Duration(days: 3)));
    await writeSubtitleFile('y', base: base);
    expect(old.existsSync(), isFalse);
  });
}
