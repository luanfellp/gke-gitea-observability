#!/usr/bin/env bash
# Troca o placeholder pela URL pública do repositório. Depois: git add, commit e push.
set -euo pipefail
URL="${1:?Uso: scripts/05-set-repo-url.sh https://github.com/USUARIO/REPO.git}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
grep -rl "__REPO_URL__" "$ROOT/argocd" | xargs sed -i "s|__REPO_URL__|${URL}|g"
echo "Trocado em: $(grep -rl "${URL}" "$ROOT/argocd" | wc -l) arquivo(s). Agora faça commit e push."
