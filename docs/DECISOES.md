# Decisões técnicas

Cada decisão segue o mesmo formato: o que, por quê, o que foi descartado e quando eu mudaria de ideia.

## Aplicação e cluster

### D1. Aplicação: Gitea
- **Por quê:** problema real (código sob controle da empresa), métricas Prometheus nativas, leve, com estado.
- **Descartadas:** *Online Boutique* (11 microsserviços: mais peças que o tempo permite explicar bem, e sem métricas de aplicação nativas); *Vaultwarden* (poucas métricas); *WordPress* (stack mais pesada e sem o mesmo apelo técnico).
- **Mudaria se:** o teste pedisse várias aplicações conversando entre si (aí, Online Boutique com tracing).

### D2. GKE Standard, não Autopilot
- **Por quê:** o Standard expõe as escolhas de nó (tipo, Spot, autoscaling, conta de serviço).
- **Descartada:** Autopilot. É menos trabalho e cobra por pod, mas esconde justamente as decisões que quero demonstrar. Para um time pequeno sem foco em plataforma, Autopilot seria minha primeira recomendação.
- **Mudaria se:** o objetivo fosse reduzir operação, sem necessidade de controlar o nível de nó.

### D3. Cluster zonal, nós sob demanda e dimensionamento pela cota
- **Por quê:** é um ambiente de teste, então zonal reduz o custo. A conta de teste do Google limita a **8 vCPUs** e não aceita aumento de cota; configurei um pool de 2 a 3 nós `e2-standard-2` (até 6 vCPUs, 24 GB; subiu com 1, porque o autoscaler só adiciona nós quando há pod sem lugar e a plataforma coube em ~70% de CPU; na noite de 17/12 redimensionei o pool para 2 nós (`gcloud container clusters resize`), o que põe o cluster no que o Terraform já declarava (mínimo 2), para tolerar a queda de um nó; a zona continua única) e desliguei o nó extra de atualização (`max_surge=0`), para que nenhuma troca de nós estoure a cota.
- **Spot:** a variável existe (`use_spot`), mas o padrão é desligado. Pesou mais não correr o risco de o Google retomar um nó durante o teste do que o custo, que é coberto pelo crédito.
- **Trade-off assumido:** uma zona fora do ar derruba tudo. Está dito no README.
- **Em produção:** regional, nós sob demanda para o que tem estado, Spot só para o que tolera interrupção.

### D4. Nós privados com Cloud NAT e API restrita por IP
- **Por quê:** nó sem IP público não é alcançável da internet. O NAT permite só saída (baixar imagens). A API do cluster aceita apenas o IP do operador.
- **Descartada:** cluster público. É mais simples e é a causa comum de exposição acidental.
- **Mudaria se:** o acesso fosse por muitas pessoas. Aí, bastion, VPN ou o endpoint DNS do GKE com IAM.

### D5. Dataplane V2 (Cilium/eBPF)
- **Por quê:** aplica NetworkPolicy sem instalar Calico, e traz observabilidade de rede.
- **Descartada:** Calico como complemento (mais uma peça para manter).

## Infraestrutura como código e entrega

### D6. Terraform com recursos diretos e state no GCS
- **Por quê:** poucos recursos, e escrever os recursos deixa cada decisão visível e explicável. O state remoto, versionado e sem acesso público, evita perder ou vazar o estado.
- **Descartado:** módulo oficial do GKE. É ótimo em produção, mas esconde as escolhas que quero mostrar.
- **Mudaria se:** o time mantivesse vários clusters. Aí, módulo versionado.

### D7. Argo CD com app of apps
- **Por quê:** o repositório vira a fonte da verdade. Mudou no Git, o cluster converge; mudança manual é revertida (selfHeal). Dá auditoria e rollback por `git revert`.
- **Descartada:** `helm install` à mão ou pipeline com `kubectl apply`. Funcionam, mas deixam o cluster divergir do repositório sem aviso.
- **Atenção:** `prune` e `selfHeal` ligados. É poderoso: quem apaga um arquivo apaga o recurso. Mitigação: a `main` tem um ruleset ativo (`proteger-main`, 18/12) que bloqueia **force-push e exclusão**, então o histórico que o Argo CD obedece não pode ser reescrito nem apagado. Limite: não exige pull request nem revisão (quem trabalha sozinho não tem revisor), então um commit ruim ainda entra; em produção, PR com aprovação obrigatória.

