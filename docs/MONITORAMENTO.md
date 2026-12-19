# Monitoramento: o que foi monitorado e por quê

## Princípio

Alertar pelo que o **usuário sente** (sintoma) e pelo que **vai** fazê-lo sentir (saturação). Baseado nos quatro sinais de ouro: latência, tráfego, erros e saturação. Alerta que não pede ação vira painel.

## O que é coletado

| Camada | Fonte | O que mostra |
|---|---|---|
| Experiência | blackbox exporter → `/api/healthz` a cada 30 s | disponibilidade e latência vistas de fora |
| Aplicação | métricas nativas do Gitea (`/metrics`, ServiceMonitor) | repositórios, usuários e contadores da própria aplicação |
| Contêiner | cAdvisor/kubelet | CPU, memória e reinícios do pod |
| Volume | kubelet | espaço livre e previsão de enchimento do PVC |
| Nó | node-exporter | CPU, memória e disco do nó |
| Cluster | kube-state-metrics | estado de pods, deployments e PVCs |
| Logs | Alloy → Loki | logs de todos os pods, consultáveis por namespace, pod, container e app |

Não monitorado de propósito: etcd, scheduler e controller-manager (o Google gerencia o control plane do GKE e não os expõe).

## Alertas (6)

| Alerta | Condição | Tipo | Severidade |
|---|---|---|---|
| GiteaIndisponivel | health check falhando por 2 min | sintoma | critical |
| GiteaLento | health check acima de 1 s por 5 min | sintoma | warning |
| GiteaSemMetricas | Prometheus sem coletar o Gitea por 5 min | cegueira | warning |
| PodReiniciandoMuito | mais de 3 reinícios em 15 min | saturação | warning |
| VolumeEncherandoEm4h | menos de 15% livre e previsão de zerar em 4 h | saturação | warning |
| NoComPoucaMemoria | menos de 10% de memória por 10 min | saturação | warning |

Roteamento: `severity=critical` vai para o Discord (D22); `Watchdog` e `warning` ficam só na UI. Em produção: `critical` pagina quem está de plantão; `warning` vai para um canal; agrupar por `alertname` e `namespace` e usar inibição para um nó fora não gerar dezenas de alertas filhos.

## Dashboard

"Gitea: visão geral" (provisionado como código): disponibilidade, latência do health check, repositórios, CPU, memória, reinícios e logs ao vivo do Loki.

## Como testar que os alertas funcionam (faça e registre no DIARIO.md)

```bash
# GiteaIndisponivel: zera o Gitea e espera 2-3 minutos
kubectl -n gitea scale deploy/gitea --replicas=0   # (se for StatefulSet, use sts/gitea)
# volta ao normal
kubectl -n gitea scale deploy/gitea --replicas=1
```

Observe o alerta em `alertmanager.luanmoura.com` (ou `port-forward` na 9093) e a queda no painel. A quantidade de réplicas voltará ao valor do Git sozinha (selfHeal): isso também prova o GitOps.

## Runbooks

### GiteaIndisponivel
1. `kubectl -n gitea get pods`: o pod existe e está `Ready`?
2. `kubectl -n gitea describe pod <pod>`: eventos (imagem, volume, probe, OOM com exit code 137).
3. Logs: Grafana → Explore → Loki → `{namespace="gitea"}`.
4. Se veio de deploy recente, `git revert` e deixar o Argo CD voltar.
5. Se o volume não monta, olhar o PVC e os eventos do CSI.

### GiteaLento
1. Painel do Gitea: CPU/memória perto do limite? (limite de memória 512Mi.)
2. Logs do Loki por erros ou operações pesadas (clone grande, indexação).
3. Saturação do nó: `NoComPoucaMemoria` também disparou?
4. Ajustar requests/limits no `gitops/values/gitea.yaml` e deixar o Argo CD aplicar.

### GiteaSemMetricas
1. Alvo em Prometheus → Status → Targets: `gitea-http` está `up`?
2. NetworkPolicy `allow-monitoring-to-gitea` existe? (sem ela o scrape é bloqueado.)
3. ServiceMonitor existe e o Prometheus o enxerga? (`serviceMonitorSelectorNilUsesHelmValues: false`.)

### PodReiniciandoMuito
1. `kubectl describe pod`: motivo do último término (`OOMKilled`, `Error`).
2. `kubectl logs --previous`.
3. OOM: subir o limite de memória com base no uso real do Prometheus. Probe falhando: revisar o tempo de início.

### VolumeEncherandoEm4h
1. Qual PVC? Gitea (repositórios) ou Prometheus/Loki (retenção)?
2. Prometheus/Loki: reduzir retenção ou aumentar o volume (a StorageClass `standard-rwo` permite expansão).
3. Gitea: crescimento real dos repositórios; planejar o aumento do PVC.

### NoComPoucaMemoria
1. `kubectl top nodes` e `kubectl top pods -A --sort-by=memory`.
2. Pods sem `requests` apropriados ou com `limits` muito acima do uso.
3. Se for estrutural, aumentar o máximo do node pool (`node_max_count`) ou o tipo de máquina.
