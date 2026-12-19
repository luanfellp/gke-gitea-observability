#!/usr/bin/env bash
# Opcional: cria o Secret com o webhook do Discord que o Alertmanager usa para notificar.
# Pré-requisito: no Discord, Configurações do canal > Integrações > Webhooks > Novo webhook > Copiar URL.
# A URL é lida sem eco e vai direto para um Secret no cluster. Não é gravada em arquivo nem no Git.
# Rode este script ANTES de o Argo aplicar a configuração do Alertmanager que monta o Secret;
# sem o Secret, o pod do Alertmanager fica preso em ContainerCreating.
source "$(dirname "$0")/lib.sh"
need kubectl
gcloud container clusters get-credentials "$CLUSTER" --zone "$ZONE" --project "$PROJECT_ID"

if kubectl -n monitoring get secret alertmanager-discord >/dev/null 2>&1; then
  echo ">> Secret alertmanager-discord já existe; para trocar, apague-o antes."
  exit 0
fi

read -r -s -p "Cole a URL do webhook do Discord (não aparece na tela): " WEBHOOK_URL; echo
case "$WEBHOOK_URL" in
  https://discord.com/api/webhooks/*|https://discordapp.com/api/webhooks/*) ;;
  *) echo "Isso não parece uma URL de webhook do Discord." >&2; exit 1 ;;
esac

# Via stdin para a URL não aparecer na lista de processos.
printf '%s' "$WEBHOOK_URL" | kubectl -n monitoring create secret generic alertmanager-discord \
  --from-file=webhook_url=/dev/stdin
unset WEBHOOK_URL
echo ">> Secret criado. Agora o Argo CD pode aplicar a configuração do Alertmanager."
