# media_kit_video 2.0.1 — cópia com correção (GLOBAL IPTV)

Cópia de https://pub.dev/packages/media_kit_video 2.0.1 (licença MIT, ver
LICENSE), usada via `dependency_overrides` em `apps/global_iptv/pubspec.yaml`.

Única alteração: `windows/angle_surface_manager.{h,cc}` (`Read`/`Draw`).
No Windows o Flutter chama `Read()` a cada repintura (mexer o rato, rolar um
painel…) e a cópia da textura era refeita sem esperar pela GPU, por cima da
textura que o Flutter estava a ler: o vídeo piscava. Agora só copia quando há
imagem nova e espera (no máx. 20 ms) que a cópia termine.

Ao atualizar o media_kit_video, rever se o problema já foi corrigido e
voltar ao pacote do pub.dev.
