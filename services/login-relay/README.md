# Intermediário "Entrar com o telemóvel"

Cloudflare Worker + Durable Object (plano grátis). Usado pela app Samsung/LG
(apps/global_iptv_web) para receber a conta Xtream escrita no telemóvel.

- A TV gera uma chave AES-256 que só vai no QR, depois de `#`. Este serviço
  nunca a vê: guarda só texto cifrado, entrega-o uma vez à TV que tem o
  `token` e apaga tudo ao fim de 10 minutos.
- Página do telemóvel: `GET /l` (src/page.ts). API: `POST /api/pair`,
  `PUT /api/pair/:id`, `GET /api/pair/:id` (cabeçalho `x-token`),
  `GET /api/pair/:id/status`. Máximo 30 códigos por IP a cada 10 minutos.

## Publicar (uma vez)

1. Criar conta grátis em https://dash.cloudflare.com/sign-up.
2. My Profile > API Tokens > Create Token > modelo **Edit Cloudflare Workers**.
3. No GitHub (Settings > Secrets and variables > Actions):
   - segredos `CLOUDFLARE_API_TOKEN` e `CLOUDFLARE_ACCOUNT_ID` (o Account ID
     aparece na página inicial do painel, à direita);
   - correr o workflow **Intermediário do login (Cloudflare)** (Actions > Run workflow);
   - copiar o endereço que aparece no fim (`https://global-iptv-login.<conta>.workers.dev`)
     para a variável `GLOBAL_LOGIN_RELAY`.
4. A próxima compilação da app Samsung já mostra o botão "Entrar com o telemóvel".

## Testar no PC

```
npm i && npx wrangler dev --port 8787
# noutra janela, em apps/global_iptv_web:
VITE_LOGIN_RELAY=http://127.0.0.1:8787 npx vite
```
