#!/usr/bin/env bash
# Instala o Argo CD e entrega a ele o repositório. A partir daqui, tudo vem do Git.
# Pré-requisito: o repositório precisa estar público, com os placeholders já trocados
# (scripts/05-set-repo-url.sh) e commitados na branch main.
source "$(dirname "$0")/lib.sh"
need gcloud; need kubectl; need helm; need openssl

if grep -rq "__REPO_URL__" "$ROOT/argocd"; then
  echo "Ainda há __REPO_URL__ em argocd/. Rode scripts/05-set-repo-url.sh <url>, faça commit e push." >&2
  exit 1
fi
REPO_URL="$(grep -m1 'repoURL: https://' "$ROOT/argocd/root.yaml" | awk '{print $2}')"

gcloud container clusters get-credentials "$CLUSTER" --zone "$ZONE" --project "$PROJECT_ID"

echo ">> Namespaces (com os labels de Pod Security)"
kubectl apply -f "$ROOT/gitops/base/namespaces.yaml"

echo ">> Segredos: gerados agora, no cluster. Não existem no Git."
SECRETS_FILE="$ROOT/.secrets.local"
umask 077
if ! kubectl -n gitea get secret gitea-admin >/dev/null 2>&1; then
  GITEA_PASS="$(openssl rand -base64 24 | tr -d '/+=')"
  kubectl -n gitea create secret generic gitea-admin \
    --from-literal=username=gitea_admin --from-literal=password="$GITEA_PASS" \
    --from-literal=email=admin@example.invalid
  echo "gitea_admin / ${GITEA_PASS}" >> "$SECRETS_FILE"
fi
if ! kubectl -n monitoring get secret grafana-admin >/dev/null 2>&1; then
  GRAFANA_PASS="$(openssl rand -base64 24 | tr -d '/+=')"
  kubectl -n monitoring create secret generic grafana-admin \
    --from-literal=admin-user=admin --from-literal=admin-password="$GRAFANA_PASS"
  echo "grafana admin / ${GRAFANA_PASS}" >> "$SECRETS_FILE"
fi
echo "Credenciais gravadas em ${SECRETS_FILE} (ignorado pelo Git)."

echo ">> Argo CD"
helm repo add argo https://argoproj.github.io/argo-helm >/dev/null
helm repo update >/dev/null
helm upgrade --install argocd argo/argo-cd --version 10.20.12 \
  --namespace argocd --create-namespace --wait --timeout 10m

echo ">> Entregando o repositório ao Argo CD: ${REPO_URL}"
kubectl apply -f "$ROOT/argocd/root.yaml"
echo "Acompanhe: kubectl -n argocd get applications -w"
