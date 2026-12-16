# Produto e fases

GLOBAL IPTV é a app do operador para o serviço Global IPTV, entregue a clientes do ISP através do ISPM. Não é um leitor genérico: só reproduz o serviço do operador e só abre em dispositivos ativados com uma conta IPTV ativa no ISPM (decisão de 16/12/2026). O conteúdo vem do middleware do operador, com API compatível com Xtream. A prioridade é Android TV e TV boxes Android; PC fica para testes internos.

O protótipo genérico (lista M3U e ligação Xtream manual) mantém-se no código como ferramenta de teste, visível apenas com `GLOBAL_DEV_TOOLS=true`.

## Fases de desenvolvimento

1. **Ativação e conta (feito na branch `feat/modo-operador`)**: código de ativação ligado à conta no ISPM, sessão no armazenamento seguro, verificação da conta no arranque, ecrãs de conta suspensa e sem ligação, desativação do dispositivo. Contrato em `docs/operator-activation.md`.
2. **Android TV**: identidade da app (applicationId, nome, ícone e banner), manifesto Leanback, navegação completa por comando (foco visível, D-pad, botão voltar) e grelha de canais em vez de listas.
3. **Reprodução**: avaliar Media3/ExoPlayer frente ao media_kit em boxes reais; troca de canal com cima/baixo, informação do canal, reconexão automática, faixas de áudio e legendas.
4. **EPG**: guia XMLTV/`get_short_epg` do middleware, "agora e a seguir" no leitor e grelha por canal.
5. **Ativação por QR**: a TV mostra um QR e um código curto; o cliente aprova no telemóvel na área de cliente do ISPM.
6. **Robustez e distribuição**: favoritos e último canal, atualizações da app (APK assinado, canal próprio ou loja), registo de erros sem dados pessoais, testes em boxes do parque.
7. **Comercial (fim)**: planos, preços, faturação e contratos de conteúdo, tratados no ISPM.

Cada recurso só é anunciado por plataforma depois de validado em aparelhos reais. HLS, MPEG-TS, codecs e áudio multicanal dependem do motor, do dispositivo e da fonte.
