# Instalar a Global IPTV numa TV Samsung (modo de programador)

A app Samsung não vai para a loja. Instala-se a partir do PC, com o Tizen Studio, em cada TV.
Testado para: Samsung UN43TU700 (2020, Tizen 5.5). Tempo da 1.ª vez: cerca de 45 minutos. TVs seguintes: cerca de 5 minutos cada.

## 1. Preparar o PC (só uma vez)

1. Descarregar o **Tizen Studio** (instalador com IDE) em
   <https://developer.samsung.com/smarttv/develop/getting-started/setting-up-sdk/installing-tv-sdk.html>.
2. Instalar em `C:\tizen-studio` (precisa de ~5 GB livres; no D: o instalador encheu o disco). Pede o Java só se faltar.
   Abrir o Package Manager com Windows + R > `C:\tizen-studio\package-manager\package-manager.exe` (como administrador).
   Se os downloads derem erro 403, em `C:\tizen-studio\.info\repository.info` pôr `Repository: http://download.tizen.org/sdk/tizenstudio` e, numa linha separada, `Distribution: official`.
3. Abrir o **Package Manager** (abre no fim da instalação):
   - separador **Main SDK**: instalar **Tizen SDK tools**;
   - separador **Extension SDK**: instalar **TV Extensions** (a versão mais recente) e **Samsung Certificate Extension**.

## 2. Ligar o modo de programador na TV (uma vez por TV)

1. Ver o IP do PC: no PowerShell, `ipconfig` → "Endereço IPv4" (ex.: 192.168.1.20).
2. Na TV, abrir **Apps**. Com o comando, carregar **1 2 3 4 5** seguidos.
3. Pôr **Developer mode = On** e em **Host PC IP** escrever o IP do PC. Confirmar.
4. Desligar a TV da corrente durante 10 segundos e voltar a ligar.
5. Ver o IP da TV: **Definições > Geral > Rede > Estado da rede > Definições de IP** (ex.: 192.168.1.50).

## 3. Criar o certificado Samsung (uma vez; acrescentar cada TV nova)

1. No Tizen Studio: **Tools > Device Manager > Remote Device Manager > +**, escrever o IP da TV e ligar.
   A TV aparece na lista. (Em alternativa, no PowerShell: `C:\tizen-studio\tools\sdb.exe connect 192.168.1.50`.)
2. **Tools > Certificate Manager > +** (novo perfil) e escolher **Samsung**, tipo **TV**.
3. Nome do perfil: `GlobalIPTV`.
4. **Author certificate**: criar novo; entrar com a conta Samsung quando pedir.
5. **Distributor certificate**: privilégio **Public**. Na lista de DUID deve aparecer o DUID da TV ligada
   (aparece sozinho se a TV estiver ligada no passo 1). Para TVs novas, voltar aqui e juntar o DUID.
6. Concluir. O perfil `GlobalIPTV` fica ativo.

## 4. Descarregar a app