### D8. Charts oficiais com versão fixa
- **Por quê:** reprodutível. Versão "latest" faz o ambiente de amanhã diferir do de hoje.
- **Versões:** kube-prometheus-stack 96.2.2, blackbox-exporter 12.1.1, Loki 7.7.0, Alloy 1.17.0, Gitea (chart) 12.7.0, aplicação 1.27.0, Argo CD 10.20.12.

## Aplicação

### D9. SQLite, cache e sessão em memória
- **Por quê:** o chart do Gitea usa PostgreSQL e Valkey com imagens do Bitnami, que deixaram de ser publicadas no registro principal. Menos peças, menos pontos de falha e menos coisa para explicar.
- **Trade-off:** uma réplica só, sem HA, e atualização com `Recreate` (breve indisponibilidade).
- **Em produção:** Cloud SQL (PostgreSQL), cache externo e mais de uma réplica.

### D10. Sem Ingress (acesso inicial por port-forward; depois, Cloudflare Tunnel: ver D21)
- **Por quê:** menos superfície de ataque, e TLS válido exige domínio.
- **Em produção:** Gateway/Ingress com certificado gerenciado, Cloud Armor e, para acesso interno, IAP.

## Observabilidade

### D11. kube-prometheus-stack
- **Por quê:** instala Prometheus, Alertmanager, Grafana e as regras-padrão do cluster num só chart, com ServiceMonitor, Probe e PrometheusRule como CRDs. O que monitoro do Gitea é código no Git.
- **Ajustes:** componentes do control plane desligados (gerenciado pelo Google, não dá para raspar); retenção de 3 dias; seletores abertos para o Prometheus enxergar o que nasce fora do chart.

### D12. Loki em SingleBinary + Alloy
- **Por quê:** logs perto das métricas, no mesmo Grafana, a custo baixo. O Loki indexa só labels, então fica barato. O Alloy lê logs pela API do Kubernetes: sem hostPath e sem privilégio no nó.
- **Descartado:** ELK (mais pesado de operar), Promtail (em fim de vida em favor do Alloy) e Cloud Logging para a aplicação (aceitável, mas quero tudo no mesmo painel).
- **Cuidado:** só 4 labels (`namespace`, `pod`, `container`, `app`). Label demais gera cardinalidade e encarece o índice.

### D13. Sonda externa (blackbox) além das métricas do app
- **Por quê:** a métrica interna diz "o processo está vivo"; a sonda diz "o usuário consegue usar". Alerto pelo segundo.

### D19. OpenTelemetry, SigNoz e Google Managed Prometheus: não usei
- **Por quê:** o Gitea é um monolito com uma dependência (o banco). Rastreamento distribuído (traces) mostra o caminho de uma requisição entre serviços; aqui o caminho tem um serviço só, então o ganho seria pequeno. Para o que o Gitea expõe (métricas e logs), Prometheus, Loki e a sonda externa respondem às perguntas importantes.
- **SigNoz:** reúne métricas, logs e traces, mas duplicaria o que Prometheus, Grafana e Loki já fazem, com ClickHouse (pesado) dentro de uma cota de 8 vCPU.
- **Google Managed Prometheus:** cobra por amostra e dá menos controle das regras; para um ambiente que precisa caber no crédito, preferi o Prometheus no cluster.
- **Mudaria se:** a aplicação tivesse vários serviços conversando entre si (aí, OpenTelemetry Collector mais um backend de traces, como Tempo ou SigNoz), ou se o teste exigisse esses componentes.

## Segurança (resumo; detalhe em SEGURANCA.md)

### D14. Workload Identity ligado, sem chaves JSON
- Nenhum pod precisa de credencial do GCP hoje, mas o cluster já nasce preparado: quando um pod precisar, usa identidade federada e não uma chave que pode vazar.

### D15. Conta de serviço dos nós com 4 papéis mínimos
- A conta padrão do Compute tem papel de Editor no projeto. Troquei por uma com só log e métricas.

