# Matriz de suporte

Legenda: ✅ testado em dispositivo real · 🧪 só testes automáticos · ⏳ por testar · ❌ não suportado

| Função | Windows | Android TV | Android telemóvel |
|---|---|---|---|
| Login Xtream, várias fontes, editar/remover | ✅ | ⏳ | ⏳ |
| Catálogo com cópia local e atualização em 2.º plano | ✅ | ⏳ | ⏳ |
| TV em direto: zapping < 1,5 s | ✅ (1,0–1,3 s) | ⏳ | ⏳ |
| Religação automática (direto/VOD) | ✅ | ⏳ | ⏳ |
| Guia em grelha, catch-up, lembretes | ✅ | ⏳ | ⏳ |
| Filmes/séries, continuar a ver | ✅ | ⏳ | ⏳ |
| Navegação só com comando/teclado | 🧪 | ⏳ | — |
| Botão de pesquisa do comando | 🧪 | ⏳ | — |
| Legendas (importar, procurar, traduzir) | ✅ | ⏳ | ⏳ |
| Multiview 2/4 | ✅ | ⏳ | ⏳ |
| Um canal por monitor | ✅ | ❌ | ❌ |
| Mini-leitor (PC) / PiP (Android) | ✅ | ⏳ | ⏳ |
| Descodificação por hardware | ✅ (d3d11va) | ⏳ | ⏳ |

## Como testar numa box/TV Android

1. Descarregar o APK `app-armeabi-v7a-release.apk` (a maioria das boxes) ou `app-arm64-v8a-release.apk` do último run "APK Android" em GitHub Actions.
2. Instalar (pen USB + gestor de ficheiros, ou `adb install`). Ativar "fontes desconhecidas" se pedido.
3. Percorrer com o comando: ligar a conta, TV em direto, mudar 10 canais (anotar 1.ª imagem em Opções > Estatísticas do vídeo), abrir um filme e um episódio, guia, pesquisa (botão do comando), Definições > Testar a fonte (copiar relatório).
4. Anotar: modelo da box, versão Android, descodificação, imagens perdidas/minuto, tempos de zapping, qualquer ecrã onde o foco se perca.

Samsung (Tizen) e LG (webOS): plano guardado, app web separada; não começa sem decisão.