# Arquitetura

## Visão geral

```mermaid
flowchart TB
  dev[Operador] -->|git push| repo[(Repositório Git<br/>fonte da verdade)]
  dev -->|terraform apply| tf[Terraform<br/>state em GCS]
  tf --> vpc

  subgraph GCP [Projeto GCP / southamerica-east1]
    subgraph vpc [VPC privada]
      nat[Cloud NAT<br/>só saída]
      subgraph gke [GKE Standard zonal · nós privados · Dataplane V2]
        argo[Argo CD]
        subgraph nsg [ns gitea · default-deny]
          gitea[Gitea<br/>SQLite + PVC]
        end
        subgraph nsm [ns monitoring]
          prom[Prometheus]
          am[Alertmanager]
          graf[Grafana]
          loki[Loki]
          alloy[Alloy]
          bb[blackbox exporter]
        end
      end
    end
  end

  repo -->|sincroniza| argo
  argo -->|aplica| nsg
  argo -->|aplica| nsm
  prom -->|raspa /metrics| gitea
  bb -->|GET /api/healthz| gitea
  prom --> bb
  alloy -->|lê logs pela API| gitea
  alloy -->|push| loki
  graf --> prom
  graf --> loki
  prom --> am
  gke -->|imagens e charts| nat
```

## Fluxos que importam

**Entrega:** um commit no repositório muda o desejado; o Argo CD detecta, aplica e, se alguém mexer à mão no cluster, desfaz (`selfHeal`). Ordem de subida por *sync waves*: base (namespaces e políticas) → Prometheus, Loki e blackbox → Alloy e Gitea → sonda, alertas e dashboard.

**Métricas:** o Prometheus raspa o `/metrics` do Gitea (via ServiceMonitor) e as métricas de nó, pod e volume (kube-state-metrics, node-exporter, kubelet).

**Sintoma percebido:** o blackbox exporter faz uma requisição real ao `/api/healthz` a cada 30 s e mede disponibilidade e latência.

**Logs:** o Alloy descobre os pods, lê os logs pela API do Kubernetes e envia ao Loki com 4 labels. Grafana consulta métricas e logs no mesmo painel.

**Alertas:** regras no Prometheus → Alertmanager. `critical` vai para o Discord (D22); o resto fica na UI do Alertmanager e no Grafana.

## Rede

| Rede | Faixa | Uso |
|---|---|---|
| Nós | 10.10.0.0/24 | sub-rede dos nós |
| Pods | 10.20.0.0/16 | faixa secundária (alias IP) |
| Services | 10.30.0.0/20 | faixa secundária |
| Control plane | 172.16.0.0/28 | peering privado com o Google |

Esses CIDRs são do ambiente de teste e podem ser trocados em `terraform/network.tf`.

## Caminho para exposição segura (não implementado)

Gateway/Ingress GKE → certificado gerenciado → Cloud Armor (WAF e rate limit) → Gitea. Para acesso só interno: IAP ou VPN. Não foi implementado para manter o teste sem superfície pública.
