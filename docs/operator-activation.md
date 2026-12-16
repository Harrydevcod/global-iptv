# Ativação da app pelo operador (contrato com o ISPM)

A app Global IPTV é uma app do operador: só reproduz o serviço Global IPTV e só abre em dispositivos ativados com uma conta IPTV ativa no ISPM. Este documento define a API que o portal do ISPM tem de expor. A app já implementa o lado cliente (`lib/operator/`).

## Fluxo

1. O cliente pede um código de ativação na área de cliente do ISPM (ou o operador envia-o por SMS ou na fatura).
2. Na TV, a app pede o código e chama `POST /api/iptv/v1/activate`.
3. O ISPM associa o dispositivo à conta, devolve um token do dispositivo e as credenciais do middleware (API compatível com Xtream).
4. A cada arranque, e ao voltar à app depois de 1 hora, a app chama `GET /api/iptv/v1/session` para confirmar o estado da conta e receber credenciais atualizadas.
5. Conta suspensa ou cancelada: a app bloqueia o catálogo e mostra a mensagem do operador e o contacto de apoio.
6. Sem ligação ao portal: a app abre com o último estado "ativo" durante 72 horas; depois disso pede ligação.

## Configuração da app (compilação)

| Variável `--dart-define` | Uso |
| --- | --- |
| `GLOBAL_PORTAL_URL` | Endereço base do portal (HTTPS obrigatório em produção). |
| `GLOBAL_OPERATOR_NAME` | Nome mostrado na app (padrão: Global IPTV). |
| `GLOBAL_SUPPORT_CONTACT` | Contacto de apoio, se o portal não enviar outro. |
| `GLOBAL_DEV_TOOLS` | `true` mostra as ferramentas de teste (M3U e Xtream manual) e aceita portal em HTTP. Nunca em produção. |

Exemplo: `flutter run --dart-define=GLOBAL_PORTAL_URL=https://portal.exemplo.cv --dart-define=GLOBAL_SUPPORT_CONTACT="+238 ..."`

## Pedidos comuns

Todos os pedidos usam JSON, `Accept: application/json` e o cabeçalho `X-App-Version`. Os pedidos autenticados usam `Authorization: Bearer <token>`. A app não segue redirecionamentos e rejeita respostas acima de 256 KB.

Erros devolvem `{"error": "<código>", "message": "<texto para o cliente em PT>"}`. A app mostra `message` quando existe.

## POST /api/iptv/v1/activate

Pedido:

```json
{
  "code": "ABCD1234",
  "device_id": "32 caracteres hex, aleatório e estável por instalação",
  "device_name": "Android TV",
  "platform": "android",
  "app_version": "0.1.0"
}
```

O código chega normalizado: maiúsculas, sem espaços nem hífenes, 6 a 12 letras ou números.

Resposta 200/201:

```json
{
  "token": "token opaco do dispositivo",
  "account": {
    "name": "Maria Silva",
    "status": "active",
    "message": ""
  },
  "service": {
    "server": "https://tv.globaliptv.cv",
    "username": "utilizador no middleware",
    "password": "palavra-passe no middleware"
  },
  "support_contact": "+238 ..."
}
```

`account.status`: `active`, `suspended` ou `cancelled`.

Erros:

| HTTP | `error` | Significado |
| --- | --- | --- |
| 404 ou 422 | `invalid_code` | Código inexistente ou expirado. |
| 409 | `code_used` | Código já usado noutro dispositivo. |
| 409 | `device_limit` | A conta atingiu o limite de dispositivos do plano. |
| 429 | `rate_limited` | Demasiadas tentativas; aplicar limite por IP e por código. |

## GET /api/iptv/v1/session

Resposta 200: o mesmo formato de `account`, `service` e `support_contact` da ativação, sem `token`. `service` é opcional: se vier, a app substitui as credenciais guardadas (permite rodar palavras-passe no middleware sem reativar).

Resposta 401: o token foi revogado (dispositivo removido na área de cliente ou pelo operador). A app apaga a sessão e volta ao ecrã de ativação.

## POST /api/iptv/v1/deactivate

Revoga o token do dispositivo. Resposta 204 (ou 200). A app apaga a sessão local mesmo que o portal falhe.

## Regras do lado do ISPM

- Código de ativação de uso único, com validade curta (sugestão: 24 horas) e guardado como hash.
- Token do dispositivo opaco, guardado como hash, revogável por dispositivo.
- Limite de dispositivos por plano (ex.: Essencial 1, Família 3) aplicado na ativação.
- O estado `suspended` deve seguir automaticamente o estado de faturação/serviço do cliente no ISPM.
- Credenciais do middleware por cliente, nunca partilhadas entre contas.
- Registar ativações, verificações e revogações para auditoria e apoio.
- Em `/session`, não devolver `service` a contas `suspended` ou `cancelled` (a app mantém as antigas, mas bloqueia o catálogo; o middleware também deve recusar essas credenciais).
- Em `/activate`, uma conta não ativa deve responder com erro e `message` explicativa; se responder 200 sem `service`, a app mostra `account.message` e não ativa.
