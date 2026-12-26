#!/bin/bash
# Junta as Releases de todos os apps do loja/apps.json em um arquivo só, no ramo
# "versoes". O launcher lê esse arquivo, que não tem o limite de 60 consultas por
# hora da API do GitHub. Roda no Actions (.github/workflows/versoes.yml).
set -euo pipefail
eu=rafavini03-rgb/addes-launcher
url="https://raw.githubusercontent.com/$eu/versoes/versoes.json"
apps="$(gh api "repos/$eu/contents/loja/apps.json?ref=main" -H 'Accept: application/vnd.github.raw')"
antes="$(curl -fsSL "$url" 2>/dev/null || echo '{"repos":{}}')"
tudo='{}'
for r in $eu $(jq -r '.apps[].repositorio // empty' <<<"$apps" | grep -E '^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$' | sort -u); do
  if lista="$(gh api "repos/$r/releases?per_page=100")"; then
    lista="$(jq -c '[.[] | select(.draft|not) | {name,tag_name,draft,prerelease,assets:[.assets[]|{name,state,size,digest,updated_at,browser_download_url}]}]' <<<"$lista")"
  else
    echo "::warning::Não consegui ler $r; fica o que já se sabia"
    lista="$(jq -c --arg r "$r" '.repos[$r] // empty' <<<"$antes")"
  fi
  [ -z "$lista" ] || tudo="$(jq -c --arg r "$r" --slurpfile l <(echo "$lista") '.[$r]=$l[0]' <<<"$tudo")"
done
jq -c '{repos:.}' <<<"$tudo" > "$1"
jq -r '.repos | to_entries[] | "\(.key): \(.value|length) versões, última \(.value[0].name)"' "$1"
