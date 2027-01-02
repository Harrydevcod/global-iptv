# Novidades da app Samsung (GLOBAL IPTV)

Cada versão: uma linha por novidade, em português simples. A app mostra estas
linhas na janela "Nova versão" e em Definições > Sobre > Novidades.

## 0.44.5

- Direto sempre perto da emissão: se um canal ficar mais de 45 s atrás do direto (20 s em baixa latência), por paragens a carregar, a app religa-o no direto sozinha. Não conta quando pôs em pausa, nem na pré-visualização, nem ao recuar no direto.

## 0.44.4

- Troca de canal mais rápida ao carregar várias vezes seguidas: o nome e o guia mudam logo, mas só abre o canal onde parar (antes abria cada canal de passagem, o que prendia a TV e atrasava o último).
- Carregar OK duas vezes depressa já não abre o leitor duas vezes por cima um do outro.

## 0.44.3

- Pesquisa inteligente mais robusta: carregar OK várias vezes faz só uma pergunta; uma resposta atrasada já não apaga a pergunta nova; sair da Pesquisa a meio não muda o foco noutro ecrã; sem resposta em 20 s mostra aviso em vez de ficar preso; mensagens claras para chave recusada, limite de pedidos e pedido não percebido.

## 0.44.2

- Revisão visual de todos os ecrãs com nomes compridos e listas grandes.
- Início: canais sem logótipo mostram sempre o nome por baixo (antes só se via "CDT, CDT, CDT" até pôr o foco).
- Guia de TV: o nome do programa a dar começa depois da linha laranja de "agora", que tapava a primeira letra.

## 0.44.1

- Menus laterais sem nada a sair fora: a lista rápida do OK duplo acaba antes da parte esbatida (contador, números e contorno sempre visíveis), a categoria em foco mostra o nome completo em duas linhas, e as descrições das Opções do leitor deixam de ficar cortadas.

## 0.44.0

- Pesquisa inteligente: diga ao microfone do comando (ou escreva) um pedido como "comédias portuguesas recentes" ou "o jogo do Benfica hoje" e carregue em OK. A IA (a sua chave Gemini ou Groq) percebe o pedido e a app mostra os filmes, séries, canais e programas do Guia que encaixam. A IA só recebe a frase, nunca a sua lista nem a conta.

## 0.43.0

- Filmes e Séries (como a Netflix): ao parar o cursor num título das filas, o painel de cima mostra esse título (imagem, ano, duração, resumo). Nos filmes, passados uns segundos, o filme começa a passar sem som nesse painel. Desliga-se em Definições > Aparência > Pré-visualizar filmes.

## 0.42.0

- Filmes e Séries: quando o título não tem imagem larga, o destaque mostra a capa inteira à direita (antes ficava vazio ou com a capa esticada e desfocada).
- Detalhes: imagem de fundo grande à direita, título e resumo maiores e mais arrumados.
- Esperas: canais, filmes e episódios mostram a forma da lista a chegar, em vez da roda a girar.

## 0.41.0

- Início com conteúdo a sério: fila de canais do seu país em direto (pelos países escolhidos em Definições, senão Cabo Verde) e "Novidades em Filmes".
- Os 6 cartões "Explorar" deram lugar a uma linha discreta de atalhos: Rádio, Podcasts, Guia de TV e As minhas contas.

## 0.40.0

- Visual: letra maior nos menus, legendas dos cartões, ajuda das teclas e Guia de TV, para ler bem a 3 metros.
- Filas: o título da fila com o cursor acende a branco (sem a barra laranja ao lado).
- Início: nova fila "Canais favoritos".
- Catálogo: o título diz TV em direto, Filmes ou Séries (em vez de "Catálogo Xtream").
- Guia de TV: o programa escolhido fica azul e os que já passaram ficam mais escuros.
- Leitor: painel do canal mais legível, com o número ao lado do nome.
- Detalhes: capa sem imagem mostra a inicial do título.

## 0.39.2

