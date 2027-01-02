# Histórico de versões — GLOBAL IPTV

Regra: a versão está em `apps/global_iptv/pubspec.yaml` (e no
`defaultValue` de `appVersion` em `lib/tv/settings_screen.dart`).
O n.º da compilação é o do GitHub Actions e sobe sozinho a cada envio.

- **1.0.0** quando: testada em box/TV Android real, chave de assinatura
  definitiva e `applicationId` final.
- Subir o **meio** (0.10, 0.11…) a cada conjunto de funcionalidades;
  o **último** (0.9.1…) só para correções.

## 0.47.0 — Atraso do direto tratado sozinho

- Novo modo "Automático" (por omissão, PC e Android): o direto vigia o
  atraso e, se passar de ~15 s (depois de uma pausa, de uma paragem ou
  de o servidor começar muito atrás), acelera 3 % sem se notar até ficar
  a ~10 s da emissão. Acima de 45 s volta a ligar no ponto mais recente.
  Depois de uma paragem espera 30 s antes de acelerar.
- "Baixa latência" (desporto, ~3 s) e "Estável" (não mexe no atraso)
  continuam em Definições > Qualidade de vídeo > Atraso no direto.

## 0.46.3 — Ecrã inteiro nunca fica preso ao voltar

- Corrige a 0.46.2: depois de abrir um leitor, a lista deixava de
  responder aos cliques.
- "Ver" clicado várias vezes (filmes, séries, continuar a ver, recentes)
  abre um só leitor.
- Ao fechar o último leitor, a janela sai sempre do ecrã inteiro (antes
  podia ficar presa sem barra de título e sem forma de fechar).

## 0.46.2 — Passagem pré-visualização ↔ ecrã inteiro sem som a dobrar

- Cliques repetidos durante a passagem já não abrem outro leitor nem
  outra pré-visualização (o som ficava duplicado, triplicado…).
- Um leitor entregue e não usado fecha logo quando começa outro canal.
- Esc repetido logo depois de sair do leitor já não sai também da lista.
- Esmaecimento da janela mais curto (cerca de metade do tempo).

## 0.46.1 — Canal Estável só recebe versões aprovadas

- A app lia só as 30 últimas releases; com a aprovada mais antiga do que
  isso, o canal Estável caía para a última versão (não aprovada). Agora
  lê 100 e, se não encontrar nenhuma aprovada, não atualiza.

## 0.46.0 — Botões na barra de baixo do leitor

- Filmes e séries: a barra de baixo (pausa, volume, tempo) ganhou
  Legendas, Áudio, Enviar para a TV, Opções e, no PC, Mini-leitor e
  Ecrã inteiro, como nos outros leitores.
- Direto no PC: barra de baixo com canal anterior/seguinte, pausa e os
  mesmos botões; aparece ao mexer o rato.
- Legendas e Áudio abrem só essa parte do painel. Em cima fica só o
  título, minimizar e fechar.

## 0.45.0 — Mini-leitor arrastável e visível com a app minimizada

- O mini-leitor dos filmes e séries arrasta-se para qualquer sítio da
  janela e fica nesse sítio nos filmes seguintes.
- PC: ao minimizar a app com o mini-leitor aberto, a janela passa a um
  mini-leitor sempre por cima das outras janelas (arrasta-se pelo ecrã,
  duplo clique ou Esc volta à app, ecrã inteiro abre o filme).

## 0.44.4 — Sem o botão antigo "Ecrã inteiro" na pré-visualização

- Retirado o botão "Ecrã inteiro" por baixo da pré-visualização; ficam
  só os botões discretos dentro do vídeo (maximizar e fechar).

## 0.44.3 — Esc no Início pergunta "Sair da app?"

- Esc no PC segue o Return da TV: fecha o que estiver aberto, volta
  atrás e, no Início, fecha primeiro o mini-leitor e depois pergunta
  "Sair da app?" (Sair / Ficar, foco em Ficar; Esc outra vez fica).

## 0.44.2 — Tradução de um filme em 30 s a 1 min

- DeepL: 50 falas por pedido, 4 pedidos ao mesmo tempo (um filme de
  ~1200 falas em cerca de 20–40 s).
- Gemini: 80 falas por pedido, 4 ao mesmo tempo (cabe no limite grátis de
  ~15 pedidos por minuto: cerca de 1 min).
- Groq: 25 falas, um pedido de cada vez (o limite grátis de tokens por
  minuto é pequeno; é o mais lento).

## 0.44.1 — Esc no PC faz de Voltar

- No Windows, Esc fecha o que estiver aberto (janela, menu, lista rápida)
  e, se não houver nada, faz o mesmo que o botão Voltar/Return do comando:
  sai do ecrã inteiro para a lista (o vídeo continua no mini-leitor ou na
  pré-visualização), volta ao ecrã anterior. No Início não fecha a app.

## 0.44.0 — Enviar chaves de API para a TV

- Definições > Chaves de API > "Enviar para a TV": o PC mostra o seu
  endereço na rede e um código de 6 dígitos durante 5 minutos. Na app da
  TV (Chaves de API > Receber do PC) escreve-se os dois e a TV recebe
  todas as chaves de uma vez, pela rede de casa (nada passa pela
  internet). Funciona uma só vez; 5 códigos errados fecham o envio.

## 0.43.3 — Lista de legendas sem traduções a meio

- A parte já traduzida que aparece no vídeo durante a tradução é trocada
  no lugar, em vez de juntar uma legenda nova à lista a cada atualização.
- Se a tradução falhar ou for cancelada, a parcial sai da lista e volta a
  legenda original (o que já foi traduzido continua guardado para
  retomar).

