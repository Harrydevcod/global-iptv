# GLOBAL IPTV

Aplicação IPTV gratuita para os clientes do serviço Global IPTV, independente do ISPM. Liga-se a uma conta Xtream (servidor do operador pré-preenchido, editável em "Opções avançadas") e funciona em PC Windows e Android (telemóvel e TV). O código está em `apps/global_iptv` (Flutter + media_kit).

## Estado (dezembro de 2026)

| Área | Estado |
|---|---|
| Fonte Xtream | Login, várias fontes, fonte ativa com estado da ligação e da conta (data de fim, ligações em uso), editar e remover. "Testar a fonte" em Definições mede servidor, transferência e tratamento. |
| Catálogos | Cópia local comprimida por conta (abre logo, atualiza em 2.º plano a cada 15 min), "Atualizar agora", listas grandes tratadas fora da interface, progresso em MB. |
| TV em direto | Favoritos, recentes, canal anterior, números, mini-guia agora/a seguir, guia em grelha (XMLTV), "Ver de novo" (catch-up), lembretes, pré-visualização, fonte de reserva, multiview 2/4, um canal por monitor (PC), PiP (Android). |
| Filmes e séries | Destaque e filas, detalhes, mosaico/lista, continuar a ver, próximo episódio. |
| Leitor | Zapping medido 1,0–1,3 s no PC; religação automática (direto e VOD retoma na posição); estatísticas do vídeo; legendas (importar, OpenSubtitles/SubDL, tradução por IA com chave do utilizador). |
| Navegação | Comando/teclado em todos os ecrãs (foco visível), pesquisa única (Ctrl+F, F3 ou botão de pesquisa do comando), erros com o que fazer e "Tentar novamente". |
| Família e privacidade | Perfis (incl. Crianças), PIN parental, modo anónimo, apagar histórico. Credenciais só no armazenamento seguro; nunca em mensagens de erro, relatórios ou nomes de ficheiros. |
| Rádio (em desenvolvimento) | Diretório Radio Browser, Cabo Verde por defeito, pesquisa por nome e género, favoritos por perfil e última pesquisa guardada. Utiliza o leitor de áudio da app. O diretório está indisponível no perfil Crianças enquanto não houver classificação segura. |
| Podcasts (em desenvolvimento) | Pesquisa no catálogo Apple Podcasts de Portugal, adição de feeds RSS, subscrições e retoma de episódios por perfil. Disponível fora do perfil Crianças. |

## Plataformas

Matriz completa em [docs/suporte.md](docs/suporte.md).

| Plataforma | Estado |
|---|---|
| Windows 10/11 (x64) | Testado pelo operador com fonte real. |
| Android TV / Google TV | APK gerado no CI; falta teste em box/TV real. |
| Android telemóvel | APK gerado no CI; falta teste. |
| Samsung Tizen, LG webOS | Planeado (app web separada), não iniciado. |
| Apple TV, Roku | Não planeado nesta fase. |

## Limitações conhecidas

- Só fontes Xtream na versão de cliente (M3U apenas com `GLOBAL_DEV_TOOLS`).
- Leitor media_kit em todas as plataformas; Media3 no Android TV fica para depois da medição em box real.
- Sem pré-carregamento dos canais vizinhos (contas com 1 ligação cairiam).
- Ao abrir um canal noutro monitor, um ficheiro temporário leva o endereço do canal com a conta; é apagado logo que é lido.
- `applicationId` Android ainda é `com.example.global_iptv`.

## Desenvolvimento

```
cd apps/global_iptv
flutter pub get
flutter analyze
flutter test
```

- Cada alteração leva testes; `flutter analyze` tem de ficar sem avisos (o CI falha com "info").
- Testes de navegação com comando: `test/remote_journey_test.dart`.
- Build Windows: `flutter build windows` (zip em `dist/`). APK: workflow `android-apk.yml` em cada push para `feat/android-tv`.
- Opções de compilação: `--dart-define=GLOBAL_DEFAULT_SERVER=...`, `GLOBAL_APP_NAME`, `GLOBAL_SUPPORT_CONTACT`, `GLOBAL_BACKUP_LIST`, `GLOBAL_DEV_TOOLS=true`.

## Organização

- `apps/global_iptv/`: aplicação Flutter (`lib/core` lógica, `lib/tv` ecrãs e navegação, `lib/subtitles` legendas).
- `docs/`: produto, arquitetura e matriz de suporte.

Não coloque listas reais, credenciais ou dados pessoais no repositório. Use apenas conteúdos para os quais tem autorização.