- Comando: CH+ passa ao canal seguinte e CH− ao anterior (estavam trocados). O mesmo nos episódios e na lista rápida (OK OK).

## 0.39.1

- LG: os canais tocam no leitor da própria TV (HLS), em vez de serem descodificados pela app. Arranque mais rápido e sem travamentos.
- A pré-visualização só abre o canal quando o cursor pára, para não abrir um vídeo por cada canal ao descer a lista.

## 0.39.0

- Primeira versão para TVs LG (webOS 5 ou mais recente): a mesma app da Samsung, instalada em modo de programador.
- Ao sair para o menu da TV, o vídeo pausa e retoma ao voltar.

## 0.38.6

- Tradução de legendas mais rápida: o Gemini traduz 80 falas por pedido, 4 pedidos ao mesmo tempo. O Groq faz um pedido de cada vez, para não passar o limite grátis.

## 0.38.5

- Teclas: Return volta atrás e, no Início, pergunta "Sair da app?" antes de fechar. Exit fecha a app logo.

## 0.38.4

- Chaves de API > "Do PC": recebe as chaves da app do PC pela rede de casa. No PC, abra Definições > Chaves de API > Enviar para a TV e escreva na TV o endereço e o código de 6 dígitos. A TV lembra-se do endereço.

## 0.38.3

- Chaves de API: a TV aceita receber o cofre inteiro de chaves enviado pela app do PC ou do Android (Gemini, Groq, TMDB, OpenSubtitles e SubDL).

## 0.38.2

- Tradução de legendas: o Gemini usa o modelo 3.5 Flash-Lite (os 2.5 fecharam a chaves novas) e segue o modelo que o próprio serviço indicar.
- Ao primeiro limite grátis, a tradução passa a uma parte de cada vez e tenta até 5 vezes, com esperas maiores.
- Se a tradução falhar ou for cancelada, a legenda original volta ao vídeo. O que já estava traduzido fica guardado e não se volta a pedir.

## 0.38.1

- Tradução de legendas mais rápida: o Gemini usa agora o modelo Flash-Lite e traduz três partes ao mesmo tempo.

## 0.38.0

- Tradução de legendas refeita: as falas traduzidas entram logo no vídeo, bloco a bloco, sem esperar pelo fim. O progresso fica no canto do ecrã com o painel fechado, e mostra também quando o serviço pede uma pausa por causa do limite grátis.
- A legenda traduzida fica guardada na TV (até 40), por legenda e língua. Ao escolher outra vez a mesma legenda, entra logo traduzida, sem gastar a chave.

## 0.37.1

- Mini-leitor: já não fica preto (só com som) na TV. Passa a tocar com o motor HTML5, no mesmo ponto, como a pré-visualização dos canais. O mesmo vale ao voltar do ecrã inteiro de um canal para a lista.
- Mini-leitor: Voltar fecha-o sempre, e o ponto onde parou fica guardado. ⏯ volta ao ecrã inteiro.

## 0.37.0

- Mini-leitor nos filmes e episódios: Voltar no ecrã inteiro já não pára o vídeo. Fica a tocar num canto enquanto navega na app. ⏯ volta ao ecrã inteiro, no mesmo ponto; ■ fecha, e Voltar no Início também. Abrir um canal ou outro vídeo fecha-o, e o ponto onde ficou é guardado.
- TV em direto: Voltar continua a levar à lista com a pré-visualização a tocar.

## 0.36.2

- Tradução de legendas com IA mais fiável, igual à app PC/Android 0.40.3. Cada bloco espera até 90 s e o Gemini responde com menos "raciocínio", que era o que o fazia demorar. Os blocos têm agora 25 falas e, se um demorar demais, é partido em dois. Se um modelo deixar de existir, a app passa a um modelo de recurso. Os erros dizem o que o serviço respondeu.

## 0.36.1

- Lista do OK duas vezes por países e categorias: na lista de canais, a seta esquerda mostra os países e, em cada um, as categorias (por exemplo Portugal – Generalistas, Portugal – Desporto). OK abre a categoria e OK num canal troca para ele; cima/baixo passa a mudar de canal dentro dessa categoria. Nos filmes funciona da mesma maneira.

