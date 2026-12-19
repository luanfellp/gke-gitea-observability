#!/usr/bin/env bash
# Valida o que dá para validar sem cluster: sintaxe do Terraform e renderização dos charts.
# Rode antes de subir (Cloud Shell já tem terraform e helm).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"

echo ">> terraform fmt/validate"
( cd "$ROOT/terraform" && terraform fmt -check -recursive && terraform init -backend=false -input=false >/dev/null && terraform validate )

echo ">> helm template de cada chart com os values do repositório"
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts >/dev/null
helm repo add grafana https://grafana.github.io/helm-charts >/dev/null
helm repo add gitea-charts https://dl.gitea.com/charts/ >/dev/null
helm repo update >/dev/null
helm template k prometheus-community/kube-prometheus-stack --version 96.2.2 -f "$ROOT/gitops/values/kube-prometheus-stack.yaml" >/dev/null && echo "  ok kube-prometheus-stack"
helm template b prometheus-community/prometheus-blackbox-exporter --version 12.1.1 -f "$ROOT/gitops/values/blackbox.yaml" >/dev/null && echo "  ok blackbox"
helm template l grafana/loki --version 7.7.0 -f "$ROOT/gitops/values/loki.yaml" >/dev/null && echo "  ok loki"
helm template a grafana/alloy --version 1.17.0 -f "$ROOT/gitops/values/alloy.yaml" >/dev/null && echo "  ok alloy"
helm template g gitea-charts/gitea --version 12.7.0 -f "$ROOT/gitops/values/gitea.yaml" >/dev/null && echo "  ok gitea"

echo ">> yaml dos manifestos próprios"
for f in "$ROOT"/gitops/base/*.yaml "$ROOT"/gitops/observability/*.yaml "$ROOT"/argocd/*.yaml "$ROOT"/argocd/apps/*.yaml; do
  python3 -c "import sys,yaml; list(yaml.safe_load_all(open(sys.argv[1])))" "$f" && echo "  ok $(basename "$f")"
done
echo "Tudo certo."
