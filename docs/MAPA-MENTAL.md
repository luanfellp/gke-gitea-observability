# Mapa mental

O GitHub desenha o diagrama abaixo sozinho.

```mermaid
mindmap
  root((Gitea no GKE))
    Aplicação
      Gitea, git self-hosted
      Problema: código sob controle da empresa
      Métricas Prometheus nativas
      Tem estado: volume PVC
      Descartadas: Online Boutique, Vaultwarden, WordPress
    Arquitetura
      GKE Standard zonal
      Nós privados e Cloud NAT
      API restrita por IP
      Dataplane V2 com Cilium
      Pool de 2 a 3 nós e2-standard-2 (2 em uso)
    Entrega e GitOps
      Terraform com state em GCS
      Argo CD app of apps
      Sync waves na ordem certa
      selfHeal e prune
      Charts com versão fixa
    Observabilidade
      Prometheus e Alertmanager
      Grafana
      Loki e Alloy com 4 labels
      Blackbox: sonda externa
      6 alertas com runbook
      Quatro sinais de ouro
    Segurança
      Nós privados
      Workload Identity sem chave
      Conta de serviço dos nós mínima
      NetworkPolicy default-deny
      Pod Security
      Segredos fora do Git
      Loki restrito por rede
    Decisões e trade-offs
      Standard em vez de Autopilot
      SQLite em vez de PostgreSQL
      Port-forward em vez de Ingress
      OpenTelemetry e SigNoz: não usei
    Custo e cota
      Limite de 8 vCPU na conta de teste
      Crédito de teste
      Alerta de orçamento
      terraform destroy no fim
    Produção
      Cluster regional
      Cloud SQL e mais réplicas
      TLS e WAF
      Secret Manager
      SLOs formais
```