## 0.36.0

- Recuar no direto: nos canais com "Ver de novo", a tecla ⏪ recua 5 minutos de cada vez e ⏩ avança. Quando chega ao fim, volta ao direto sozinho. A tecla ⏸ pausa o direto e, ao continuar, retoma de onde parou.
- Mensagens do operador: avisos como uma manutenção aparecem uma vez no Início, nunca por cima de um vídeo. Se o operador indicar um contacto, aparece em Definições > Sobre.
- Definições > Leitor > "Abrir no último canal" (vem desligado): ao abrir a app, começa no último canal que viu. Voltar leva à lista de canais.

## 0.35.0

- Ecrã inteiro: OK duas vezes abre a lista por cima do vídeo, sem parar o que está a dar. Num canal mostra os canais (com o programa de agora), num episódio mostra os episódios da série e num filme os filmes da mesma categoria. Cima/baixo escolhe, OK troca, e Voltar ou a seta direita fecham, como na app PC/Android.
- Para voltar à lista de canais com a pré-visualização, use Voltar (antes também era OK duas vezes).

## 0.34.3

- Procurar legendas: uma sigla que também é palavra (IT, UP, TV…) seguida de ":" no início fica, porque faz parte do título ("IT: Capítulo Dois").
- Se a procura com o título limpo não encontrar nada, a app procura outra vez com as siglas.

## 0.34.2

- Procurar legendas: todas as siglas de língua e país saem do título, também "IT" (Itália), com ou sem separador ("IT - ", "|IT|", "[IT]", "IT Gomorra", "Gomorra IT"). Palavras escritas em minúsculas, como "It Follows", não são siglas e ficam.

## 0.34.1

- Procurar legendas: as siglas de língua ou país que vêm no título ("EN - ", "PT|", "[PT-BR]", "4K-FR", "… EN" no fim) saem antes de procurar, para encontrar a legenda certa à primeira.

## 0.34.0

- Comando mais leve nas listas: a pré-visualização dos canais usa o HLS da própria TV, que gasta muito menos memória da app. Se o canal não tiver HLS, volta ao formato de antes.
- Filmes e Séries montam só as filas perto do ecrã, em vez de até 480 capas ao mesmo tempo.
- Só os catálogos da conta em uso ficam em memória, e os detalhes de filmes guardados em memória têm limite.

## 0.33.0

- Privacidade: favoritos, recentes, "Continuar a ver" e o endereço do guia XMLTV passam a ficar cifrados na TV. Nas cópias dos catálogos, o utilizador e a palavra-passe saem dos endereços dos canais das listas M3U. Os nomes guardados já não mostram o servidor nem o utilizador. Tudo o que já estava guardado passa sozinho para o formato novo.
- Legendas do SubDL: a descarga aceita os endereços novos do SubDL e tenta outra vez com a sua chave. Quando o site bloqueia, a mensagem diz isso e sugere o OpenSubtitles.

## 0.32.0

- Definições > Chaves de API: todas as chaves (Gemini, Groq, TMDB, OpenSubtitles, SubDL) num só sítio, guardadas cifradas nesta TV. As que estavam em claro passam para lá sozinhas.
- Basta escrever ou colar a chave: a app reconhece de que serviço é, testa-a e diz se é válida. No ecrã só aparecem os 4 últimos caracteres.
- Gemini e Groq podem ter chave os dois: se a IA preferida recusar a chave, usa a outra. Trocar de IA já não apaga a chave.
- Ao guardar uma chave aparece uma janela a confirmar: guardada e válida, recusada (com opção de a apagar) ou guardada sem teste. Trocar uma chave que já existe e apagar uma chave pedem confirmação.
- As chaves voltam a ser testadas sozinhas uma vez por semana. A chave do TMDB também aceita o token v4.

## 0.31.1