## 0.43.2 — Tradução: modelos novos do Gemini e limite do Groq

- Gemini: os modelos 2.5 já não abrem para chaves novas (erro 404 no
  registo). Passa a usar o gemini-3.5-flash-lite e, se o Google recusar
  um modelo, segue o que ele próprio sugere na resposta.
- Com vários lotes ao mesmo tempo, um modelo recusado já não salta a
  lista inteira de recurso.
- Groq/DeepL ocupados (limite grátis por minuto): passa a um lote de cada
  vez e tenta até 5 vezes, com espera crescente, em vez de desistir.

## 0.43.1 — Indicador da tradução visível

- O indicador da tradução (percentagem e cancelar) ficava escondido por
  baixo do vídeo. Agora aparece por cima, no canto superior esquerdo, e
  mostra há quantos segundos espera pela resposta do serviço.
- Um pedido parado a meio já não prende a tradução: o limite de tempo vale
  para a resposta inteira.
- A janela "Traduzir legenda" fecha logo mesmo que guardar a chave demore.

## 0.43.0 — DeepL na tradução de legendas

- Traduzir legenda tem um 3.º motor, o DeepL (como no Subtitle Edit), ao
  lado do Gemini e do Groq. Chave grátis em deepl.com/pro-api (DeepL API
  Free, 500 mil caracteres por mês); a app reconhece-a ao colar e testa-a
  em Definições > Chaves de API. O motor escolhido fica lembrado.
- O Google Tradutor sem chave (outra opção do Subtitle Edit) não foi
  incluído: o Google recusa estes pedidos automáticos.

## 0.42.0 — Tradução de legendas em segundo plano

- Traduzir já não prende o ecrã: a janela só escolhe a língua e a chave, e
  o vídeo continua. Um indicador no canto mostra a percentagem (com
  cancelar) e a legenda no vídeo vai sendo trocada pela parte traduzida.
- No fim a legenda traduzida fica escolhida e lembrada para este título.
- Cada tradução fica guardada no aparelho: a mesma legenda sai logo da
  próxima vez, e uma tradução interrompida continua de onde ficou.
- Mais rápida: Gemini 2.5 Flash-Lite por omissão (os outros ficam de
  recurso), 3 blocos de 20 falas ao mesmo tempo, 45 s por bloco.

## 0.41.1 — Mini-leitor só com rato ou toque

- Na box Android TV (comando), Voltar num filme fecha o leitor como antes:
  o mini-leitor só aparece no PC e no telemóvel usado ao toque, onde há
  forma de o fechar.

## 0.41.0 — Voltar continua a tocar

- Filmes e séries: Voltar no ecrã inteiro passa o vídeo para um mini-leitor
  no canto inferior direito da app (PC e telemóvel), com pausa, ecrã
  inteiro (volta sem recarregar, no mesmo ponto) e fechar. Abrir outro
  vídeo ou canal fecha-o; o ponto fica guardado ao fechar.
- TV em direto: Voltar devolve o canal à pré-visualização ao lado da
  lista, sem cortar a imagem, mesmo que o canal tenha sido aberto direto
  em ecrã inteiro.

## 0.40.3 — Tradução de legendas com IA sem "demorou a responder"

- O Gemini levava mais de 25 s a traduzir cada bloco e a app desistia.
  Agora espera até 90 s, pede menos raciocínio ao Gemini (resposta mais
  rápida), envia blocos de 25 falas e, se um bloco ainda demorar, parte-o
  em dois em vez de parar a tradução.

## 0.40.2 — Botões dentro da pré-visualização

- Na pré-visualização (TV em direto, filmes e séries), ecrã inteiro e
  fechar passam a estar no canto do vídeo, translúcidos, e ficam nítidos
  com o rato por cima ou com foco do comando, como na app da TV.

## 0.40.1 — Lista rápida igual à da TV

- Seta esquerda abre "Países e categorias" numa só lista: "Lista atual" em
  cima, depois um título por país e as suas categorias. A categoria aberta
  aparece como "Portugal – Desporto". Voltar ou seta direita regressam aos
  canais; outra vez fecham.

## 0.40.0 — Lista rápida por país e categoria

- Na lista rápida (OK duplo / clique direito duplo), seta esquerda sobe da
  lista de canais para as categorias do país e depois para os países
  (ex.: Portugal › Geral, Desporto…). Escolher outra categoria mostra os
  seus canais (ou filmes) e escolher um troca logo, sem sair do ecrã
  inteiro. Respeita grupos escondidos e controlo parental.

## 0.39.1 — "Abrir no último canal" nas definições do Leitor

- A opção passa da secção "Ao abrir" para a secção "Leitor" das
  Definições. Continua desligada por defeito: a app só abre no último canal
  se a ligar.

## 0.39.0 — Lista rápida no leitor

- No ecrã inteiro, OK duas vezes seguidas no comando (ou clique direito
  duas vezes no PC) abre uma lista à esquerda por cima do vídeo: canais
  num canal, episódios numa série, filmes da mesma lista ou categoria num
  filme. O vídeo continua a tocar; escolher troca logo para esse conteúdo.
  Voltar, Esc ou seta direita fecham a lista.

## 0.38.9 — Voltar do ecrã inteiro para a lista sem saltos

- PC: ao voltar do leitor para a lista, a janela esmaece, fecha o leitor e
  sai do ecrã inteiro enquanto está invisível, e reaparece já com a lista
  no tamanho final.
- PC: entre ecrãs só um esmaecimento curto (160 ms), em vez do "zoom" do
  Windows.

## 0.38.8 — Transições de janela suaves no PC

