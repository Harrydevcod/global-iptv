#!/usr/bin/env bash
# Publica os ficheiros de uma versão no GitHub Releases (tag v<versão>).
# A app procura atualizações em releases/latest e descarrega daqui.
# Uso: publish-release.sh <versão> <ficheiro>...
set -euo pipefail
version="$1"; shift
tag="v$version"
notes="$(mktemp)"
# Notas = a secção desta versão no CHANGELOG.md (a app mostra-as).
awk -v v="$version" '
  $0 ~ "^## " v "( |$)" {on=1; next}
  on && /^## / {exit}
  on {print}
' "$GITHUB_WORKSPACE/CHANGELOG.md" > "$notes"
[ -s "$notes" ] || echo "GLOBAL IPTV $version" > "$notes"

# Os dois workflows (APK e Windows) correm ao mesmo tempo: quem chegar
# primeiro cria a release; o outro só acrescenta os ficheiros.
if ! gh release view "$tag" >/dev/null 2>&1; then
  gh release create "$tag" --target "$GITHUB_SHA" --title "GLOBAL IPTV $version" \
    --notes-file "$notes" --latest || true
fi
gh release edit "$tag" --notes-file "$notes" >/dev/null || true
for i in 1 2 3 4; do
  if gh release upload "$tag" "$@" --clobber; then exit 0; fi
  sleep $((i * 10))
done
exit 1
