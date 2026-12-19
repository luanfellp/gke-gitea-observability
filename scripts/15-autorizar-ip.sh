#!/usr/bin/env bash
# O Cloud Shell troca de IP a cada sessão, e a API do cluster só aceita IPs autorizados.
# Se o kubectl der timeout, rode este script para autorizar o IP atual.
# Obs.: o Terraform também gerencia essa lista; um novo `apply` volta ao valor do state.
source "$(dirname "$0")/lib.sh"
need gcloud; need curl

MY_IP="$(curl -s https://ifconfig.me)"
echo ">> Autorizando ${MY_IP}/32 na API do cluster ${CLUSTER}"
gcloud container clusters update "$CLUSTER" --zone "$ZONE" --project "$PROJECT_ID" \
  --enable-master-authorized-networks \
  --master-authorized-networks "${MY_IP}/32"
gcloud container clusters get-credentials "$CLUSTER" --zone "$ZONE" --project "$PROJECT_ID"
kubectl get nodes