- Ecrã inteiro, janela e mini-leitor: a janela esmaece, muda de tamanho e
  de sítio enquanto está invisível e volta já no estado final (antes viam-se
  os saltos de tirar o maximizar, redimensionar e mover).
- O mini-leitor só troca de ecrã com a janela invisível.

## 0.38.7 — Sigla que faz parte do título fica

- "IT: Capítulo Dois" mantém o IT (sigla que também é palavra, seguida de
  dois pontos).
- Se a procura sem siglas não encontrar nada, a app procura de novo com o
  título como está na lista.

## 0.38.6 — Siglas de idioma sempre fora da procura de legendas

- Siglas em maiúsculas (IT, EN, PT, FR, ES…) saem do título da procura em
  qualquer posição, mesmo sem separador ("IT Gomorra" → "Gomorra").

## 0.38.5 — Procura de legendas sem etiquetas de idioma

- O título usado na procura de legendas deixa de levar as etiquetas de
  idioma da lista ("EN - ", "PT-BR | ", "|EN|", " - VOSTFR", "MULTI"…).

## 0.38.4 — Tradução de legendas com o Gemini

- Se o modelo do Gemini (ou do Groq) deixar de existir, a tradução passa
  sozinha ao modelo seguinte da lista.
- Chave do Gemini inválida (o Google responde 400) mostra "recusou a chave".
- O erro mostra a mensagem do serviço e fica no registo de erros.

## 0.38.3 — Trailer no PC numa janela própria

- Windows: o trailer abre numa janela do Edge sem barras, centrada sobre a
  app (o componente WebView2 do flutter_inappwebview fechava a app com
  falha de acesso). Sem Edge, abre no navegador.

## 0.38.2 — Trailer no PC sem fechar a app

- Windows: o trailer abre sempre sem aceleração gráfica (o leitor interno
  fazia a app fechar no PC com placa Intel).
- Se a app fechar com o trailer aberto, da vez seguinte pergunta antes de
  abrir o leitor interno (YouTube ou tentar de novo).
- Compilação do APK: cache do Gradle e até 3 tentativas (o Maven Central
  respondia 429).

## 0.38.1 — SubDL e trailer: novas tentativas

- SubDL: se a descarga anónima for recusada, tenta de novo com a chave
  (parâmetro api_key e cabeçalho x-api-key); a mensagem diz se o site
  bloqueou ou se o ficheiro não existe, com o caminho pedido (sem chave).
- Trailer no Windows: "Tentar de novo" abre o WebView2 sem aceleração
  gráfica.

## 0.38.0 — legendas, cancelar descargas, trailers e botões no leitor

- Legendas: ao abrir um filme sem legendas no disco, o leitor recebia uma
  lista de legendas com uma entrada vazia e dava erro ("Can not open
  external file"); esse erro podia fazer a app reabrir o vídeo e perder a
  legenda acabada de juntar. A lista vazia agora é limpa. A legenda
  descarregada vai para um .srt normal e as falhas ficam no registo de
  erros (sem chaves).
- Transferências: botão Cancelar (com confirmação) na ficha do filme, nos
  episódios e no ecrã Transferências, também em pausa ou na fila.
- Trailers no Windows: o WebView2 usa uma pasta própria em AppData; se o
  leitor não arrancar em 10 s aparece "Tentar de novo" (com pasta nova) e
  "Abrir no YouTube"; sem WebView2 instalado, diz como resolver. Os botões
  (fechar, ecrã inteiro/recolher, abrir no YouTube) ficam por cima do vídeo
  e escondem-se sozinhos; em ecrã inteiro o PC passa mesmo a ecrã inteiro.
- Leitor no PC: mini-leitor, minimizar, ecrã inteiro (F11) e fechar na
  barra de cima do leitor.

## 0.37.0 — chaves de API num cofre único

- Definições > Chaves de API: todas as chaves (Gemini, Groq, TMDB, YouTube,
  OpenSubtitles, SubDL) num só ecrã. "Colar chave" reconhece o serviço pelo
  formato (AIza…, gsk_…, token TMDB), pergunta só quando é ambíguo, testa a
  chave no serviço (a funcionar / recusada / limite / sem internet), guarda
  e apaga-a da área de transferência. A chave aparece sempre mascarada.
- Um só registo cifrado no armazenamento seguro do sistema
  (global_iptv_api_keys_v1); as chaves antigas passam para lá sozinhas e
  saem dos registos de legendas e trailers.
- Chave da Groq colada com Gemini escolhido (ou o contrário) troca o
  fornecedor; sem chave no escolhido, a IA usa o outro.
- O registo de erros apaga chaves soltas (AIza…, gsk_…, tokens JWT,
  cabeçalhos x-goog-api-key/Api-Key).
- Guardar chaves passa a confirmar: janela "Chaves guardadas" com cada
  chave mascarada e o teste no serviço (Definições, Legendas, Trailers e
  ecrã de chaves). Apagar uma chave pede confirmação. Sair das Definições
  com chaves escritas e não guardadas pergunta se quer guardar.

## 0.36.2 — app do PC já não fecha ao trocar de canal

- Windows: a app fechava sozinha ao trocar de canal (erro 0xc0000409 em
  flutter_windows.dll, visto desde a 0.25). Causa: o leitor de vídeo
  (media_kit_video) trocava a textura do vídeo e o Flutter pedia a nova
  antes de ela existir. Corrigido na cópia em third_party/media_kit_video.

## 0.36.1 — estatísticas anónimas ligadas

- Primeira versão compilada com GLOBAL_STATS_URL: envia uma vez por dia
  o resumo anónimo para https://iptv.novatech.cv/api/stats (desligável
  em Definições > Privacidade). Serviço com limite de 30 envios por IP
  a cada 10 minutos.