- Filas que deslizam para o lado (Vistos recentemente, Continuar a ver, Continuar a ouvir, filas de Filmes e Séries): o cartão escolhido já não fica cortado nas pontas, e as capas aparecem inteiras.

## 0.31.0

- "Continuar a ouvir" no Início: as rádios e os episódios de podcast ouvidos há pouco. OK volta a tocar, e o episódio continua onde parou.

## 0.30.0

- Rádio no Início: estações de Cabo Verde, Portugal, Brasil e outros países, pesquisa pelo nome e rádios favoritas.
- Podcasts no Início: pesquisa, "Seguir" e episódios que continuam onde parou.
- Lembretes no Guia de TV: OK num programa que ainda não começou liga o lembrete, e a app avisa quando começar, com "Ver agora".

## 0.29.2

- Letra nova (Noto Sans) e cores da marca afinadas, iguais às da app de PC e Android: letras e números mais fáceis de distinguir ao longe, azul e laranja mais suaves.

## 0.29.1

- "Entrar com o telemóvel" passa a usar o endereço da marca iptv.novatech.cv.

## 0.29.0

- Contas e palavras-passe guardadas cifradas na TV (as já guardadas são cifradas ao abrir a app).
- Canal de atualizações em Definições > Sobre: Estável recebe só as versões aprovadas pelo operador, Beta recebe todas (chega com a próxima instalação pelo PC).

## 0.28.5

- Teclas: quando a TV está ocupada, só se ignoram as repetidas; a primeira (OK, seta para as opções) passa sempre.
- "Enviar registo para o PC" fica ligado 2 horas, mesmo que a app feche ou atualize.

## 0.28.4

- As opções dos canais, filmes e séries e os menus ficam sempre à frente do vídeo (às vezes ficavam por trás).
- No ecrã inteiro, OK duas vezes minimiza: volta à lista com a pré-visualização do canal que estava a dar, para escolher outro. Return faz o mesmo.
- Botão Guia do comando abre o Guia de TV em qualquer ecrã, no último canal visto.
- Foco das capas mais leve para a TV (navegação mais fluida).

## 0.28.3

- "Atualizar agora" já não deixa a app presa: fecha primeiro o vídeo, mostra "A atualizar…" e reabre sozinha. Se a TV não reabrir em 8 segundos, aparece "Atualização concluída" e OK fecha a app para a voltar a abrir.

## 0.28.2

- Menos memória ocupada, para acabar com as paragens de vários segundos a navegar nas listas:
  - capas e logótipos só carregam perto do ecrã e saem da memória quando se afastam;
  - imagens do TMDB pedidas no tamanho que a TV mostra (antes vinham em tamanho original);
  - a pré-visualização dos canais deixa de guardar todo o vídeo já visto.

## 0.28.1

- Abrir um filme ou canal (OK) e sair com Return já não deixam o comando preso: o ecrã muda logo e só depois a TV abre ou fecha o vídeo.
- Retomar um filme a meio já não prende a TV ao saltar para o ponto onde ficou.
- Teclas carregadas outra vez enquanto a TV estava ocupada são ignoradas, para não abrir nem fechar outra coisa sem querer.
- Registo para o PC: mede cada passo do leitor e a memória livre da TV.

## 0.28.0

- Definições > Leitor > Enviar registo para o PC: para o suporte ver na TV real os erros, o tempo de resposta de cada tecla e a memória. Só na rede de casa, sem endereços nem palavras-passe, e desliga-se sozinho ao fim de 30 minutos.

## 0.27.3

- Canais: quando o canal não volta depois das 4 tentativas, aparece o aviso de erro (antes ficava a carregar para sempre).
- Canais: escolher outra qualidade nas opções volta a abrir o canal sempre.
- Leitor: menos trabalho escondido ao trocar entre pré-visualização e ecrã inteiro.

## 0.27.2
- Comando mais rápido nos filmes e episódios: o leitor consulta a TV menos vezes (hora do vídeo 1x por segundo e só quando é preciso, sem vigia do som nos filmes, faixas e legendas lidas com menos frequência) e o avanço com as setas responde mais depressa.

