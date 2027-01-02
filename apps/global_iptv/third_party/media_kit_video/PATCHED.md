# media_kit_video 2.0.1 — cópia com correção (GLOBAL IPTV)

Cópia de https://pub.dev/packages/media_kit_video 2.0.1 (licença MIT, ver
LICENSE), usada via `dependency_overrides` em `apps/global_iptv/pubspec.yaml`.

Alterações:

1. `windows/angle_surface_manager.{h,cc}` (`Read`/`Draw`).
No Windows o Flutter chama `Read()` a cada repintura (mexer o rato, rolar um
painel…) e a cópia da textura era refeita sem esperar pela GPU, por cima da
textura que o Flutter estava a ler: o vídeo piscava. Agora só copia quando há
imagem nova e espera (no máx. 20 ms) que a cópia termine.

2. `windows/video_output.{h,cc}` (0.36.2). A app fechava ao trocar de canal
(0xc0000409, `abort` em flutter_windows.dll). O despejo mostrou
`ExternalTextureD3d::PopulateTexture` → chamada da textura do plugin →
`textures_.at(texture_id_)` → `std::out_of_range`. Em `Resize`, o
`texture_id_` novo era publicado antes de a textura entrar no mapa (e posto a
0 sem o cadeado). Agora: procura com `find` e devolve `nullptr` se faltar,
o id só muda dentro do cadeado depois de o mapa ter a textura, e
`destroyed_` é atómico.

Ao atualizar o media_kit_video, rever se o problema já foi corrigido e
voltar ao pacote do pub.dev.