## 0.36.0 — medir o zapping e estatísticas anónimas (desligadas)

- Definições > Sobre > "Tempo de troca de canal": mede o zapping neste
  aparelho (mediana, percentil 90, canais mais lentos) e copia o
  resultado para enviar ao suporte. Antes só existia em versões de teste.
- Estatísticas anónimas preparadas (minutos por canal, erros, zapping;
  1 envio por dia, sem conta, endereços nem identificação do aparelho,
  nada em modo anónimo, desligável em Privacidade). Só ficam ativas
  quando a variável do repositório GLOBAL_STATS_URL estiver definida;
  nesta versão não recolhem nem enviam nada.

## 0.35.0 — mensagens do operador e álbum inteiro em Continuar a ouvir

- Mensagens do operador: a app lê `operador/config.json` do ramo
  `operador` (editável no GitHub) ao abrir. Mostra cada mensagem uma vez
  no Início (nunca por cima de vídeo), pede para atualizar abaixo da
  `minVersion`, e mostra o contacto de suporte em Definições > Sobre.
  Só texto: servidores e contas nunca vêm deste ficheiro. Instruções em
  `operador/LEIA-ME.md` nesse ramo.
- Continuar a ouvir: música e audiolivros do disco voltam com o álbum ou
  livro inteiro na fila, na faixa onde estava.

## 0.34.0 — direto ao toque, abrir no último canal e recuar no direto

- Telemóvel/tablet: tocar no canal em direto mostra, com o mini-guia, uma
  barra de botões (sair, canal anterior/seguinte, recuar 10 s, pausa,
  opções). Com comando ou rato não aparece.
- Definições > Ao abrir > "Abrir no último canal": a app liga logo no
  canal que estava a ver, como uma box (por perfil; desligado por omissão,
  nunca em modo anónimo nem no perfil Crianças).
- Recuar no direto: a app guarda cerca de 1 minuto do que já passou;
  deslizar para a esquerda (ou o botão) recua 10 s sem voltar a pedir ao
  servidor. Fora do modo baixa latência.
- Registo de erros e "Enviar ao suporte" tiram também o utilizador e a
  palavra-passe dos endereços curtos das listas M3U.

## 0.33.0 — continuar a ouvir e filas sem transbordar

- Início: nova fila "Continuar a ouvir" com o rádio, os episódios de
  podcast, a música e os audiolivros ouvidos por último. Rádio volta em
  direto; o resto retoma no ponto onde parou. Botão "Gerir" para tirar
  da lista. Por perfil, nada em modo anónimo, e o perfil Crianças não vê
  rádio nem podcasts.
- Filas horizontais (Vistos recentemente, Continuar a ver, filmes,
  séries…): os cartões já não saem da fila para cima das margens ao
  deslizar, em todas as plataformas (PC, telemóvel, box e Android TV).

## 0.32.0 — telemóvel com layout próprio

- Início no telemóvel: o menu passa para a barra de baixo (Início, TV,
  Filmes, Séries, Pesquisa), ao alcance do polegar; a fila do topo fica
  só para TV e PC.
- No telemóvel (toque) os botões já não aparecem laranja nem com contorno
  ao abrir o ecrã; o foco laranja só se mostra com comando ou teclado.
- "Enviar ao suporte" no telemóvel mostra só o texto para copiar (o QR
  servia para ler com outro aparelho).
- "Resumo até aqui" e "Ainda está a ver?" ajustados à largura do ecrã;
  botão "Saltar genérico" mais junto ao canto.

## 0.31.0 — 2026-12-23

Iguala a app da TV Samsung:
- Séries: a app aprende onde está o genérico de abertura quando o salta para a frente e passa a mostrar "Saltar genérico" (OK salta). O áudio e as legendas escolhidos ficam para os outros episódios da mesma série.
- "Ainda está a ver?": depois de 3 episódios seguidos sem tocar no comando, a app pára e pergunta.
- Filmes: filas "Escolhidos para si" (as categorias que mais vê) e "Porque viu…" (parecidos com o último que abriu, ainda por ver).
- Séries: "Resumo até aqui" com IA (a chave Gemini/Groq das legendas). Só conta o que já viu, sem estragar surpresas.
- Definições > Sobre > "Enviar ao suporte": código QR com a versão e os últimos erros, sem contas nem palavras-passe.
- Definições > Sobre > "Canal de atualizações": Estável (só versões aprovadas) ou Beta (cada versão nova). Enquanto não houver versões aprovadas, o Estável recebe a última.

## 0.30.0 — 2026-12-23

Novidades:
- Modo noite: das 19h às 7h a app passa a cores mais escuras e quentes, com menos luz azul, como na app Samsung. Em Definições > Aparência pode escolher "19h–7h", "Sempre" ou "Nunca".
- Menu do topo (Início, TV, Filmes…) numa linha própria em ecrãs até 1500 px, com letra maior e sempre com os nomes. Na TV deixou de encolher.

## 0.29.0 — 2026-12-23

Novo visual (o mesmo da app Samsung):
- Cores da marca azul + laranja em toda a app, fundos azul-ardósia (nunca preto puro). O laranja fica só para o foco, o progresso e o botão com foco.
- Letra Noto Sans, escolhida por medição entre 20 letras: maior altura das minúsculas, "I", "l" e "1" e "0"/"O" mais fáceis de distinguir ao longe, números de largura fixa.
- Cores afinadas para TV: menos saturadas (as TVs exageram a cor), texto secundário mais claro e azul do texto com contraste suficiente para ler a 3 m (APCA Lc 60). Azul e laranja continuam distinguíveis para daltónicos.
- Texto pequeno ligeiramente maior. Cores dos perfis menos vivas e sem violeta.
- Sem gradientes decorativos, sem roxo, sem estrelas em texto (★), sem separadores "·" e sem etiquetas em maiúsculas.
- Textos revistos: tratamento por "você" em toda a app e menos frases feitas.

