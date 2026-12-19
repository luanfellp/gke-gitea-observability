# Gitea no GKE com observabilidade

Teste técnico Fast2Mine: uma aplicação open source rodando em um cluster GKE, com monitoramento próprio, segurança em camadas e tudo reproduzível a partir deste repositório.

> **Status honesto:** o ambiente foi criado e validado em 17/12/2026 (plataforma no ar, dashboard com dados, alerta testado de ponta a ponta, notificação no Discord e NetworkPolicy provada). As provas estão em [`docs/evidencias/`](docs/evidencias/) e os problemas reais, com a causa de cada um, em [`docs/DIARIO.md`](docs/DIARIO.md). O que não foi feito está dito nos limites de cada decisão.

**Provas do teste:**
- [`docs/evidencias/`](docs/evidencias/): capturas e saídas de comandos do teste real (dashboard, alerta, Discord, NetworkPolicy).
- [`docs/DIARIO.md`](docs/DIARIO.md): tudo o que deu errado e como foi resolvido.
- [`docs/BACKUP.md`](docs/BACKUP.md): snapshot do disco do Gitea e restore testado, com os limites.

**Visão geral:**
- [`docs/MAPA-MENTAL.md`](docs/MAPA-MENTAL.md): o mapa mental do projeto.

---

## 1. A aplicação e o problema que resolve

**Gitea** é uma plataforma de código self-hosted (repositórios Git, pull requests, issues, revisão de código). Ela resolve o problema de **hospedar o código da empresa sob o seu próprio controle**, sem depender de um serviço externo: onde os dados ficam, quem acessa e como é feito o backup passam a ser decisão do time.

Escolhi o Gitea por quatro motivos:

1. Resolve um problema real e fácil de explicar.
2. Expõe métricas Prometheus nativas, então há o que monitorar de verdade (e não só CPU e memória).
3. É leve, e cabe no crédito gratuito do Google Cloud.
4. Tem estado (disco), o que torna a conversa sobre volumes, backup e atualização honesta.

## 2. Arquitetura

