# Referências

Fontes oficiais usadas para embasar as decisões.

**GKE e Google Cloud**
- Clusters privados: https://cloud.google.com/kubernetes-engine/docs/concepts/private-cluster-concept
- Dataplane V2: https://cloud.google.com/kubernetes-engine/docs/concepts/dataplane-v2
- Workload Identity: https://cloud.google.com/kubernetes-engine/docs/concepts/workload-identity
- Endurecimento do cluster: https://cloud.google.com/kubernetes-engine/docs/how-to/hardening-your-cluster
- Autopilot e Standard: https://cloud.google.com/kubernetes-engine/docs/concepts/choose-cluster-mode

**Terraform**
- Recurso `google_container_cluster`: https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/container_cluster
- Backend GCS: https://developer.hashicorp.com/terraform/language/backend/gcs

**Kubernetes**
- Pod Security Standards: https://kubernetes.io/docs/concepts/security/pod-security-standards/
- NetworkPolicy: https://kubernetes.io/docs/concepts/services-networking/network-policies/

**GitOps**
- Argo CD, app of apps: https://argo-cd.readthedocs.io/en/stable/operator-manual/cluster-bootstrapping/
- Argo CD, múltiplas fontes: https://argo-cd.readthedocs.io/en/stable/user-guide/multiple_sources/

**Observabilidade**
- kube-prometheus-stack: https://github.com/prometheus-community/helm-charts/tree/main/charts/kube-prometheus-stack
- Blackbox exporter: https://github.com/prometheus/blackbox_exporter
- Loki, boas práticas de labels: https://grafana.com/docs/loki/latest/get-started/labels/bp-labels/
- Grafana Alloy: https://grafana.com/docs/alloy/latest/
- Quatro sinais de ouro (Google SRE): https://sre.google/sre-book/monitoring-distributed-systems/

**Aplicação**
- Gitea, chart Helm: https://gitea.com/gitea/helm-gitea
- Gitea, configuração e métricas: https://docs.gitea.com/administration/config-cheat-sheet

**Dados confirmados em 15/12/2026** (consulta aos índices dos repositórios Helm): versões dos charts listadas em `DECISOES.md` (D8) e chaves de valores do Loki 7.7.0 e do Gitea 12.7.0 (a chave `valkey`, a ausência de `ingress` ativo e o uso de imagens `bitnamilegacy` no chart do Gitea).

## Acrescentadas em 17/12/2026 (D20 a D23)

- gitleaks (D20): https://github.com/gitleaks/gitleaks
- Cloudflare Tunnel (D21): https://developers.cloudflare.com/cloudflare-one/connections/connect-networks/
- Cloudflare Access, políticas (D21): https://developers.cloudflare.com/cloudflare-one/policies/access/
- Alertmanager, `discord_config` e `webhook_url_file` (D22): https://prometheus.io/docs/alerting/latest/configuration/
- Argo Rollouts, blue-green (D23): https://argo-rollouts.readthedocs.io/en/stable/features/bluegreen/
- Argo Rollouts, especificação e `workloadRef` (D23): https://argo-rollouts.readthedocs.io/en/stable/features/specification/
- Argo Rollouts, análise com Prometheus (D23): https://argo-rollouts.readthedocs.io/en/stable/analysis/prometheus/
- Kubernetes, modos de acesso de volume (ReadWriteOnce) (D9, D23): https://kubernetes.io/docs/concepts/storage/persistent-volumes/#access-modes
- Gitea, atualização e "Backup for downgrade" (D23): https://docs.gitea.com/installation/upgrade-from-gitea
