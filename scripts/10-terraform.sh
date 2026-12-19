#!/usr/bin/env bash
# Cria rede, Cloud NAT, cluster GKE e node pool. Mostra o plano antes de aplicar.
source "$(dirname "$0")/lib.sh"
need terraform; need curl

MY_IP="$(curl -s https://ifconfig.me)"
echo ">> IP autorizado na API do cluster: ${MY_IP}/32"

cd "$ROOT/terraform"
terraform init -input=false -backend-config="bucket=${STATE_BUCKET}"
terraform plan -input=false -out=tfplan \
  -var "project_id=${PROJECT_ID}" -var "region=${REGION}" -var "zone=${ZONE}" \
  -var "cluster_name=${CLUSTER}" \
  -var "master_authorized_cidrs=[{name=\"operador\",cidr=\"${MY_IP}/32\"}]"

read -r -p "Aplicar este plano? [s/N] " ans
[[ "$ans" == "s" ]] || { echo "Cancelado."; exit 0; }
terraform apply -input=false tfplan
terraform output