```mermaid
flowchart TB
  dev[Operador] -->|git push| repo[(Repositório Git<br/>fonte da verdade)]
  dev -->|terraform apply| tf[Terraform<br/>state em GCS]
  tf --> vpc

  subgraph GCP [Projeto GCP · southamerica-east1]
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

**Como ler o desenho, em ordem de uma pessoa operando:**

1. O **Terraform** cria a rede privada, o Cloud NAT e o cluster. O state fica em um bucket do Cloud Storage.
2. Um script instala o **Argo CD** e entrega a ele este repositório. A partir daí nada é aplicado à mão: o Argo CD lê o Git e faz o cluster convergir (GitOps).
3. O Argo CD instala, nesta ordem (sync waves): namespaces e políticas, depois Prometheus, Loki e blackbox, depois Alloy e Gitea, e por fim a sonda, os alertas e o dashboard.
4. O **Prometheus** coleta métricas do Gitea e do cluster. O **blackbox** faz uma requisição real ao Gitea a cada 30 s (o que o usuário sente). O **Alloy** lê os logs e envia ao **Loki**. O **Grafana** mostra tudo no mesmo lugar. O **Alertmanager** recebe os alertas.

Detalhes, faixas de rede e o caminho para expor o serviço com segurança: [`docs/ARQUITETURA.md`](docs/ARQUITETURA.md).

## 3. Decisões técnicas (cada uma com o porquê, o que foi descartado e quando eu mudaria)

O texto completo de cada decisão está em [`docs/DECISOES.md`](docs/DECISOES.md). Resumo:

| # | Decisão | Em uma frase |
|---|---|---|
| D1 | Aplicação: Gitea | Problema real, métricas nativas, leve, com estado. |
| D2 | GKE Standard, não Autopilot | Deixa as escolhas de nó visíveis. Para time pequeno sem foco em plataforma, Autopilot seria minha primeira sugestão. |
| D3 | Zonal, nós sob demanda, até 6 vCPU | A conta de teste limita a 8 vCPU; pool de 2 a 3 nós `e2-standard-2` (subiu com 1; redimensionado para 2 em 17/12) e sem nó extra na atualização. |
| D4 | Nós privados, Cloud NAT, API por IP | Nó sem IP público não é alcançável da internet; o NAT só dá saída. |
| D5 | Dataplane V2 (Cilium/eBPF) | Aplica NetworkPolicy sem instalar Calico. |
| D6 | Terraform com recursos diretos | Poucos recursos; cada decisão fica visível. State remoto e versionado. |
| D7 | Argo CD, app of apps | O Git é a fonte da verdade; mudança manual é desfeita; rollback por `git revert`. |
| D8 | Charts com versão fixa | Reprodutível: o ambiente de amanhã é igual ao de hoje. |
| D9 | SQLite no Gitea | O chart usa imagens Bitnami descontinuadas para PostgreSQL e Valkey. Menos peças, sem HA (assumido). |
| D10 | Port-forward, sem Ingress | Menos superfície de ataque; TLS válido exige domínio. |
| D11 | kube-prometheus-stack | Prometheus, Alertmanager, Grafana e regras num chart; o que monitoro é código no Git. |
| D12 | Loki + Alloy | Logs baratos, no mesmo Grafana; só 4 labels para evitar cardinalidade. |
| D13 | Sonda externa (blackbox) | A métrica interna diz "o processo vive"; a sonda diz "o usuário consegue usar". |
| D14 | Workload Identity, sem chave JSON | Cluster nasce preparado para identidade federada, sem credencial de longa duração. |
| D15 | Conta de serviço dos nós mínima | A padrão do Compute é Editor no projeto; troquei por 4 papéis de log e métrica. |
| D16 | NetworkPolicy | Default-deny no Gitea; Loki (sem login) restrito por rede a Alloy e Grafana. |
| D17 | Pod Security | `baseline` imposto e `restricted` em aviso, para ver o que falta sem derrubar o deploy. |
| D18 | Segredos fora do Git | Gerados na instalação, criados direto no cluster. |
| D19 | OpenTelemetry e SigNoz: não usei | Monolito com uma dependência: traces agregam pouco; SigNoz duplicaria a stack e pesa na cota. |
| D20 | gitleaks no CI e no pre-commit | Barra segredo antes do commit e varre todo o histórico a cada push; binário com SHA-256 conferido. |
| D21 | Interfaces por Cloudflare Tunnel + Access (opcional) | Sem LoadBalancer nem IP público: o túnel sai do cluster e o Access exige login. Grafana, Prometheus, Alertmanager, Argo CD e Gitea. |
| D22 | Alertas `critical` no Discord (webhook em Secret) | O alerta chega a uma pessoa; a URL fica fora do Git. |
| D23 | Sem blue-green nem canary (por enquanto) | SQLite em disco único: duas versões gravando juntas é risco e a migração de banco não volta com o tráfego. Desenho para produção documentado. |

## 4. O que foi monitorado

Alertar pelo que o **usuário sente** (sintoma) e pelo que **vai** fazê-lo sentir (saturação), seguindo os quatro sinais de ouro do livro de SRE do Google (latência, tráfego, erros e saturação).

| Camada | Fonte | O que mostra |
|---|---|---|
| Experiência | blackbox → `/api/healthz` a cada 30 s | Disponibilidade e latência vistas de fora |
| Aplicação | métricas nativas do Gitea | Repositórios, usuários e contadores |
| Contêiner | cAdvisor/kubelet | CPU, memória e reinícios do pod |
| Volume | kubelet | Espaço livre e previsão de enchimento do PVC |
| Nó | node-exporter | CPU, memória e disco |
| Cluster | kube-state-metrics | Estado de pods, deployments e PVCs |
| Logs | Alloy → Loki | Logs de todos os pods por namespace, pod, container e app |

**6 alertas:** `GiteaIndisponivel` (crítico), `GiteaLento`, `GiteaSemMetricas` (estou cego), `PodReiniciandoMuito`, `VolumeEncherandoEm4h` e `NoComPoucaMemoria`. Cada um tem um runbook. Detalhes, runbooks e como testar os alertas: [`docs/MONITORAMENTO.md`](docs/MONITORAMENTO.md).

**Provado no cluster (17/12/2026):** o dashboard com dados, o alerta indo a Pending e Firing e resolvendo, a mensagem no Discord, o `default-deny` bloqueando e o `monitoring` passando. Capturas e comandos em [`docs/evidencias/`](docs/evidencias/).

**O que não usei e por quê** (OpenTelemetry, SigNoz, Google Managed Prometheus): decisão D19 em [`docs/DECISOES.md`](docs/DECISOES.md).

## 5. Segurança da solução

Abordagem em camadas: se uma falhar, a seguinte contém o dano.

| Camada | O que foi feito | Ameaça que reduz |
|---|---|---|
| Borda | Nós sem IP público, NAT só de saída, sem Ingress | Acesso direto da internet |
| API do cluster | Authorized networks, nunca `0.0.0.0/0` | Força bruta e exploração da API |
| Identidade | Workload Identity, zero chaves JSON | Vazamento de credencial |
| Nós | Conta própria com 4 papéis, Shielded nodes, COS | Escalada via conta padrão e adulteração de boot |
| Rede interna | Dataplane V2, NetworkPolicy default-deny no Gitea, Loki restrito | Movimento lateral entre pods |
| Workload | Pods sem root, sem escalada, capabilities removidas, seccomp, Pod Security | Escape de contêiner |
| Aplicação | Cadastro público desligado, instalação travada | Contas criadas por terceiros |
| Segredos | Gerados na instalação, fora do Git e do state | Segredo versionado por acidente |
| IaC | State em bucket versionado, sem acesso público | Perda ou exposição do estado |
| Entrega | GitOps com `selfHeal` | Drift e alteração sem rastro |

**O que eu não fiz, e digo:** Ingress com TLS e WAF, Secret Manager com External Secrets, Binary Authorization, Pod Security `restricted` imposto, default-deny em todo o namespace `monitoring`, autenticação no Loki e scan de vulnerabilidade das imagens. Os motivos e os testes para verificar cada camada estão em [`docs/SEGURANCA.md`](docs/SEGURANCA.md).

## 6. Estrutura do repositório

| Pasta | O que tem |
|---|---|
| `terraform/` | Rede, NAT, cluster e node pool. State remoto em GCS. |
| `argocd/` | App of apps: o que o Argo CD instala, na ordem certa. |
| `gitops/values/` | Valores de cada Helm chart, com o motivo de cada escolha em comentário. |
| `gitops/base/` | Namespaces com Pod Security e NetworkPolicies. |
| `gitops/observability/` | Sonda, alertas e dashboard como código. |
| `scripts/` | Passo a passo de subir, de reautorizar o IP e de destruir. |
| `docs/` | Decisões, arquitetura, monitoramento, segurança, referências, diário e mapa mental. |

## 7. Como subir (Google Cloud Shell)

O Cloud Shell traz `gcloud`, `kubectl` e `helm`, mas **não o Terraform** (descobri ao rodar; está no diário). Instale uma vez por sessão, conferindo o hash:

```bash
mkdir -p ~/bin && cd /tmp && V=1.17.3
curl -fsSLO https://releases.hashicorp.com/terraform/$V/terraform_${V}_linux_amd64.zip
curl -fsSLO https://releases.hashicorp.com/terraform/$V/terraform_${V}_SHA256SUMS
grep "linux_amd64.zip" terraform_${V}_SHA256SUMS | sha256sum -c -
unzip -oq terraform_${V}_linux_amd64.zip -d ~/bin && cd -
export PATH="$HOME/bin:$PATH"
```

```bash
git clone https://github.com/luanfellp/gke-gitea-observability.git && cd gke-gitea-observability
export PROJECT_ID=seu-projeto                  # projeto com faturamento ativo

