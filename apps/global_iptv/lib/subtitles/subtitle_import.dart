import 'package:file_picker/file_picker.dart';

import 'subtitle_file.dart';
import '../l10n/strings.dart';

/// Abre o seletor de ficheiros e lê a legenda escolhida (.srt ou .vtt).
/// Devolve null se o utilizador cancelar; lança [FormatException] se o
/// ficheiro não for uma legenda.
Future<SubtitleDocument?> pickSubtitleFile() async {
  PlatformFile? file;
  try {
    file = await FilePicker.pickFile(
      dialogTitle: 'Escolher legenda',
      type: FileType.custom,
      allowedExtensions: const ['srt', 'vtt'],
    );
  } on Exception {
    // Alguns Android não conhecem o tipo .srt: mostra todos os ficheiros.
    file = await FilePicker.pickFile(dialogTitle: 'Escolher legenda');
  }
  if (file == null) return null;
  final bytes = await file.readAsBytes();
  if (bytes.length > 5 * 1024 * 1024) {
    throw FormatException(tr('Ficheiro demasiado grande para legenda.'));
  }
  return SubtitleDocument(
    cues: parseSubtitles(decodeSubtitleBytes(bytes)),
    label: file.name,
    language: languageFromName(file.name),
  );
}

/// "filme.pt.srt" → "pt"; sem código de idioma → "".
String languageFromName(String name) {
  final parts = name.toLowerCase().split('.');
  if (parts.length < 3) return '';
  final code = parts[parts.length - 2];
  return RegExp(r'^[a-z]{2,3}(-[a-z]{2})?$').hasMatch(code) ? code : '';
}
