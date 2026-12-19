#!/usr/bin/env bash
# Desmonta tudo para não gastar crédito. A ordem importa: primeiro os volumes (PVCs),
# depois o cluster. Discos de PVC que sobram depois do cluster continuam cobrando.
source "$(dirname "$0")/lib.sh"
need gcloud; need kubectl; need terraform

read -r -p "Destruir TUDO do projeto ${PROJECT_ID}? [digite 'destruir'] " ans
[[ "$ans" == "destruir" ]] || { echo "Cancelado."; exit 0; }

gcloud container clusters get-credentials "$CLUSTER" --zone "$ZONE" --project "$PROJECT_ID" || true
kubectl -n argocd delete application root --ignore-not-found --wait=true --timeout=300s || true
# Snapshots de volume (backup do Gitea, docs/BACKUP.md) são recursos do Google fora do cluster: apagar antes, senão sobrevivem ao destroy.
kubectl delete volumesnapshot --all -n gitea --ignore-not-found --wait=true --timeout=300s || true
for ns in gitea monitoring; do kubectl delete pvc --all -n "$ns" --ignore-not-found --wait=true --timeout=300s || true; done

cd "$ROOT/terraform"
MY_IP="$(curl -s https://ifconfig.me)"
terraform destroy -input=false \
  -var "project_id=${PROJECT_ID}" -var "region=${REGION}" -var "zone=${ZONE}" -var "cluster_name=${CLUSTER}" \
  -var "master_authorized_cidrs=[{name=\"operador\",cidr=\"${MY_IP}/32\"}]"

echo ">> Conferindo discos órfãos (devem ser zero):"
gcloud compute disks list --filter="name~pvc" --format="table(name,sizeGb,zone)"
echo ">> Conferindo snapshots órfãos (devem ser zero):"
gcloud compute snapshots list --format="table(name,diskSizeGb,storageBytes,creationTimestamp)"
echo "O bucket do state fica de propósito. Apague com: gcloud storage rm -r gs://${STATE_BUCKET}"