scripts/validate.sh                            # 1. valida o Terraform e renderiza os charts
scripts/00-bootstrap.sh                        # 2. APIs e bucket do state
scripts/10-terraform.sh                        # 3. cluster (mostra o plano e pede confirmação)
scripts/20-platform.sh                         # 4. Argo CD e segredos; o resto vem do Git
kubectl -n argocd get applications -w          # 5. acompanhar até tudo ficar Synced/Healthy
```

Se o `kubectl` der timeout depois de uma sessão nova (o IP do Cloud Shell muda): `scripts/15-autorizar-ip.sh`.

Acessar. Nada fica aberto na internet: as interfaces saem pelo Cloudflare Tunnel e exigem login do Access (opcional, D21: `scripts/25-cloudflare-tunnel.sh`; os alertas no Discord são o `scripts/26-alertas-discord.sh`, D22). Sem o Cloudflare, use `port-forward`:

```bash
kubectl -n gitea port-forward svc/gitea-http 3000:3000
kubectl -n monitoring port-forward svc/kube-prometheus-stack-grafana 3001:80
kubectl -n monitoring port-forward svc/kube-prometheus-stack-prometheus 9090:9090
kubectl -n monitoring port-forward svc/kube-prometheus-stack-alertmanager 9093:9093
kubectl -n argocd port-forward svc/argocd-server 8080:80
```

Senhas: geradas na instalação e gravadas só em `.secrets.local` (fora do Git).

## 8. Como desmontar (para não gastar crédito)

```bash
scripts/99-destroy.sh
```

Apaga os volumes antes do cluster e confere se sobrou algum disco órfão.

## 9. Uso de IA

Usei IA (Claude) para acelerar a escrita do código e dos documentos. O que **eu** fiz e respondo por:

- Escolher a aplicação, a arquitetura e as compensações de cada decisão.
- Revisar cada arquivo, entender o motivo de cada linha e conferir com a documentação oficial ([`docs/REFERENCIAS.md`](docs/REFERENCIAS.md)).
- Validar: sintaxe local, `terraform validate`, `helm template` e, no cluster, o comportamento real. Os problemas encontrados e como foram resolvidos estão em [`docs/DIARIO.md`](docs/DIARIO.md).

## 10. Limites conhecidos (assumidos, não escondidos)

- Uma réplica de tudo e SQLite no Gitea: não é alta disponibilidade.
- Cluster zonal: uma zona fora do ar derruba tudo (nós sob demanda; Spot é opcional por variável).
- Sem endpoint público próprio: o acesso é pelo Cloudflare Tunnel, o que significa que a Cloudflare vê o tráfego (termina o TLS) e que `git push` de fora para o Gitea não passa pelo Access.
- Alertas no Discord: chegam a uma pessoa, mas não há plantão, escalonamento nem confirmação.
- O pool subiu com 1 nó (o autoscaler só adiciona quando há pod sem lugar) e foi redimensionado para 2 em 17/12: tolera a queda de **um nó**. Continuam únicos a **zona** (se a `c` cair, cai tudo) e a **réplica do Gitea** (1 pod, SQLite).
- Backup do Gitea: um snapshot manual do disco, com restore provado em volume separado (18/12, [`docs/BACKUP.md`](docs/BACKUP.md)); sem agendamento, no mesmo projeto, consistente com queda e não com a aplicação.
- Sem blue-green nem canary: com SQLite num disco de um nó só, duas versões gravando juntas é risco. O caminho seria Argo Rollouts com PostgreSQL gerenciado.
- Segredos criados por script, não por um cofre externo.
- Sem OpenTelemetry nem SigNoz (decisão D19).

O que mudaria em produção está em [`docs/DECISOES.md`](docs/DECISOES.md#o-que-mudaria-em-producao).