## 0.27.1
- Filmes com menos paragens: a vigia do som já não reabre o filme quando o ficheiro não indica a faixa de áudio (causava cortes a cada poucos segundos) e o leitor guarda mais reserva nos filmes e episódios.

## 0.27.0
- Início: "Vistos recentemente" mostra os logótipos dos canais em grande (o nome só aparece ao escolher) e "Continuar a ver" mostra as capas dos filmes e séries com a barra de progresso.

## 0.26.1
- Corrigido: no ecrã inteiro a app voltou a usar o leitor da Samsung (o HTML5 deixava o comando lento e escondia as faixas de áudio e legendas).
- Opções do canal (seta direita): nova secção Qualidade de vídeo para escolher a versão SD/HD/FHD/4K do canal.

## 0.26.0
- Séries > Resumo até aqui: a IA conta o que aconteceu até ao último episódio que viu, sem revelar o que vem a seguir. Usa a chave Gemini ou Groq de Definições > Legendas online.
- Filmes: o filme em destaque começa a passar sem som depois de 3 s parado nele (30 s no máximo). Desliga-se em Definições > Aparência.

## 0.25.1
- Pré-visualização dos canais com imagem: no motor Automático usa o leitor HTML5 na caixa pequena (o da Samsung só dava som) e o leitor da Samsung no ecrã inteiro.

## 0.25.0
- Saltar genérico: a app aprende onde está a abertura de cada série quando salta para a frente no início de um episódio. Nos episódios seguintes aparece o botão "Saltar genérico" (OK).
- Ainda está a ver? Depois de 3 episódios seguidos sem tocar no comando, a série pausa e pergunta.
- Cada série lembra o áudio e as legendas que escolheu e repõe-nos no episódio seguinte.
- Filmes e Séries com filas "Escolhidos para si" e "Porque viu…", e as categorias que mais vê aparecem primeiro.

## 0.24.2
- Definições > Leitor > Diagnóstico do vídeo: mostra as medidas do vídeo e deixa ver por trás das margens, para encontrar a causa da pré-visualização preta.

## 0.24.1
- Pré-visualização dos canais: nova correção para a imagem preta só com som no leitor da Samsung (a área do leitor passa a acompanhar a caixa da pré-visualização).

## 0.24.0
- Direto religa sozinho quando a ligação cai ou o canal deixa de responder: 4 tentativas (2, 5, 10 e 20 s), com aviso no ecrã. OK religa já.
- Corrigido: ao passar da pré-visualização ao ecrã inteiro, um canal que tinha falhado ficava preto sem aviso.
- Qualidade automática escolhe até FHD; as versões 4K só abrem se as escolher.
- Definições > Sobre > Registo de erros > Enviar ao suporte: código QR com a versão, a TV e os últimos erros, para enviar pelo telemóvel.

## 0.23.0
- Modo noite (Definições > Aparência): cores quentes, texto creme e menos brilho, para não cansar a vista às escuras. Automático das 19h às 7h, ou sempre ligado ou desligado.

## 0.22.1
- Pré-visualização: botões discretos integrados na imagem (só o ícone; o nome aparece ao escolher).

## 0.22.0
- Corrigido: a pré-visualização dos canais tinha só som, sem imagem, em algumas TVs Samsung.
- Botões "Ecrã inteiro" e "Fechar" agora ficam dentro da imagem da pré-visualização, que ficou maior.

## 0.21.0
- Vigia do som: se a imagem continua mas o som desaparece, a app volta a ligar o áudio sozinha e, se não chegar, religa o vídeo no mesmo sítio.
- Canais que trocam o formato do som a meio (ex. AC3 para AAC) voltam a ter som sem mexer no comando.
- Ao sair para o menu da TV e voltar, o leitor da Samsung é suspenso e reposto, para não perder o som.
- Nas opções do leitor: "Recuperar o som".

