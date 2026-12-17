# Histórico de versões — GLOBAL IPTV

Regra: a versão está em `apps/global_iptv/pubspec.yaml` (e no
`defaultValue` de `appVersion` em `lib/tv/settings_screen.dart`).
O n.º da compilação é o do GitHub Actions e sobe sozinho a cada envio.

- **1.0.0** quando: testada em box/TV Android real, chave de assinatura
  definitiva e `applicationId` final.
- Subir o **meio** (0.10, 0.11…) a cada conjunto de funcionalidades;
  o **último** (0.9.1…) só para correções.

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
