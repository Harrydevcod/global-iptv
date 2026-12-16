# Benchmark exploratório de players IPTV

Pesquisa de 15 de dezembro de 2026. Esta comparação utiliza descrições públicas dos fabricantes e lojas; funcionalidades anunciadas não equivalem a testes independentes. Não foi examinado código ou binário dos produtos.

## Referências

| Produto | Alcance confirmado na fonte | Recursos anunciados relevantes | Implicação para GLOBAL IPTV |
| --- | --- | --- | --- |
| [TiviMate](https://play.google.com/store/apps/details?hl=en-US&id=ar.tvplayer.tv) | Android TV | M3U, Xtream, Stalker, EPG e multiview | Referência para navegação por comando e guia de TV. |
| [IPTV Smarters Pro](https://smarterspro.com/) | A página informa múltiplos dispositivos e aplicação Windows | Player e experiência em vários dispositivos; disponibilidade de funções varia por plataforma | Comparar percursos de configuração e distribuição em TV e PC; não presumir paridade. |
| [IPTVX](https://apps.apple.com/us/app/iptvx/id1451470024?platform=vision) | Ecossistema Apple, conforme dispositivos indicados na loja | Xtream, M3U/M3U8, iCloud, EPG, pesquisa, PiP, catálogo e controlo parental | Referência para continuidade entre dispositivos e apresentação de VOD; não presumir suporte Stalker. |
| [Tivimax Premium](https://apps.apple.com/us/app/tivimax-iptv-player-premium/id1632953327?platform=tv) | Apple TV, iPhone, iPad e Mac, conforme a loja | M3U, Xtream e Stalker, guia, VOD, catch-up e seleção de áudio e legendas | Avaliar gestão de múltiplos provedores e configurações do guia. |

## Prioridades para o produto

1. Tornar simples adicionar uma fonte própria, explicar erros e permitir atualizar sem perder favoritos ou posição de navegação.
2. Projetar a TV para comando: foco sempre visível, acesso rápido a canais, pesquisa e guia. No PC, adaptar para teclado e rato.
3. Tratar catálogo, guia e reprodução como componentes independentes; limites de codec, protocolo e recursos devem ser apresentados por dispositivo.
4. Preservar progresso e organização do utilizador em atualizações de catálogo; sincronização entre dispositivos exige desenho próprio de segurança e conflitos.
5. Testar listas grandes, EPG com horários e fusos distintos, indisponibilidade do provedor, proteção de credenciais e compatibilidade real em aparelhos.

## REA e limitações

O plugin REA foi chamado para procurar um alvo de navegador por CDP em `127.0.0.1:9222`, mas o endpoint estava indisponível. Uma tentativa de cenário de navegador também não passou a validação dos argumentos. Não houve captura ou engenharia reversa de aplicativos: as conclusões acima são uma análise documental inicial, não evidência de comportamento executado ou arquitetura interna. Para aprofundar com REA são necessários alvos acessíveis, como uma aplicação web aberta num navegador de depuração ou um instalador autorizado, além de cenários de teste controlados.
