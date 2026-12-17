import 'package:flutter_test/flutter_test.dart';
import 'package:global_iptv/tv/desktop_fullscreen.dart';

class FakeWindow extends FullScreenBackend {
  bool full = false;
  int changes = 0;
  @override
  Future<bool> isFullScreen() async => full;
  @override
  Future<void> setFullScreen(bool value) async {
    // Como no Windows: maximizada não fica em ecrã inteiro completo.
    expect(maximized && value, isFalse, reason: 'tirar o maximizar antes');
    full = value;
    changes++;
  }

  bool maximized = false;
  @override
  Future<bool> isMaximized() async => maximized;
  @override
  Future<void> unmaximize() async => maximized = false;
  @override
  Future<void> maximize() async => maximized = true;
}

void main() {
  test('leitor entra em ecrã inteiro e volta à janela ao sair', () async {
    final w = FakeWindow();
    final fs = DesktopFullScreen(enabled: true, backend: w);
    await fs.hold();
    expect(w.full, isTrue);
    await fs.release();
    expect(w.full, isFalse);
  });

  test('canal → multiview mantém o ecrã inteiro', () async {
    final w = FakeWindow();
    final fs = DesktopFullScreen(enabled: true, backend: w);
    await fs.hold(); // leitor
    await fs.hold(); // multiview abre antes de o leitor fechar
    await fs.release(); // leitor fecha
    expect(w.full, isTrue);
    await fs.release(); // multiview fecha
    expect(w.full, isFalse);
    expect(w.changes, 2);
  });

  test('janela já em ecrã inteiro fica assim ao sair', () async {
    final w = FakeWindow()..full = true;
    final fs = DesktopFullScreen(enabled: true, backend: w);
    await fs.hold();
    await fs.release();
    expect(w.full, isTrue);
    expect(w.changes, 0);
  });

  test('F11 / duplo clique alterna', () async {
    final w = FakeWindow();
    final fs = DesktopFullScreen(enabled: true, backend: w);
    await fs.hold();
    await fs.toggle();
    expect(w.full, isFalse);
    await fs.toggle();
    expect(w.full, isTrue);
  });

  test('Android/TV não mexe na janela', () async {
    final w = FakeWindow();
    final fs = DesktopFullScreen(enabled: false, backend: w);
    await fs.hold();
    await fs.toggle();
    expect(w.changes, 0);
  });

  test(
    'janela maximizada: sai do maximizar, ecrã inteiro e volta maximizada',
    () async {
      final w = FakeWindow()..maximized = true;
      final fs = DesktopFullScreen(enabled: true, backend: w);
      await fs.hold();
      expect(w.full, isTrue);
      expect(w.maximized, isFalse);
      await fs.release();
      expect(w.full, isFalse);
      expect(w.maximized, isTrue);
    },
  );
}
