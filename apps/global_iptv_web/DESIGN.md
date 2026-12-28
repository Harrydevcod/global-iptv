# Sistema visual da app de TV (Samsung Tizen / LG webOS)

Decidido 2026-12-22: azul + laranja da marca, escuro premium. Auditado com
Impeccable (`detect`: 0 achados) e Hallmark (`sloplint --scope app`).

## Modo
Operar: a pessoa está no sofá, a 3 m, com o comando. Navegação, controlos e
leitura vêm primeiro; o "mundo" da marca entra só pela letra, cor, densidade
e uma assinatura.

## Letra
- Noto Sans (400, 500, 600, 700, 800), latin, embutida no app.js para chegar às
  TVs pela atualização automática (vite.config.ts `assetsInlineLimit`).
  Escolhida por medição (0.29.2, igual à app PC/Android 0.29.0): minúsculas
  altas, I/l/1, 0/O e rn/m distintos, números de largura fixa (todo o corpo
  usa `tabular-nums`). Relatório: https://claude.ai/artifact/9H6thjLajFysGZdvYaPvvU
- Títulos de destaque: 36 px, 800, tracking -0,5 px. Secções: 22 px, 700.
  Corpo: 15–17 px. Dados (horas, notas, contagens): `.tabular`.
- Nada em maiúsculas espaçadas, nada de rótulo por cima do título.

## Cor
Todas as cores são variáveis `--c-*` no topo de `src/index.css`; o Tailwind
(`tailwind.config.js`) e os estilos inline usam só `var(--c-…)`.
- Fundo `--c-bg` #141d2e (azul-ardósia, mais claro desde a 0.19.0), superfícies `--c-surface` #1e2a42 / foco #2a3a58.
- Azul `--c-primary` #89bcf5: texto, ícones, contornos e seleção; `--c-primary-fill` #5aa1f2: preenchimentos (botão cheio, barras de progresso).
- Laranja `--c-accent` #f59942: só ação com foco, progresso, notas, IPTV.
- Texto `--c-ink` #e8edf5, `--c-muted` #a3b1c6, `--c-dim` #aebacb (texto secundário).
- Sem gradientes decorativos. Só véus escuros por cima de imagens (legibilidade).

## Assinatura
O foco acende a laranja: contorno branco de 3 px + luz laranja por baixo
(`0 12px 28px -8px`), e o botão principal muda de azul para laranja quando
tem o foco.

## Regras
- Canais sem logótipo: iniciais (`monogram`) num tom escuro fixo por canal.
- Ajuda de teclas: `ui/KeyHints.tsx` com teclas desenhadas.
- Botões: principal azul cheio; secundário neutro (texto claro, borda discreta).
- Listas longas de opções têm índice lateral (Definições).
- Início mostra conteúdo real (canais do país, novidades), não grelhas de cartões iguais; atalhos secundários numa linha de botões.
- Títulos de fila acendem a branco com o foco; letra mínima 13 px de desenho (≈20 px na TV).
- Dados lado a lado com espaço (`ui/Meta.tsx`), nunca "a · b · c". Estrela
  desenhada (ícone), nunca o carácter ★.
- Sem barra colorida num lado de caixas arredondadas; seleção = fundo tingido.
- Capas sem imagem: superfície lisa + inicial discreta.
- Chromium 68: sem `gap` em flex, sem `inset-*`, sem `color-mix`.

## Exceções registadas ao Hallmark (não se aplicam a TV)
- `overflow: hidden` em html/body: o palco é fixo 1280x720 ampliado.
- `:focus-visible`: o foco é da navegação espacial (Norigin), não do browser.
- Travessão em intervalos de horas (18:30–19:00) é a tipografia correta.

## Menus laterais: nada transborda (pedido do utilizador, 2026-12-28)

- Todo o texto de um menu lateral (lista de categorias, Definições, Opções do leitor, lista rápida do OK duplo) cabe na sua coluna: nome com `ellipsis`/`truncate` + `min-w-0`, contadores e ícones à direita com `flex-none`.
- O item em foco mostra o nome completo em até 2 linhas (`line-clamp-2`); descrições de opções usam 2 linhas, não reticências.
- Painéis por cima do vídeo: o conteúdo acaba onde o fundo ainda é sólido; o esbatido fica para lá do conteúdo, nunca por baixo de texto, números ou do contorno de foco.
- Contentores com scroll deixam espaço ao contorno de foco (3 px) dos dois lados.
