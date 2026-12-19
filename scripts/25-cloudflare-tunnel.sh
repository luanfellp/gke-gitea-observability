#!/usr/bin/env bash
# Opcional: publica o Grafana por Cloudflare Tunnel + Access. Pré-requisitos (no painel Cloudflare):
#   1. Zero Trust > Networks > Tunnels > criar túnel e copiar o token.
#   2. No túnel, Public hostname: <seu host> -> http://kube-prometheus-stack-grafana.monitoring.svc.cluster.local:80
#   3. Zero Trust > Access > Applications: app self-hosted para o mesmo host, com política que permita só os e-mails desejados.
# O token é lido sem eco e vai direto para um Secret no cluster. Não é gravado em arquivo nem no Git.
source "$(dirname "$0")/lib.sh"
need kubectl
gcloud container clusters get-credentials "$CLUSTER" --zone "$ZONE" --project "$PROJECT_ID"

if kubectl -n monitoring get secret cloudflared-token >/dev/null 2>&1; then
  echo ">> Secret cloudflared-token já existe; para trocar, apague-o antes."
else
  read -r -s -p "Cole o token do túnel (não aparece na tela): " CF_TOKEN; echo
  [ -n "$CF_TOKEN" ] || { echo "Token vazio." >&2; exit 1; }
  kubectl -n monitoring create secret generic cloudflared-token --from-literal=token="$CF_TOKEN"
  unset CF_TOKEN
fi

echo ">> Entregando o túnel ao Argo CD"
kubectl apply -f "$ROOT/argocd/optional/cloudflare-tunnel.yaml"
echo "Acompanhe: kubectl -n monitoring get pods -l app.kubernetes.io/name=cloudflared"
