import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../core/epg.dart';
import '../core/reminders.dart';
import '../l10n/strings.dart';
import 'brand.dart';

/// Vigia os lembretes enquanto a app está aberta e mostra um cartão
/// "A começar" no canto, com "Ver agora" e "Fechar".
class ReminderWatcher extends StatefulWidget {
  const ReminderWatcher({
    super.key,
    required this.child,
    required this.onWatch,
    this.store,
    this.clock,
    this.interval = const Duration(seconds: 20),
  });

  final Widget child;
  final void Function(Reminder reminder) onWatch;
  final ReminderStore? store;
  final DateTime Function()? clock;
  final Duration interval;

  @override
  State<ReminderWatcher> createState() => _ReminderWatcherState();
}

class _ReminderWatcherState extends State<ReminderWatcher> {
  final queue = <Reminder>[];
  Timer? timer;

  ReminderStore get store => widget.store ?? reminders;

  @override
  void initState() {
    super.initState();
    unawaited(check());
    timer = Timer.periodic(widget.interval, (_) => unawaited(check()));
  }

  Future<void> check() async {
    final now = widget.clock?.call() ?? DateTime.now();
    final due = await store.takeDue(now);
    if (due.isNotEmpty && mounted) setState(() => queue.addAll(due));
  }

  void close() => setState(() => queue.removeAt(0));

  void watch() {
    final reminder = queue.removeAt(0);
    setState(() {});
    widget.onWatch(reminder);
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      widget.child,
      if (queue.isNotEmpty)
        Positioned(
          right: 24,
          bottom: 24,
          child: Material(
            color: Brand.surface.withAlpha(0xf0),
            borderRadius: BorderRadius.circular(14),
            child: Container(
              width: 380,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Brand.accent),
              ),
              child: FocusScope(
                autofocus: true,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('A começar'),
                      style: TextStyle(color: Brand.accent),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      queue.first.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '${queue.first.channel.title}   '
                      '${formatLocalTime(queue.first.start)}',
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        FilledButton.icon(
                          autofocus: true,
                          onPressed: watch,
                          icon: const Icon(Icons.play_arrow),
                          label: Text(tr('Ver agora')),
                        ),
                        const SizedBox(width: 12),
                        OutlinedButton(
                          onPressed: close,
                          child: Text(tr('Fechar')),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
    ],
  );
}
