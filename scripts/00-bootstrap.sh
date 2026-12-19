#!/usr/bin/env bash
# Prepara o que o Terraform não pode criar sozinho: o bucket que guarda o próprio state.
# Rode uma vez. Seguro de repetir.
source "$(dirname "$0")/lib.sh"
need gcloud

gcloud config set project "$PROJECT_ID" >/dev/null

echo ">> Habilitando API de serviços e storage"
gcloud services enable serviceusage.googleapis.com storage.googleapis.com

if gcloud storage buckets describe "gs://${STATE_BUCKET}" >/dev/null 2>&1; then
  echo ">> Bucket de state já existe: gs://${STATE_BUCKET}"
else
  echo ">> Criando bucket de state: gs://${STATE_BUCKET}"
  gcloud storage buckets create "gs://${STATE_BUCKET}" \
    --location="$REGION" \
    --uniform-bucket-level-access \
    --public-access-prevention
  gcloud storage buckets update "gs://${STATE_BUCKET}" --versioning
fi
echo "OK. Próximo passo: scripts/10-terraform.sh"
