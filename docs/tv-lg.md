# App Global IPTV na TV LG (webOS)

A app da LG é a mesma da Samsung (`apps/global_iptv_web`): o código deteta a
plataforma ao arrancar. Não vai para a LG Content Store; instala-se em modo
de programador. Alvo: webOS 5 ou mais recente (TVs LG de 2020 em diante).

## O que muda em relação à Samsung

| | Samsung | LG |
|---|---|---|
| Leitor | AVPlay em ecrã inteiro, HTML5 na pré-visualização | HTML5 sempre (hls.js / mpegts.js / HLS nativo) |
| Pen USB (legendas) | Sim | Não (a LG não dá acesso a ficheiros a apps web) |
| Cifra das credenciais | DUID da TV + sal | Só o sal guardado na TV |
| Atualizações automáticas | Sim | Sim, as mesmas (mesmo app.js, mesma assinatura) |
| Tecla Exit | Fecha a app | Fecha a app |

## Instalar (uma vez)

1. Na TV: crie uma conta em https://webostv.developer.lge.com e, na TV, instale a
   app **Developer Mode** (LG Content Store). Entre com a conta, ligue
   **Dev Mode Status** e depois **Key Server**. A TV reinicia.
2. No PC: descarregue o artifact **GlobalIPTV-webos** da última execução de
   *App Samsung Tizen* em Actions e descompacte.
3. PowerShell nessa pasta:
   `.\instalar-lg.ps1 -TvIp <IP da TV> -Frase <Passphrase da app Developer Mode>`
   (o script instala a CLI da LG com `npm i -g @webos-tools/cli` se faltar; precisa do Node.js).

Depois disso as versões novas chegam sozinhas pela atualização automática.

## Atenção

- TVs recentes (testado na 55UA73006LA, webOS 25) têm um servidor SSH antigo que só
  aceita ssh-rsa: o `ares-install` falha com "All configured authentication methods
  failed". O `instalar-lg.ps1` passa então a enviar o .ipk com o ssh/scp do Windows
  (ssh-rsa ligado) e instala pelo serviço da TV (`appInstallService/dev/install`);
  pede a passphrase da chave (a que a app Developer Mode mostra, em maiúsculas).

- O modo de programador da LG expira ao fim de 50 horas sem renovar: abra a app
  Developer Mode e carregue em **Extend**. Se expirar, a app é apagada e tem de
  voltar a instalar (o script faz tudo).
