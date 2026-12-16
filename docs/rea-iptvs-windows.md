# Análise REA: IPTVS para Windows

Data: 15 de dezembro de 2026. Alvo: [IPTVS v0.1.84](https://github.com/GCHOfficial/iptvs/releases/tag/v0.1.84), arquivo portátil Windows x64 disponibilizado pelo projeto. Esta referência é de código aberto; conclusões sobre este produto não se aplicam automaticamente a outros players.

## Proveniência e execução

- O ZIP foi descarregado da release do projeto; o SHA-256 calculado `4226ec61f4d93b839fe2528feb0201ac6430acf7d8813366cdd55405dad43722` corresponde ao digest disponibilizado pela API da release. Essa comparação não é verificação de assinatura independente.
- O pacote foi extraído em `.reversa/rea-iptvs/app`. Trata-se de uma distribuição portátil, sem instalação convencional no Windows. O executável não tem assinatura Authenticode.
- O processo foi iniciado e respondeu ao Windows, mas não foi realizada uma inspeção da interface nem reprodução de conteúdo.

## Evidência REA

- `open_binary` reconheceu o ZIP e `inspect_artifact` inventariou 42 artefactos e 43 ocorrências na árvore, com cobertura completa dentro dessa etapa. Evidência: `ev_4cfab0472351bc899046817c216b3ce1250330ab2c1e6a317b348a5cfd240c21`.
- O pacote inclui `flutter_windows.dll`, recursos `flutter_assets`, `libmpv-2.dll`, plugins `media_kit`, `sqlite3.dll` e `flutter_secure_storage_windows_plugin.dll`. São observações sobre ficheiros distribuídos, não prova de que cada capacidade seja usada em todos os fluxos ou com determinada configuração.
- O REA reconheceu `iptvs.exe` como PE x86-64, SHA-256 `bfe09db1e630e3cb157b4bd73744d09c9f3c656149a84e9f81286ee6e223d17f`. A inspeção isolada do executável (`ev_f33e20a7b785fd8630337a3b4c9f62f293b03125fe0b56b8aa21e2f5937670b5`) não estabeleceu comportamento interno; recomenda análise específica do formato.

## Implicações e próximos testes

O pacote fornece uma referência concreta para investigar uma combinação de interface Flutter, motor mpv, persistência SQLite e armazenamento seguro. A presença desses componentes não demonstra qualidade, desempenho, cobertura de protocolos ou segurança, nem justifica adotá-los sem protótipo comparativo.

Próximos passos: examinar o código público da versão correspondente e a respetiva licença; executar cenários controlados de configuração, navegação, catálogo e reprodução com conteúdos de demonstração; medir utilização de memória e responsividade; verificar tratamento de segredos e paridade entre Windows e Android TV. Testar separadamente XMLTV, erros de rede e capacidades de reprodução reais.

## Aprofundamento e tentativa de teste interativo

- O REA inspecionou o executável para metadados .NET e observou que não existe diretório CLI; classificou-o como não gerido (`ev_5e5f3e1c164ea117e3a1465ae6ac1663def59c9374d77030711b99622d7571ba`). Isto não identifica toda a lógica da aplicação nem prova como foi compilada.
- A análise nativa mais profunda do REA ficou indisponível: Ghidra não está configurado e o diagnóstico encontrou Java 8, enquanto o fornecedor exige JDK 21 ou superior; Hopper não suporta este Windows e IDA não está configurado.
- No [código público da tag v0.1.84](https://github.com/GCHOfficial/iptvs/tree/v0.1.84), o `pubspec.yaml` declara Flutter, media_kit, SQLite, armazenamento seguro e Supabase. A árvore contém adaptadores separados para M3U, Xtream e Stalker, módulos de EPG e componentes de reprodução Android para ExoPlayer e mpv. Isto é evidência de organização do código da tag, não verificação de funcionamento da release.
- A tentativa de abrir a aplicação para interação foi rejeitada pelo controlo automático de Computer Use. Não foram observados ecrãs, reprodução, áudio, navegação ou desempenho; esses testes continuam pendentes.

## Nova tentativa e configuração do REA

- O controlo de Computer Use voltou a recusar a abertura interativa; os testes de interface e reprodução continuam por executar.
- Foram extraídos isoladamente o Temurin JDK 21.0.13.1 e o Ghidra 12.1.4 em `.reversa/rea-tools`. Os SHA-256 dos dois ZIPs coincidiram com os publicados nas respetivas releases. O Java global não foi alterado.
- A configuração do servidor REA em `~/.codex/config.toml` recebeu `JAVA_HOME` e `GHIDRA_INSTALL_DIR` para essas cópias. Uma nova sessão ou reinício do servidor é necessário para carregar as variáveis no plugin já em execução.
- Um teste separado do CLI REA com as mesmas variáveis concluiu a análise nativa do executável com Ghidra 12.1.4. A visão geral (`ev_d83d3be8c3ced1134f21830287e5cc7bd60dcd2bbfbbd066631bd05b919bf363`) identificou 726 procedimentos, 479 strings definidas e 8 segmentos. Estes números descrevem a análise do executável, não a arquitetura completa do código Flutter nem a execução de recursos.
