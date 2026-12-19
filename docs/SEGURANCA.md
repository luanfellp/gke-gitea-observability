# Segurança da solução

Abordagem em camadas: se uma falhar, a seguinte contém o dano.

| Camada | O que foi feito | Ameaça que reduz |
|---|---|---|
| **Rede de borda** | Nós privados, sem IP público. Cloud NAT só de saída. Sem Ingress. | Acesso direto da internet aos nós e à aplicação |
| **API do cluster** | Authorized networks com o IP do operador. Nunca `0.0.0.0/0`. | Força bruta e exploração da API |
| **Identidade** | Workload Identity ligado. Nenhuma chave JSON de conta de serviço. | Vazamento de credencial de longa duração |
| **Nós** | Conta de serviço própria com 4 papéis mínimos. Shielded nodes (secure boot e integridade). COS com containerd. Auto-upgrade e auto-repair. | Escalada via metadata/conta padrão e adulteração de boot |
| **Rede interna** | Dataplane V2 e NetworkPolicy default-deny no namespace do Gitea (só DNS, tráfego interno e o Prometheus entram). O Loki, sem login, só aceita Alloy e Grafana. | Movimento lateral entre pods e leitura ou injeção de logs por pod alheio |
| **Workload** | Pods do Gitea: rootless, `runAsNonRoot`, sem escalada de privilégio, todas as capabilities removidas, seccomp `RuntimeDefault`. Pod Security `baseline` imposto e `restricted` em aviso. | Escapes de contêiner e abuso de privilégio |
| **Aplicação** | Cadastro público desativado, instalação travada, admin por Secret. | Criação de contas por terceiros e reinstalação |
| **Segredos** | Gerados na instalação, criados no cluster, fora do Git e do state. `.secrets.local` com permissão 600 e no `.gitignore`. | Segredo versionado por acidente |
| **Acesso ao Grafana (opcional)** | Cloudflare Tunnel (conexão só de saída, sem IP público) e Cloudflare Access (login por e-mail liberado), mais a senha do Grafana. Pod rootless com NetworkPolicy restrita; token do túnel só no Secret do cluster. | Exposição direta do painel à internet |
| **Varredura de segredos** | gitleaks no pre-commit (barra antes do commit) e no GitHub Actions (varre todo o histórico a cada push e PR). Binário da release oficial com SHA-256 conferido; checkout fixado por hash. | Segredo que escapou do `.gitignore` e foi publicado |
| **Infra como código** | State em bucket versionado, com acesso uniforme e sem acesso público. | Perda ou exposição do estado |
| **Entrega** | GitOps: toda mudança passa por commit (auditável). `selfHeal` desfaz mudança manual. | Drift e alteração sem rastro |

## O que eu não fiz (e por quê)

- **Ingress com TLS e WAF:** exige domínio e amplia a superfície. O acesso é pelo Cloudflare Tunnel com Access (D21), sem IP público; `port-forward` fica como alternativa.
- **Secret Manager com External Secrets:** é o caminho de produção; para o teste, Secrets do Kubernetes (protegidos por RBAC e criptografia em repouso do GKE).
- **Binary Authorization e assinatura de imagens:** valem em produção; fora do escopo.
- **Pod Security `restricted` imposto:** deixei em aviso até confirmar, no cluster, que o chart passa sem ajustes. Passo seguinte: trocar `warn` por `enforce`.
- **Default-deny em todo o namespace monitoring:** o Prometheus precisa alcançar muitos alvos; aplicar default-deny ali pede um mapeamento mais cuidadoso. Já existe uma política específica para o Loki (veja abaixo).
- **Autenticação no Loki:** está com `auth_enabled: false`. Compensei na rede: só Alloy e Grafana alcançam a porta 3100 (`gitops/base/netpol-monitoring.yaml`). Em produção: gateway com autenticação ou multi-tenant (`X-Scope-OrgID`) atrás de um proxy.
- **Scan de vulnerabilidades das imagens:** recomendado no CI; aqui as imagens são as oficiais dos charts, com versão fixa.

## Como verificar (comandos e o que esperar)

```bash
# 1. Nenhum nó com IP externo
gcloud compute instances list --format="table(name,networkInterfaces[0].accessConfigs[0].natIP)"   # coluna vazia

# 2. NetworkPolicy realmente bloqueia: um pod qualquer, fora do namespace permitido, não fala com o Gitea
kubectl run teste --rm -it --image=busybox:1.36 -n default --restart=Never -- wget -qO- -T 3 http://gitea-http.gitea.svc.cluster.local:3000   # deve dar timeout

# 3. O namespace monitoring consegue (é ele que o Prometheus e o blackbox usam)
kubectl run teste --rm -it --image=busybox:1.36 -n monitoring --restart=Never -- wget -qO- -T 3 http://gitea-http.gitea.svc.cluster.local:3000/api/healthz   # deve responder

# 4. Pod do Gitea sem root
kubectl -n gitea get pod -o jsonpath='{.items[0].spec.containers[0].securityContext}'
```

Registre o resultado de cada um em `docs/DIARIO.md`.
