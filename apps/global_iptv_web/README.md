# Global IPTV para Smart TV (Samsung Tizen; LG webOS depois)

App web de TV em React 18 + Vite + TypeScript + Tailwind. Protótipo P0: entrar com conta Xtream,
categorias e canais em direto, leitor com troca de canal e medição do zapping.

- Plano: <https://claude.ai/artifact/ETMAFMHJErsz1uqzERnX87>
- Instalar numa TV Samsung: [docs/tv-samsung.md](../../docs/tv-samsung.md)

## Comandos

```bash
npm ci
npm test                 # testes do cliente Xtream
npm run dev              # no PC, http://localhost:5173 (setas = comando, Esc/Backspace = Voltar, PageUp/PageDown = CH±)
npm run build            # dist/
npm run package          # build/tizen + build/GlobalIPTV-tizen-<versão>.zip
node tools/mock-xtream.mjs 8089 video.ts   # servidor Xtream falso (teste/teste)
```

Servidor pré-preenchido no ecrã de entrada: `VITE_DEFAULT_SERVER` (ficheiro `.env`, ver `.env.example`;
no GitHub Actions é a variável do repositório `GLOBAL_DEFAULT_SERVER`).

## Estrutura

| Pasta | O quê |
| --- | --- |
| `src/core` | Cliente Xtream (porte de `apps/global_iptv/lib/core/xtream.dart`) e dados guardados |
| `src/player` | Leitor comum: AVPlay (Samsung) e HTML5 (hls.js / mpegts.js) |
| `src/platform` | Deteção Tizen/webOS/PC, teclas do comando, sair da app |
| `src/screens` | Entrar, lista de canais, leitor, opções |
| `platform/tizen` | `config.xml` e ícone da app Samsung |
| `tools` | Script de instalação na TV (Windows) e servidor Xtream falso |

## Regras para as TVs de 2020 (Chromium 68)

- Não usar `gap` em flex (usar `space-x-*` / `space-y-*`), classes `inset-*` nem `aspect-*`.
- O build sai num só `app.js` clássico (sem `type="module"`), porque a TV abre a app por `file://`.
- Funções em falta vêm de `src/polyfills.ts` (core-js).
- No leitor AVPlay o vídeo fica por baixo da página: o `body` fica transparente enquanto toca (classe `playing`).
