import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'epg.dart';
import 'm3u.dart';

/// Lembrete de um programa futuro: avisa quando começa, com "Ver agora".
class Reminder {
  const Reminder({
    required this.channel,
    required this.title,
    required this.start,
  });

  final PlaylistEntry channel;
  final String title;

  /// Início em UTC (já com o acerto de fuso do guia aplicado).
  final DateTime start;

  String get key => '${channel.url}|${start.toUtc().toIso8601String()}';

  Map<String, Object?> toJson() => {
    'channel_title': channel.title,
    'url': channel.url.toString(),
    'epg_id': channel.epgId,
    'logo': channel.logo,
    'title': title,
    'start': start.toUtc().toIso8601String(),
  };

  static Reminder? fromJson(Object? json) {
    if (json is! Map) return null;
    final url = Uri.tryParse('${json['url'] ?? ''}');
    final start = DateTime.tryParse('${json['start'] ?? ''}');
    final title = '${json['title'] ?? ''}';
    if (url == null || !url.hasScheme || start == null || title.isEmpty) {
      return null;
    }
    return Reminder(
      channel: PlaylistEntry(
        title: '${json['channel_title'] ?? ''}',
        url: url,
        epgId: json['epg_id']?.toString(),
        logo: '${json['logo'] ?? ''}',
      ),
      title: title,
      start: start.toUtc(),
    );
  }
}

/// Lembretes guardados no aparelho (armazenamento seguro: os URLs Xtream
/// levam a palavra-passe).
class ReminderStore {
  ReminderStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'global_iptv_reminders_v1';
  static const maxItems = 50;

  /// Depois do início, o aviso ainda aparece durante este tempo.
  static const grace = Duration(minutes: 10);

  final FlutterSecureStorage _storage;
  final Map<String, Reminder> _items = {};
  bool _loaded = false;

  List<Reminder> get all =>
      _items.values.toList()..sort((a, b) => a.start.compareTo(b.start));

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final raw = await _storage.read(key: _key);
      if (raw == null) return;
      final list = jsonDecode(raw);
      if (list is! List) return;
      for (final r in list.map(Reminder.fromJson).whereType<Reminder>()) {
        _items[r.key] = r;
      }
    } catch (_) {
      // Dados estragados: começa sem lembretes.
    }
  }

  Future<void> _save() => _storage.write(
    key: _key,
    value: jsonEncode([for (final r in all) r.toJson()]),
  );

  Reminder _of(PlaylistEntry channel, EpgProgram program) =>
      Reminder(channel: channel, title: program.title, start: program.start);

  bool has(PlaylistEntry channel, EpgProgram program) =>
      _items.containsKey(_of(channel, program).key);

  /// Liga/desliga o lembrete; devolve true se ficou ligado.
  Future<bool> toggle(PlaylistEntry channel, EpgProgram program) async {
    await load();
    final reminder = _of(channel, program);
    final on = _items.remove(reminder.key) == null;
    if (on) {
      _items[reminder.key] = reminder;
      while (_items.length > maxItems) {
        _items.remove(all.last.key);
      }
    }
    await _save();
    return on;
  }

  /// Lembretes a avisar agora (começam dentro de 1 min ou começaram há pouco).
  /// Os que passaram do prazo são apagados.
  Future<List<Reminder>> takeDue(DateTime now) async {
    await load();
    final utc = now.toUtc();
    final due = <Reminder>[];
    var changed = false;
    for (final r in all) {
      if (utc.isAfter(r.start.add(grace))) {
        _items.remove(r.key);
        changed = true;
      } else if (!utc.isBefore(r.start.subtract(const Duration(minutes: 1)))) {
        due.add(r);
        _items.remove(r.key);
        changed = true;
      }
    }
    if (changed) await _save();
    return due;
  }
}

/// Lembretes partilhados da app.
final reminders = ReminderStore();