1. Abrir <https://github.com/Harrydevcod/global-iptv/actions/workflows/tv-samsung.yml>.
2. Abrir a execução mais recente (verde) e descarregar **GlobalIPTV-tizen** em "Artifacts".
3. Descompactar duas vezes (o GitHub junta um zip por fora). Fica uma pasta com `tizen\` e `instalar-samsung.ps1`.

## 5. Instalar na TV

No PowerShell, dentro dessa pasta:

```powershell
powershell -ExecutionPolicy Bypass -File .\instalar-samsung.ps1 -TvIp 192.168.1.50 -Perfil GlobalIPTV
```

O script liga à TV, assina com o certificado, instala e abre a app. A app fica na lista de apps da TV.
O script procura o Tizen Studio em `C:\tizen-studio` e `D:\tizen-studio` (usa o que tem o Certificate Manager). Noutro sítio, acrescentar `-TizenHome "X:\caminho\tizen-studio"`.
O pacote é renomeado para `GlobalIPTV.wgt` (com espaço no nome a TV recusava) e, se o `tizen install` falhar, o script tenta o instalador da própria TV (`vd_appinstall`).

## 5b. Atualizações automáticas (sem o PC)

Depois de instalada uma vez pelo PC, a app atualiza-se sozinha:

- Cada push no ramo da app da TV (`claude/project-thread-9b0nwv`, ou o da variável de repositório `TV_UPDATE_BRANCH`) gera o `app.js`, assina-o e publica-o no ramo `tv-updates`.
- A app, 20 s depois de abrir e a cada 6 horas, lê `tizen/manifest.json` desse ramo. Se houver número de versão maior, descarrega, **confirma a assinatura** com a chave pública do pacote (`platform/update-key.pub`) e guarda.
- A versão nova entra **na próxima vez que a app abrir** (ou já, em Definições > Sobre > Atualizações > "Abrir já a versão nova").
- Se a versão nova não chegar ao 1.º ecrã duas vezes seguidas, a app volta sozinha à versão do pacote e não a usa mais.
- Código alterado por terceiros é recusado (assinatura Ed25519). A chave privada só existe no segredo `TV_UPDATE_KEY` do GitHub.

Continua a ser preciso instalar pelo PC quando muda o próprio pacote: `config.xml` (permissões, nome, ícone), o carregador (`src/updater/loader.ts`), imagens ou letras novas, ou quando Definições diz "Há uma versão que tem de ser instalada pelo PC".

## 5c. Versões beta e estável (TVs de clientes)

- **Beta** (`tv-updates/tizen/manifest.json`): cada push do ramo da app. Para a TV de testes.
- **Estável** (`tv-updates/tizen/stable/manifest.json`): só versões aprovadas. É o canal por defeito dos pacotes instalados (clientes).
- Aprovar uma versão para os clientes: criar a tag `tv-estavel-<versão>` no commit aprovado (ex. `git tag tv-estavel-0.29.0 <commit> && git push origin tv-estavel-0.29.0`). O CI assina e publica só no canal estável.
- Na TV: Definições > Sobre > Canal de atualizações (Estável / Beta). Pacote para a TV de testes já em beta: `TV_CHANNEL=beta npm run package`.
- O canal e a espera pelo comando parado vivem no carregador (loader.js): TVs instaladas antes da 0.29.0 só os ganham com nova instalação pelo PC; até lá continuam a receber o beta.
- As contas e palavras-passe ficam cifradas na TV (AES-GCM, chave do DUID + sal local) desde a 0.29.0.

## 6. O que testar e enviar

Na app: entrar com a conta Xtream, abrir uma categoria e um canal, trocar de canal com **CH+/CH−** (ou cima/baixo).
Em baixo aparece o **zapping** (tempo até à 1.ª imagem), a média, o melhor e o pior.

Enviar, por favor:

| Teste | Como | Resultado |
| --- | --- | --- |
| Canais TS (AVPlay) | Opções: formato MPEG-TS, motor Automático. Trocar 10 vezes | média / pior em ms |
| Canais HLS (AVPlay) | Opções: formato HLS. Trocar 10 vezes | média / pior em ms |
| Motor HTML5 | Opções: motor HTML5, TS e depois HLS | abre? média em ms |
| Canais que não abrem | Anotar nome e a mensagem de erro | |
| 1 hora seguida num canal | Ver se trava, perde som ou a TV fica lenta | |
| Teclas | Voltar, OK, números, CH± | o que não funcionou |

Fotografia do ecrã **Opções e teste** (mostra modelo e firmware da TV).

## Problemas comuns

- **"A TV não respondeu"**: o IP do PC no modo de programador tem de ser o do PC atual; reiniciar a TV depois de mudar.
- **Erro de assinatura / "certificate"**: o DUID desta TV não está no perfil. Repetir o passo 3.5.
- **A app desaparece passados dias**: não deve acontecer com certificado Samsung; se acontecer, reinstalar com o passo 5.
- **A TV não instala ("install failed")**: desinstalar a versão anterior na TV (Apps > Global IPTV > Eliminar) e repetir.
