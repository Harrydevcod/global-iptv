import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/tv/settings_screen.dart';

void main() {
  test('versão mostrada na app é a do pubspec', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final version = RegExp(
      r'^version:\s*([\d.]+)',
      multiLine: true,
    ).firstMatch(pubspec)![1];
    // Ao subir a versão no pubspec, mudar também o defaultValue.
    expect(appVersion, version);
    expect(appVersionLabel, startsWith(version!));
  });
}
