# GLOBAL IPTV

App do operador para o serviço Global IPTV (Android TV primeiro). Só abre em dispositivos ativados com código ligado à conta do cliente no ISPM. Ver `docs/product.md` (fases) e `docs/operator-activation.md` (contrato com o ISPM).

## Modo operador

Ao arrancar, a app pede o código de ativação, confirma a conta no portal do ISPM e abre diretamente o catálogo do operador. Conta suspensa ou cancelada bloqueia o catálogo. Compile com `--dart-define=GLOBAL_PORTAL_URL=https://…`; sem esse valor a app mostra "Serviço por configurar".

## Ferramentas de teste (protótipo genérico)

O conteúdo abaixo descreve o protótipo inicial, que só aparece com `--dart-define=GLOBAL_DEV_TOOLS=true`.

Existe um protótipo Flutter em `apps/global_iptv`: aceita conteúdo M3U colado, apresenta entradas HTTP(S) e abre uma tela de reprodução experimental. A lista M3U é mantida apenas em memória. Não há ainda instalador, catálogo persistente, importação por ficheiro ou URL nem EPG. A reprodução e a interface precisam de testes em dispositivos reais.

Na tela inicial, **Ver vídeo de demonstração** abre um pequeno vídeo público pela Internet, sem exigir conta ou lista. Se a fonte falhar, o player mostra uma mensagem sem expor o endereço do conteúdo.

O botão **Ligar Xtream** valida servidor, utilizador e palavra-passe e guarda a fonte no armazenamento seguro do dispositivo. Ao abrir a fonte, TV, filmes e séries são carregados separadamente quando escolhidos. As séries permitem escolher temporadas e episódios. A compatibilidade depende da API do provedor. HTTPS é preferível, pois HTTP envia os dados sem encriptação.

## Organização

- `apps/`: protótipo da aplicação Flutter.
- `packages/core/`: modelos e lógica independente de plataforma.
- `docs/`: visão de produto e decisões de arquitetura.

## Verificação

Para o protótipo Flutter, execute `flutter pub get`, `flutter analyze` e `flutter test` em `apps/global_iptv`. A experiência Android TV e o motor Media3 ainda não foram implementados; o protótipo usa media_kit provisoriamente para avaliar reprodução. O leitor JavaScript inicial permanece separado e pode ser verificado com `npm test`.

Não coloque listas reais, credenciais ou dados pessoais no repositório. Use apenas conteúdos para os quais tem autorização.
