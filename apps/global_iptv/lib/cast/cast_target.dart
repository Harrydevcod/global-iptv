/// Um aparelho para onde se pode enviar o vídeo (TV, box, Chromecast).
abstract class CastTarget {
  CastTarget({required this.name});

  /// Nome que a TV dá a si própria ("[TV] Samsung Sala").
  final String name;

  /// "DLNA", "Chromecast"…
  String get kind;

  /// Identifica o aparelho (para não aparecer repetido na lista).
  String get id;

  /// A TV passa a tocar [media] ([live] = canal em direto). O endereço tem
  /// credenciais: nunca o escrever em registos nem em mensagens de erro.
  Future<void> play(Uri media, {String title = '', bool live = false});

  Future<void> stop();
}

class CastException implements Exception {
  const CastException(this.message);
  final String message;
  @override
  String toString() => message;
}