## 0.28.0 — 2026-12-23

Novidades:
- País do utilizador: no 1.º arranque a app pergunta se pode usar a localização aproximada. Só guarda o país, nunca a posição. Sem autorização, usa o fuso horário do aparelho (não pede nada).
- Com o país: os canais desse país aparecem primeiro na lista, a rádio abre nas estações desse país e os podcasts pesquisam no catálogo desse país (com Portugal como alternativa).
- Língua: a interface e os títulos/descrições são sugeridos pelo país (ex.: Brasil → português do Brasil, França → francês).
- Definições > País: ver o país e a origem, usar a localização, voltar ao fuso horário ou escolher à mão.

## 0.27.0 — 2026-12-23

Novidades:
- Rádio: estações de Cabo Verde e do mundo (Radio Browser), pesquisa por nome e género, favoritas por perfil. O nome da música vai-se atualizando enquanto toca.
- Podcasts: pesquisa no catálogo de Portugal, feeds RSS, subscrições e continuar onde ficou, por perfil.
- Ecrã de bloqueio do Android: na rádio não mostra seguinte/anterior.

Correções:
- Conteúdo local no Windows: o histórico deixa de se perder quando o mesmo caminho é escrito com outras maiúsculas ou barras.
- Perfil Crianças sem rádio nem podcasts; "Apagar tudo" limpa também rádio e podcasts.

## 0.26.0 — 2026-12-23

- **Entrar com o telemóvel em qualquer rede** (PC e Android): o código QR
  passa a usar o mesmo serviço da app Samsung (iptv.novatech.cv), por isso o
  telemóvel já não tem de estar no mesmo Wi-Fi. Funciona com dados móveis.
  Os dados vão cifrados com uma chave que só existe no código QR: o serviço
  não os consegue ler. Sem internet, volta ao modo antigo pela rede local.

## 0.25.2 — 2026-12-19

Melhoria:
- Telemóvel/TV Android (e Windows): o leitor destes aparelhos só traz um filtro de som, o equalizador. Os modos de som e o equalizador da música passam a usá-lo para os graves e os agudos, por isso "Melhorado", "Graves" e as predefinições do equalizador voltam a ter efeito sem falhar os canais. Sem limitador, cada reforço fica no máximo em +8 dB para não distorcer.

## 0.25.1 — 2026-12-19

Correção:
- Canais em direto a falhar (som e vídeo aos soluços) com qualquer modo de som que não fosse "Original". O leitor do Windows vem sem a maioria dos filtros de som e o canal religava sem parar. Agora a app pergunta ao leitor que filtros tem e só usa esses (com alternativas equivalentes); se mesmo assim algum falhar, tira os efeitos e o canal continua.
- Definições > Som e o equalizador avisam quando o aparelho não tem estes filtros. Os graves do 5.1 continuam na mistura estéreo em todos os aparelhos.

## 0.25.0 — 2026-12-19