### D16. NetworkPolicy: default-deny no Gitea e acesso restrito ao Loki
- Gitea: tudo negado; abro DNS, tráfego interno do namespace e o acesso do Prometheus à porta 3000.
- Loki: sem autenticação (`auth_enabled: false`), então só Alloy e Grafana alcançam a porta 3100. Controle de rede no lugar do login, com o limite assumido: quem comprometer o Alloy ou o Grafana ainda lê os logs.

### D17. Pod Security: enforce baseline, warn/audit restricted
- A intenção é `restricted`. O aviso mostra o que falta antes de subir o nível, sem derrubar o deploy. Os pods do Gitea já rodam sem root, sem escalada de privilégio e sem capabilities.

### D18. Segredos fora do Git
- Senhas geradas por `openssl` no momento da instalação e criadas direto no cluster. **Limite:** ficam em Secrets do Kubernetes (base64, protegidos pelo RBAC e pela criptografia em repouso do GKE). Em produção: Secret Manager com External Secrets.


### D20. gitleaks no pre-commit e no CI
- **Por quê:** o repositório é público e o Argo CD o lê. Um segredo que entra num commit continua no histórico mesmo depois de apagado. Duas barreiras: o hook de pre-commit barra antes de o segredo entrar, e o GitHub Actions varre o histórico inteiro a cada push e pull request.
- **Como:** o workflow baixa o binário oficial (v8.30.1) e confere o SHA-256 antes de executar; o `checkout` é fixado por hash de commit. Não usei a action de terceiros por dois motivos: menos código de fora rodando com acesso ao repositório e nenhuma exigência de licença. Regras padrão do gitleaks, sem lista de exceções.
- **Limite:** o gitleaks acha padrões conhecidos de chave e token, não toda senha fraca ou segredo "inventado". Complementa o `.gitignore` e a geração de segredos no cluster (D18); não substitui. Se um segredo vazar, o passo é revogar e rotacionar, não só apagar o commit.

### D21. Interfaces por Cloudflare Tunnel + Access (opcional)
- **Por quê:** ver o Grafana sem `port-forward`, sem expor o cluster. O pod `cloudflared` abre conexão **de saída** para a Cloudflare; não há LoadBalancer, Ingress nem IP público. O Cloudflare Access exige login (e-mail com código, só para quem eu liberar) antes de a página chegar ao Grafana, que ainda tem a própria senha: duas barreiras.
- **Como:** `gitops/cloudflare/cloudflared.yaml` (rootless, sem capabilities, sistema de arquivos só de leitura, NetworkPolicy que só permite DNS, Grafana na 3000 e saída para a Cloudflare). O token do túnel é criado por `scripts/25-cloudflare-tunnel.sh` direto no Secret do cluster, lido sem eco; nunca vai ao Git. A Application fica em `argocd/optional/`, fora do app-of-apps, para a base não depender de conta Cloudflare.
- **Quais interfaces:** Grafana, Prometheus, Alertmanager, Argo CD e Gitea, cada uma em um host próprio (`*.luanmoura.com`) e todas atrás da mesma política do Access (só o meu e-mail). Prometheus e Alertmanager não têm login próprio, então o Access é a única barreira deles; por isso a política é a mais estreita possível. A NetworkPolicy do `cloudflared` lista uma a uma as portas de destino, em vez de liberar a rede toda. O Argo CD fala HTTPS internamente; a rota do túnel aponta para `https://argocd-server` com verificação de TLS desligada só nesse trecho interno, o que evita mudar a instalação do Argo.
- **Falha fechada:** cada rota do túnel tem *Protect with Access* ligado (nome do time + AUD tag do app de Access daquele host). O `cloudflared` valida o token do Access em toda requisição e recusa a que vier sem ele. Assim, um host sem política (esquecimento ou erro de digitação) deixa de abrir em vez de ficar exposto; isso importa para Prometheus e Alertmanager, que não têm login. Os AUD tags ficam só no painel da Cloudflare, não no Git. Verificação: `curl -I https://<host>.luanmoura.com/` nos 5 hosts devolve 302 para `cloudflareaccess.com` (login) sem conteúdo.
- **Troca:** `git push` no Gitea de fora do cluster não passa pelo Access (o Git não faz login de navegador). Aqui o Gitea é para demonstração de interface, não para receber pushes remotos.
- **Limites:** o Cloudflare passa a ver o tráfego (terminação TLS dele); 1 réplica; imagem fixada por tag, não por digest. A política do Access e o túnel são configurados no painel da Cloudflare (fora do Git).

