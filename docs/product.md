# Produto e fases

GLOBAL IPTV é uma app gratuita e independente que os clientes IPTV usam para ver o serviço. Não depende do ISPM nem de outro sistema: o cliente entra com o utilizador e a palavra-passe IPTV que já tem, e a app fala diretamente com o servidor IPTV (API compatível com Xtream). O servidor do serviço vem pré-definido na compilação; em "Opções avançadas" o cliente pode indicar outro (decisão de 17/12/2026). A prioridade é Android TV e TV boxes Android; PC fica para testes internos.

O protótipo do Codex (lista M3U e várias fontes Xtream) mantém-se no código como ferramenta de teste, visível apenas com `GLOBAL_DEV_TOOLS=true`.

## Configuração na compilação

| `--dart-define` | Uso |
| --- | --- |
| `GLOBAL_DEFAULT_SERVER` | Servidor IPTV pré-preenchido (ex.: `https://tv.exemplo.cv:8080`). Vazio mostra o campo servidor. |
| `GLOBAL_APP_NAME` | Nome mostrado na app (padrão: Global IPTV). |
| `GLOBAL_SUPPORT_CONTACT` | Contacto de apoio nos ecrãs de erro e conta expirada. |
| `GLOBAL_DEV_TOOLS` | `true` mostra as ferramentas de teste. Nunca em produção. |

## Fases de desenvolvimento

1. **Entrada e conta (feito na branch `feat/modo-operador`)**: login com utilizador e palavra-passe, servidor pré-definido com opção avançada, sessão no armazenamento seguro, estado da conta lido do servidor (ativa, expirada, suspensa, data de fim), aviso de fim de subscrição a 7 dias, ecrãs de conta bloqueada e sem ligação, terminar sessão.
2. **Android TV**: identidade da app (applicationId, nome, ícone e banner), manifesto Leanback, navegação completa por comando (foco visível, D-pad, botão voltar) e grelha de canais em vez de listas.
3. **Reprodução**: avaliar Media3/ExoPlayer frente ao media_kit em boxes reais; troca de canal com cima/baixo, informação do canal, reconexão automática, faixas de áudio e legendas.
4. **EPG**: guia `get_short_epg`/XMLTV do servidor, "agora e a seguir" no leitor e grelha por canal.
5. **Robustez e distribuição**: favoritos e último canal, atualizações da app (APK assinado, canal próprio ou loja), registo de erros sem dados pessoais, testes em boxes reais.
6. **Opcional**: entrada por QR (o telemóvel envia as credenciais para a TV), perfis e controlo parental.
7. **Comercial (fim)**.

Cada recurso só é anunciado por plataforma depois de validado em aparelhos reais. HLS, MPEG-TS, codecs e áudio multicanal dependem do motor, do dispositivo e da fonte.
