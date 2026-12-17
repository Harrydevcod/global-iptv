/// Regras de religação de canais em direto, independentes do motor de vídeo.
class ReconnectPolicy {
  const ReconnectPolicy({
    this.maxAttempts = 5,
    this.firstDelay = const Duration(seconds: 2),
    this.maxDelay = const Duration(seconds: 16),
  });

  final int maxAttempts;
  final Duration firstDelay;
  final Duration maxDelay;

  /// Espera antes da tentativa [attempt] (1, 2, 3…): 2s, 4s, 8s, 16s, 16s.
  /// `null` quando já não se deve tentar mais.
  Duration? delayFor(int attempt) {
    if (attempt < 1 || attempt > maxAttempts) return null;
    final delay = firstDelay * (1 << (attempt - 1));
    return delay > maxDelay ? maxDelay : delay;
  }
}

/// Índice (base 0) do canal marcado com os números do comando, ou `null`
/// se o número não existir na lista.
int? channelForNumber(String digits, int length) {
  final number = int.tryParse(digits);
  if (number == null || number < 1 || number > length) return null;
  return number - 1;
}

/// Índice do canal seguinte/anterior com volta ao início/fim da lista.
int wrapChannel(int current, int step, int length) {
  if (length <= 0) return 0;
  return ((current + step) % length + length) % length;
}