## 0.20.0
- Séries: cartão "Próximo episódio" nos últimos 30 s, com contagem (OK vê já, Voltar fica).
- Avanço rápido acelera com toques seguidos (10 s, 30 s, 1 min); as teclas ⏩ ⏪ do comando também funcionam.
- O leitor mostra quanto falta e a que horas termina.
- Se um filme ou episódio falhar, a app tenta outra vez sozinha a partir de onde estava.
- Episódios com nomes limpos, marca "Visto" e botão para continuar ou ver o seguinte.

## 0.19.0
- Cores mais claras: fundos e cartões em azul-ardósia em vez de quase preto, com o mesmo azul e laranja da marca.

## 0.18.0
- Guia de TV externo (XMLTV): em Definições > Guia de TV, cole o endereço de um guia ou use o guia completo do servidor. As listas M3U com guia carregam-no sozinhas.
- Pesquisa por programa: com o guia carregado, a Pesquisa também encontra programas de agora e das próximas horas.

## 0.17.0
- Organizar grupos (na lista de canais): esconda os grupos que não vê e fixe os preferidos no topo. Guardado por perfil.

## 0.16.0
- A minha lista: nos detalhes de um filme ou série, carregue em "A minha lista" para o guardar. Aparece no Início e no topo de Filmes e Séries.
- Aviso no Início quando a conta termina daqui a 7 dias ou menos.

## 0.15.0
- Entrar com uma lista M3U: em Fontes, escolha "Lista M3U" e cole o endereço. Canais, filmes e séries aparecem como numa conta Xtream.
- Se colar uma ligação get.php com utilizador e palavra-passe, a app liga-se como conta Xtream, com guia de TV e Ver de novo.

## 0.14.0
- Ver de novo: no Guia de TV, recue até 24 h e abra programas que já passaram (canais com arquivo, marcados com a seta).
- A app abre logo com os canais, filmes e séries da última vez e atualiza-os sozinha em segundo plano.

## 0.13.1
- Corrigido: listas grandes de filmes, séries e canais já não falham ao fim de 20 s.
- Enquanto carrega, mostra quantos MB já chegaram; se a ligação cair, tenta outra vez.

## 0.13.0
- Novo visual: azul e laranja da marca e letra nova, mais legível ao longe.
- O botão com o foco acende a laranja, para ver logo onde está.
- Início mais útil depois de entrar: atalhos para TV em direto e Filmes.
- Notas, anos e durações mais limpos nos filmes e séries.
- Canais sem logótipo mostram as iniciais com cor própria.
- Definições com índice à esquerda: salte direto para Legendas, Sobre, etc.
- Mini-guia do canal redesenhado: logótipo, tempo que falta e teclas desenhadas.
- Pesquisa mostra os canais vistos recentemente.

## 0.12.0
- Aviso de nova versão: janela com as novidades e o botão "Atualizar agora".
- Depois de atualizar, a app mostra o que mudou.
- Definições > Sobre > Novidades: ver as mudanças das últimas versões.

## 0.11.0
- Países preferidos em Filmes e Séries (para tudo ou só nos destaques).
- Títulos e descrições na sua língua, com a chave TMDB ou a IA das legendas.

## 0.10.0
- Várias contas Xtream: usar, verificar, remover e adicionar.
- Testar a fonte: tempos da conta, dos catálogos e do arranque do vídeo.

## 0.9.0
- Versão dos canais (Automática, Como escolhido, Poupar dados) e atraso no direto.
- Filmes e séries em mosaico ou lista, apagar "Continuar a ver" e registo de erros.

## 0.8.0
- Legendas num submenu e até 3 línguas preferidas, ligadas sozinhas.

## 0.7.0
- Enviar a legenda e as chaves das legendas pelo telemóvel (QR).

## 0.6.0
- Traduzir legendas com IA (Gemini ou Groq).

## 0.5.0
- Procurar legendas online (OpenSubtitles e SubDL).

## 0.4.0
- Abrir legendas da pen ou do disco USB.

## 0.3.0
- Opções no leitor: áudio, legendas, sincronização, proporção, favorito e estatísticas.
