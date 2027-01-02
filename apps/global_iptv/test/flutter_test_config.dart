import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/player_factory.dart';

/// Cada teste começa sem o bloqueio de cliques repetidos do leitor.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  setUp(playerGate.reset);
  await testMain();
}
