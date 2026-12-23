import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/core/phone_relay.dart';

void main() {
  // Vetor feito com o @noble/ciphers, como na página do telemóvel.
  final key = Uint8List.fromList(List.generate(32, (i) => i));
  const iv = 'ZGVmZ2hpamtsbW5v';
  const ct =
      'MzmtAwufM-wcWH2ArhEax23tdXj9VstCn-GOZNnW1i3mhyGtKTChJpydGR3RYLquaCjviFIuYxLYgYqnDQMJqCSutW-7Lhk_qTyML3CoTChzJuYj3-7MJ-n5IYp9-Wk';

  test('decifra a conta enviada pelo telemóvel', () {
    final data = openRelayPayload(key, {'iv': iv, 'ct': ct})!;
    expect(data.server, 'http://srv:8080');
    expect(data.username, 'ana');
    expect(data.password, 'p&q€');
    expect(data.name, 'Sala');
  });

  test('chave errada ou dados mexidos não passam', () {
    final other = Uint8List.fromList(List.generate(32, (i) => 31 - i));
    expect(openRelayPayload(other, {'iv': iv, 'ct': ct}), isNull);
    expect(
      openRelayPayload(key, {'iv': iv, 'ct': 'A${ct.substring(1)}'}),
      isNull,
    );
    expect(openRelayPayload(key, {'iv': 1}), isNull);
  });

  test('base64url sem enchimento ida e volta', () {
    final bytes = Uint8List.fromList([0, 250, 251, 252, 253, 254, 255]);
    expect(unb64u(b64u(bytes)), bytes);
    expect(b64u(bytes).contains('='), isFalse);
  });
}
