import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../core/user_country.dart';
import 'en.dart';

/// Línguas da interface. O português é a língua de origem dos textos.
const appLanguages = <String, String>{'pt': 'Português', 'en': 'English'};

/// Língua da interface ('pt' ou 'en'). A app reconstrói-se ao mudar.
final appLanguage = ValueNotifier<String>('pt');

/// false quando ainda não há língua escolhida: a app pergunta no 1.º
/// arranque. Fica true nos testes (que não chamam [loadAppLanguage]).
final appLanguageChosen = ValueNotifier<bool>(true);

const _storageKey = 'global_iptv_app_language_v1';
const _installerKey = 'global_iptv_installer_language_v1';

/// Ficheiro que o instalador do Windows escreve ao lado do .exe com a língua
/// escolhida na instalação ("pt" ou "en").
const installerLanguageFile = 'language.txt';

/// Língua do sistema, para sugerir no 1.º arranque.
/// Sistema em português ou país lusófono (fuso horário/localização) → pt.
String systemAppLanguage() {
  final code = PlatformDispatcher.instance.locale.languageCode;
  if (code == 'pt') return 'pt';
  return userCountry.known ? appLanguageForCountry(userCountry.code) : 'en';
}

/// Texto na língua da interface. O texto português é a chave; {0}, {1}…
/// são trocados por [args]. Sem tradução, fica o português.
String tr(String pt, [List<Object?> args = const []]) {
  var text = appLanguage.value == 'en' ? (enStrings[pt] ?? pt) : pt;
  for (var i = 0; i < args.length; i++) {
    text = text.replaceAll('{$i}', '${args[i]}');
  }
  return text;
}

/// Lê a língua guardada (no arranque, antes do 1.º ecrã). Uma escolha nova
/// no instalador do Windows ganha à guardada (uma vez por instalação).
Future<void> loadAppLanguage({
  FlutterSecureStorage? storage,
  String? installerFile,
}) async {
  final store = storage ?? const FlutterSecureStorage();
  String? saved;
  try {
    saved = await store.read(key: _storageKey);
  } catch (_) {}
  final installer = await _readInstallerLanguage(installerFile);
  if (installer != null) {
    String? seen;
    try {
      seen = await store.read(key: _installerKey);
    } catch (_) {}
    if (seen != installer || saved == null) {
      try {
        await store.write(key: _installerKey, value: installer);
      } catch (_) {}
      await setAppLanguage(installer, storage: store);
      return;
    }
  }
  if (saved != null && appLanguages.containsKey(saved)) {
    appLanguage.value = saved;
    appLanguageChosen.value = true;
  } else {
    appLanguage.value = systemAppLanguage();
    appLanguageChosen.value = false;
  }
}

Future<String?> _readInstallerLanguage(String? path) async {
  try {
    if (path == null && !Platform.isWindows) return null;
    final file = File(
      path ??
          '${File(Platform.resolvedExecutable).parent.path}'
              '${Platform.pathSeparator}$installerLanguageFile',
    );
    if (!await file.exists()) return null;
    final code = (await file.readAsString()).trim().toLowerCase();
    return appLanguages.containsKey(code) ? code : null;
  } catch (_) {
    return null;
  }
}

Future<void> setAppLanguage(
  String code, {
  FlutterSecureStorage? storage,
}) async {
  if (!appLanguages.containsKey(code)) return;
  appLanguage.value = code;
  appLanguageChosen.value = true;
  try {
    await (storage ?? const FlutterSecureStorage()).write(
      key: _storageKey,
      value: code,
    );
  } catch (_) {}
}