- **Equalizador no leitor de música** (botão "Equalizador" no ecrã "A
  tocar"): 6 bandas (60 Hz a 15 kHz, como no Spotify) e predefinições
  Reforço de graves, Pop, Rock, Hip-hop, Eletrónica, Kizomba e zouk, Jazz,
  Clássica, Acústico e Voz. Só mexe na música; os filmes ficam com os
  ajustes gerais.
- **Volume igual entre faixas** (ReplayGain, ligado por omissão).
- **Conversão de frequência de alta qualidade** (ex.: 44,1 → 48 kHz) em
  todos os leitores.
- **PC: som direto à placa** (modo exclusivo do Windows), opcional.

## 0.24.0 — 2026-12-19

- **Graves de volta nos filmes 5.1:** ao passar 5.1/7.1 para 2 colunas ou
  auscultadores, o canal dos graves (LFE) era deitado fora. Agora entra na
  mistura (bombo, explosões, baixo).
- **Som melhorado por omissão:** graves +4 dB e agudos +2 dB, com limitador
  para não distorcer.
- **Ajustes de som** (Definições > Som, "Som e graves" nas opções do leitor
  e "Som" no ecrã "A tocar"): predefinições Melhorado, Original, Graves,
  Graves fortes, Cinema, Noite e Voz; graves e agudos à mão; diálogos mais
  audíveis; modo noite. Muda logo no que está a tocar.

## 0.23.0 — 2026-12-19

- **Controlos de música no ecrã de bloqueio (Android):** capa, título,
  barra de tempo, tocar/pausa, anterior/seguinte, também na notificação,
  no relógio e nos botões dos auscultadores/Bluetooth.
- **Pausa sozinha** numa chamada, quando outra app começa a tocar ou ao
  tirar os auscultadores; retoma depois de uma interrupção curta.
- A música continua com a app fechada; "Fechar" na notificação para tudo.

## 0.22.0 — 2026-12-19

- **Leitor de áudio tipo Spotify** para música e audiolivros do conteúdo
  local: ecrã "A tocar" com capa grande e fundo na cor dela, barra de
  tempo, aleatório, repetir (todas/uma), fila "A seguir" e letra
  sincronizada (ficheiro `.lrc` ao lado da faixa).
- **Continua a tocar enquanto navega:** mini-barra em baixo (no início e no
  conteúdo local) com capa, pausa, anterior/seguinte e fechar. No Android
  continua com a app em segundo plano (notificação "A tocar").
- **Audiolivros:** retoma onde parou, ±30 s, velocidade (0,75x a 2x, sem
  voz alterada) e temporizador para dormir (minutos ou fim do capítulo).
- **Capas dos álbuns e livros** tiradas de dentro dos ficheiros (MP3, M4A,
  FLAC), e título/artista lidos das etiquetas.
- **Juntar e separar títulos:** juntar o mesmo filme/série que está em
  pastas diferentes, ou separar os vídeos de uma pasta que ficaram
  misturados noutra série. Tudo se desfaz nas opções do título.

## 0.21.0 — 2026-12-19

- **Continuar a ver no conteúdo local:** a app lembra onde parou em cada
  filme, episódio e aula; fila "Continuar a ver" no topo, barra de
  progresso nas capas, ✓ nos vistos, botão "Continuar" na série/curso e
  filtro Vistos / A meio / Por ver. Marcar como visto à mão (toque longo).
- **Por rever:** fila e filtro com os títulos que a app não conseguiu
  identificar bem; "Está certo" tira-os da lista.
- **Escolher no TMDB:** lista de resultados (com capa e ano) para escolher
  o título certo quando o automático errou.
- **Corrigir a pasta inteira:** tipo (filme, série, documentário, curso…)
  ou adulto para todos os títulos de uma pasta, incluindo os que entrarem
  depois. As regras ficam em "Regras de pastas".
- **Leitura em segundo plano:** os discos são lidos sozinhos a cada 30 min
  e a app avisa só do que é novo ("Conteúdo novo em FILMES: 3 filmes").
- **Ferramentas** (botão na barra do conteúdo local):
  - **Duplicados e espaço:** filmes e episódios repetidos, com a melhor
    versão a ficar e o espaço que se liberta; apagar pede confirmação.
  - **Arrumar nomes:** propõe "Título (Ano)/Título (Ano).mkv" (legendas e
    capas acompanham) e só muda o que confirmar.
  - **Legendas em falta:** lista os vídeos sem legenda na sua língua e
    procura no OpenSubtitles/SubDL, um a um ou todos de uma vez.
- **Miniaturas tiradas do próprio vídeo** quando não há capa nem TMDB (com
  o nome por cima), e nos episódios. Ficam guardadas no aparelho; nunca
  para conteúdo adulto.

## 0.20.1 — 2026-12-19

- **Vídeos locais que recomeçavam ou paravam:** avisos do leitor que não
  param o vídeo (legenda que não abre, faixa de áudio rara, capa dentro do
  MKV) já não fazem o vídeo voltar a abrir; só volta a tentar se não
  arrancar ou deixar de andar. Vale também para filmes e séries online.
- **Conteúdo local mais leve:** lê 1 min à frente do disco (em vez de 10),
  no máximo 12 legendas por vídeo (línguas preferidas primeiro), e ignora
  `.sub` sem `.idx`.
- **Registo de erros:** os erros do leitor ficam em Definições > Sobre >
  Registo de erros, para se perceber que ficheiros falham.

## 0.20.0 — 2026-12-19

- **Conteúdo local organizado como uma videoteca:** capas em mosaico (ou
  lista), filas "Adicionados recentemente", uma por tipo e uma por cada
  pasta/coleção sua (ex.: "FILMES 2024", "Underworld").
- **Novos tipos:** Cursos e vídeo-aulas (módulos como separadores, aulas
  pela ordem certa), Audiolivros (capítulos e discos CD1/CD2) e Música.
- **Documentários descobertos** pela pasta, pelo nome (BBC, National
  Geographic, Our Planet…) e, com a chave TMDB, pelo género oficial.
- **Conteúdo adulto:** reconhecido pelas pastas e nomes, fica num separador
  "Adultos" protegido pelo PIN, nunca no perfil Crianças nem no histórico.
  Qualquer título pode ser marcado/desmarcado à mão.
- **Corrigir à mão:** toque longo (ou clique direito / tecla Menu) num
  título para mudar o tipo, marcar como adulto ou ver detalhes.
- **Qualidade do vídeo:** 4K, 1080p, 720p, SD, HDR e Dolby Vision, pelo nome
  e lendo o próprio ficheiro (MP4/MKV), com selo na capa.
- **Capas:** `poster.jpg`/`folder.jpg`/`cover.jpg` ao lado do vídeo, capas e
  sinopses do TMDB (com a sua chave, nunca para títulos adultos) ou uma capa
  gerada com o título.
- **Filtros:** tipo, ano, género, qualidade, pasta, legendas (com, PT, EN),
  pesquisa e ordenar por título, ano, recentes, qualidade ou tamanho.
- **Nomes reais melhor lidos:** pastas YTS, `Série (2025) S01 (1080p)`,
  `Série Season 1`, `EP.1 [14]` (partes), especiais, trailers ignorados,
  `(1)` de cópias, maiúsculas, "‧ Musical-Infantil ‧ 1h 34m", "- Libreflix"
  e legendas com códigos de 3 letras (dan, tha, hrv, cze, may…).

## 0.19.0 — 2026-12-19

- **Conteúdo local.** Novo cartão "Conteúdo local" no ecrã inicial e no menu:
  ligue um disco, uma pen ou um cartão SD e adicione uma pasta, o disco
  inteiro ou ficheiros soltos. A app separa Filmes, Séries e Documentários,
  junta versões (1080p, 4K), temporadas e episódios, e toca ali mesmo.
- **Legendas ao lado do vídeo** (`Filme.pt.srt`, `.en.forced.srt`, pasta
  `Subs`) entram sozinhas como faixas; escolhe a da língua da app.
- **Nomes como no Jellyfin/Plex:** `Título (Ano)/`, `Season 01`, `S01E01`,
  `1x01`, `Temporada 1`; também aceita nomes de "release" desarrumados.
- **Disco desligado:** os títulos saem da lista e voltam ao ligar de novo.
- **Android:** pede "Acesso a todos os ficheiros" para ler pens e cartões SD;
  navegador de pastas com o comando da TV.

## 0.18.1 — 2026-12-19

- **Multiview sem limite.** Abre sempre 2 ou 4 canais, mesmo que a conta
  declare menos ligações. Quando passa do limite, aparece só um aviso: se
  algum quadro parar, é o fornecedor a aplicar o limite.

## 0.18.0 — 2026-12-18

- **Entrar com o telemóvel.** No ecrã "Ligue o seu provedor", o botão
  "Entrar com o telemóvel" mostra um QR: o telemóvel (na mesma rede Wi-Fi)
  abre uma página, escreve servidor, utilizador e palavra-passe, e a TV liga
  a conta sozinha. Sem escrever com o comando.
- **Registo de erros** em Definições > Sobre: os erros da app ficam neste
  aparelho, sem palavras-passe, e podem ser copiados para o suporte.

## 0.17.0 — 2026-12-18

- **Episódios com sinopse e imagem.** Cada episódio mostra a descrição e a
  imagem do fornecedor; com a chave TMDB vêm os títulos e sinopses oficiais
  na língua escolhida, sem ela a IA traduz as sinopses.
- **Android: gravar e descarregar com a app fechada.** Enquanto há uma
  gravação (a decorrer ou agendada) ou transferências, fica uma notificação
  "A gravar…" e a app continua a trabalhar mesmo depois de a fechar. Ao
  fechar a app, o vídeo que estava a ver pára.

## 0.16.0 — 2026-12-18

- **Atualização automática.** A app procura uma versão nova uma vez por dia
  (e em Definições > Sobre > Procurar atualizações), mostra o que mudou e
  instala com um toque: no Android abre o instalador do sistema, no Windows
  atualiza sozinha e volta a abrir.
- **Identificador definitivo da app Android: `cv.globaliptv.app`**, assinada
  com a chave definitiva. Esta versão instala-se como app nova: desinstale a
  antiga (`com.example.global_iptv`) depois de entrar na conta na nova.
- Cada versão fica publicada em GitHub Releases (APK e instalador).

## 0.15.0 — 2026-12-18

- App em **Português ou Inglês**. A língua escolhe-se no 1.º arranque (ou no
  instalador do Windows) e muda-se em Definições > Idioma > Língua da
  aplicação, sem reiniciar.
- Títulos, descrições e géneros de filmes e séries na língua escolhida em
  Definições > Idioma > Títulos e descrições (TMDB com a chave dos trailers;
  sem ela, a descrição é traduzida pela IA das legendas).
- Instalador do Windows pergunta a língua e passa-a à app (`language.txt`).

## 0.14.2 — 2026-12-18

- Transferências e gravações passam a ficar em `Transferências\GLOBAL IPTV -
  Vídeos` (antes `GLOBAL IPTV`, o mesmo nome da pasta do código no PC). Os
  vídeos já descarregados mudam sozinhos de pasta ao abrir a app; o resto
  da pasta antiga não é tocado.

## 0.14.1 — 2026-12-18

- Definições no telemóvel: os botões de escolha (Trailers, Filmes e séries,
  Tradução por IA) passam para baixo do texto; antes esmagavam o texto,
  uma letra por linha. Qualidade e atraso deslizam se não couberem.
- Leitor: botões "Enviar para a TV" e "Opções" na barra de cima, para
  quem usa o toque.

## 0.14.0 — 2026-12-18

- Telemóvel: o leitor abre em ecrã inteiro a sério (sem barras do sistema)
  e roda sozinho para a horizontal; ao sair volta ao normal. Também no
  multiview.
- Destaques de filmes/séries no telemóvel: "Ver" a toda a largura e
  Trailer, Informações e Seguinte em ícones; título sem cortes.
- Detalhes no telemóvel: margens mais curtas e botão principal grande.

## 0.13.0 — 2026-12-18

- Telemóvel com ecrãs novos: TV / Filmes / Séries numa barra em baixo,
  pesquisa em cima, atalhos (Categorias, Todos, Favoritos, Recentes, Guia)
  numa fila que desliza e categorias numa folha que sobe de baixo, com os
  países em cima.
- Lista de canais em cartões compactos: logótipo, nome com selo de
  qualidade, o que está a dar e estrela de favorito.
- Ecrã inicial no telemóvel: destaque sem texto cortado, "Explorar" 2 por
  linha, menu com nomes e margens mais curtas.
- Cor secundária roxa em toda a app (botões e seleções verde-água saíram).

## 0.12.1 — 2026-12-18

- Transferências arrumadas em pastas dentro de GLOBAL IPTV: `Filmes`,
  `Séries\<nome da série>\<Temporada N>` e `Gravações`. O que já estava
  descarregado é movido para o sítio certo ao abrir a app.

## 0.12.0 — 2026-12-18

- Legendas: procura exata como o VLsub do VLC. A app calcula o "hash"
  do OpenSubtitles do vídeo (início e fim do ficheiro: 2 pedidos pequenos
  ao servidor, ou o ficheiro descarregado) e mostra primeiro, com ✔
  "Sincronizada com este vídeo", as legendas feitas para essa versão.
  Em contas de 1 ligação só usa o ficheiro descarregado (não corta a
  imagem). Continua a procurar pelo nome, como antes.

## 0.11.0 — 2026-12-18

**Transferências (ver sem internet)**
- "Descarregar" nos detalhes do filme, em cada episódio, "Descarregar
  temporada" e "Descarregar série inteira".
- Menu > Transferências: filmes, séries (episódios seguidos) e gravações;
  pausar, retomar, apagar; espaço ocupado e pasta.
- Uma de cada vez; retoma de onde parou se a ligação cair; em contas de
  1 ligação espera enquanto se vê outra coisa. Com o ficheiro no
  aparelho, o leitor usa-o (sem internet) e o "Continuar a ver" mantém-se.
- Pasta: Transferências\GLOBAL IPTV no PC; pasta da app no Android.
- Conteúdo protegido (adultos/PIN) não pode ser descarregado.

**Gravar TV em direto**
- No leitor de TV: Opções > Gravar (até ao fim do programa, 30 min,
  1 h, 2 h) e "Parar a gravação".
- No guia: "Gravar até ao fim" (programa a dar) e "Agendar gravação"
  (futuro, com 1 min antes e 3 min depois de margem).
- Gravações têm prioridade sobre transferências. A app tem de estar
  aberta à hora marcada; se estava fechada, a gravação aparece como falhada.

## 0.10.1 — 2026-12-18 (correções)

- Enviar para a TV: a app dava à TV o IP da própria TV em vez do IP do PC
  (por isso o 716 continuava). Agora escolhe o IP do PC na mesma rede da TV
  (ignora VPN como Tailscale/Radmin). O pedido HEAD da Samsung é
  respondido logo, sem abrir ligação ao fornecedor. Testado na Samsung
  UN43TU700: a TV pede o vídeo ao PC e aceita o envio.

## 0.10.0 — 2026-12-18

**Continuar como estava**
- Cada filme, episódio e canal lembra a faixa de áudio, a legenda
  (interna, externa importada/descarregada/traduzida, ou desligada) e o
  atraso da legenda; ao voltar, fica tudo como estava. A posição de filmes
  e episódios já era guardada.
- Em títulos novos usa o último idioma de áudio e de legenda escolhido
  (ou legendas desligadas, se foi isso a última escolha).
- O volume fica guardado; a dica da roda do rato mostra o valor.
- Por perfil; nada fica guardado no modo anónimo. Apagar em Definições >
  Privacidade > "Continuar a ver".

## 0.9.2 — 2026-12-18 (correções)

- Enviar para a TV (DLNA): o vídeo passa pela própria app, como no
  "Transmitir" do Windows (Win+K). A TV recebe um endereço simples na rede
  de casa (`http://<IP do PC>:<porta>/m/<código>.ts`), sem
  redirecionamentos nem credenciais; a app liga-se ao fornecedor (uma só
  ligação). Corrige o erro 716 da Samsung. Na 1.ª vez o Windows pergunta
  se a app pode usar a rede: escolher "Permitir" em redes privadas.

## 0.9.1 — 2026-12-18 (correções)

- Enviar para a TV (DLNA): a app pergunta à TV que formatos aceita
  (GetProtocolInfo) e usa esse tipo; as Samsung não aceitam
  `video/mp2t` nem HLS e recusavam o envio. Também liberta a ligação
  ao servidor antes de a TV pedir o canal (contas de 1 ligação) e
  encontra TVs que anunciam um endereço de outra rede.
- Leitor (Windows): o vídeo deixa de piscar ao mexer o rato ou rolar o
  painel de opções. Causa no media_kit_video (cópia da textura sem esperar
  pela GPU a cada repintura); cópia corrigida em
  `apps/global_iptv/third_party/media_kit_video` (ver PATCHED.md). Painel de
  opções opaco e sem escurecer o vídeo.
- Leitor: o nome do canal e o "voltar" ficam por cima do vídeo e somem ao
  fim de 3 s (com o ponteiro do rato); voltam ao mexer o rato ou tocar.
  O ecrã inteiro passa a ser só vídeo.

## 0.9.0 — 2026-12-17 (beta)

**Leitor e direto**
- Zapping < 1,5 s, religação automática, fonte de reserva por canal.
- Melhor versão de cada canal (4K > FHD > HD > SD), desce sozinha com
  rede fraca; selo de qualidade na lista; HLS na variante máxima.
- Baixa latência (reserva curta, acelera até ao direto, "Ir para o
  direto"); estatísticas do vídeo com atraso, débito e imagens perdidas.
- Multiview 2/4 canais, um canal por monitor, mini-leitor (PC), PiP
  (Android), ecrã inteiro real no PC (F11/F/duplo clique).
- Enviar para a TV: DLNA (Samsung, LG…) e Chromecast/Android TV;
  espelhar o ecrã.

**Guia e navegação**
- Mini-guia, grelha EPG, "Ver de novo" (catch-up), lembretes.
- Navegação por comando em todo o lado, pesquisa única, perfis da
  família, PIN parental, favoritos/recentes/continuar a ver.

**Filmes e séries**
- Destaques, filas, detalhes, A minha lista, ações rápidas nas capas.
- Trailers dentro da app (catálogo → TMDB → YouTube), recolhido ou ecrã
  inteiro; filtros por ano e por países/línguas.
- Legendas: importar, procurar online, sincronizar e traduzir com IA.

**Fontes, desempenho e privacidade**
- Cópia local dos catálogos e atualização em segundo plano.
- "Testar a fonte", estado da conta, editar/remover fontes; credenciais
  só no armazenamento seguro.

**Distribuição**
- APK por arquitetura e instalador Windows (.exe) gerados no GitHub.

## 0.1.0

- Versão inicial (Codex): leitor M3U/Xtream genérico.
