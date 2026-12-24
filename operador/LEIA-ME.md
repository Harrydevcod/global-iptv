# Configuração do operador (GLOBAL IPTV, app PC/Android)

A app lê `operador/config.json` deste ramo ao abrir (com cópia guardada
para quando não há internet). Para mudar, edite o ficheiro no GitHub e
guarde: os aparelhos recebem na próxima abertura da app.

Só aceita texto. Nunca ponha aqui servidores, contas, palavras-passe ou
dados pessoais de clientes: este repositório é público.

## Campos

- `minVersion`: abaixo desta versão a app pede para atualizar
  (ex.: `"0.34.0"`). `"0.0.0"` desliga.
- `support`: contacto mostrado em Definições > Sobre (ex.: "Suporte:
  WhatsApp da empresa"). Vazio esconde.
- `messages`: lista de mensagens. Cada uma aparece uma vez por aparelho,
  no ecrã inicial, nunca por cima de um vídeo.

```json
{
  "id": "manutencao-2026-12-28",
  "title": "Manutenção no sábado",
  "body": "O serviço pode falhar entre as 2h e as 4h.",
  "level": "warning",
  "from": "2026-12-27T00:00:00Z",
  "until": "2026-12-29T00:00:00Z",
  "platforms": ["android", "windows"]
}
```

- `id`: único; mudar o id volta a mostrar a mensagem.
- `level`: `"warning"` (laranja) ou omitir (informação).
- `from` / `until`: opcionais, em UTC.
- `platforms`: opcional (`android`, `windows`, `tizen` para a TV Samsung; a TV também aceita `samsung`, `tv`, `webos` e `lg`); vazio = todas.