### D22. Notificação de alertas no Discord (webhook em Secret)
- **Por quê:** no primeiro teste o alerta chegava ao Alertmanager mas ia para um receiver vazio ("Delivered to null"): detecção sem notificação não fecha o ciclo. O Discord é gratuito, chega no celular.
- **Como:** o receiver `discord` só recebe `severity=critical`; `Watchdog` e `warning` ficam na UI, para evitar ruído. `send_resolved: true` avisa a recuperação. A URL do webhook é um segredo: `scripts/26-alertas-discord.sh` a lê sem eco e cria o Secret `alertmanager-discord`, montado no Alertmanager e lido por `webhook_url_file`. Nada no Git.
- **Ordem importa:** o Secret tem de existir antes de o Argo aplicar a configuração, senão o pod do Alertmanager fica em `ContainerCreating`.
- **Limites:** quem tiver a URL do webhook consegue postar no canal (rotacionar apagando o webhook no Discord); o Discord não é ferramenta de plantão (sem escalonamento nem confirmação). Em produção: PagerDuty/Opsgenie ou similar.

### D23. Entrega progressiva (blue-green e canary): não implementada
- **Status:** decidido não implementar agora. Nada disto existe no cluster.
- **Hoje:** o Gitea tem 1 réplica, SQLite num disco `ReadWriteOnce` e `strategy: Recreate`. Ou seja, **não** é rolling update: o pod antigo para antes de o novo subir, com uma queda curta. O rollback é `git revert` e o Argo CD converge (D7). A detecção de uma versão ruim vem da sonda e dos alertas.
- **Por que não:** (1) duas versões do Gitea gravando no mesmo arquivo SQLite é risco de corrupção; (2) a versão nova pode migrar o banco, e voltar o tráfego para a antiga não desfaz a migração (a documentação do Gitea traz "Backup for downgrade"), então um blue-green que "volta em 1 segundo" seria uma promessa falsa; (3) canary exige várias réplicas, banco compartilhado e algo que divida o tráfego, e nada disso existe; (4) o nó único está perto do limite e a cota é de 8 vCPU; (5) preferi gastar o prazo em provar o que existe.
- **Em produção, nesta ordem:** PostgreSQL gerenciado; backup com restore ensaiado; Argo Rollouts com blue-green usando `workloadRef` para o Deployment do chart; Service de preview com uma segunda sonda; análise de pré-promoção com `probe_success` no Prometheus; rollback automático; canary só depois, com 2 ou mais réplicas e um Gateway/Ingress.
- **Limites assumidos:** cada atualização derruba o serviço por instantes; uma atualização ruim é detectada em minutos (o `for: 2m` mais a sonda), não em segundos; uma migração de banco ruim só volta com backup, e hoje há um snapshot manual do disco (18/12) com restore provado em volume separado, mas sem agendamento e no mesmo projeto (`docs/BACKUP.md`).
- **Revisão:** reabrir quando o Gitea usar PostgreSQL, quando houver usuários reais dependendo dele, ou quando houver mais de um nó e folga de cota.

## O que mudaria em produção

1. Cluster regional e nós sob demanda para cargas com estado.
2. Gitea com PostgreSQL gerenciado, mais réplicas e backup testado (restore ensaiado).
3. Prometheus e Loki com armazenamento durável (GCS ou serviço gerenciado) e retenção maior.
4. Alertmanager com receptor real, agrupamento e inibição, e plantão definido.
5. SLOs formais por serviço, com alerta por taxa de consumo do orçamento de erro.
6. Ingress com TLS, WAF e autenticação.
7. Segredos em Secret Manager, assinatura e verificação de imagens (Binary Authorization), scan contínuo.
8. Revisão obrigatória (pull request com aprovação) e checagem de status obrigatória para o repositório que o Argo CD observa. Hoje só há o bloqueio de force-push e de exclusão da `main`.
9. Orçamento e alertas de custo no projeto.
