# Diário de execução

Problemas reais encontrados ao subir, testar e proteger o ambiente, e como foram resolvidos.

## Problemas encontrados

### [16/12 noite] Terraform não vem no Cloud Shell
- Sintoma: `terraform: command not found`.
- Como investiguei: `which terraform` e `terraform version` no Cloud Shell.
- Causa: eu tinha assumido que o Cloud Shell já trazia Terraform. Traz gcloud, kubectl e helm, mas não o Terraform neste ambiente.
- Correção: baixei o binário oficial (v1.17.3) para `~/bin` e exporto `PATH="$HOME/bin:$PATH"` a cada sessão.
- O que mudei para não repetir: não afirmar o que a ferramenta traz sem conferir; o README passa a listar o instalador do Terraform como pré-requisito.

### [16/12 noite] Scripts sem permissão de execução
- Sintoma: `Permission denied` ao rodar `./00-bootstrap.sh`.
- Causa: os scripts foram criados no Windows, que não guarda o bit de execução no Git.
- Correção: `git update-index --chmod=+x` em todos os `scripts/*.sh`. Na sessão que já tinha o clone antigo, `chmod +x scripts/*.sh`.
- O que mudei para não repetir: os scripts agora entram no repositório com modo 100755.

### [16/12 noite] `terraform plan` na pasta errada
- Sintoma: `Error: No configuration files`.
- Causa: o comando rodou na raiz do repositório; os `.tf` ficam em `terraform/`.
- Correção: entrar em `terraform/` antes do `init` e do `plan`.

### [16/12 noite] `terraform init` pedindo o nome do bucket
- Sintoma: prompt `enter the name of bucket`.
- Causa: o backend GCS usa configuração parcial; o bucket vem de `-backend-config`, e o comando rodou sem a flag.
- Correção: `terraform init -backend-config="bucket=${PROJECT_ID}-f2m-tfstate"`.
- Decisão mantida: o nome do bucket não fica no código, para o repositório servir a qualquer projeto.

### [17/12] Lock de estado preso depois de um plan interrompido
- Sintoma: `Error acquiring the state lock` (412 em `default.tflock`, operação Plan, criado às 01:37 UTC).
- Como investiguei: confirmei com `pgrep -a terraform` que nenhum terraform estava rodando antes de mexer.
- Causa: um `plan` anterior foi interrompido (sessão do Cloud Shell cancelada no prompt) e deixou o arquivo de lock no bucket.
- Correção: `terraform force-unlock -force <ID do erro>`. Só é seguro com a certeza de que nenhum outro processo usa o estado.
- O que mudei para não repetir: não interromper `init`/`plan` no prompt; manter a aba do Cloud Shell aberta durante o `apply`.

### [17/12] Script 15 antes de o cluster existir
- Sintoma: `Kubernetes Engine API has not been used in project` ao rodar `15-autorizar-ip.sh`.
- Causa: esperada. A API `container` só é habilitada pelo próprio Terraform; o script 15 só faz sentido depois do `apply`.
- Aprendizado: a ordem dos scripts importa; o README já descreve a sequência (00, validate, 10, 15, 20).

### [17/12] Quota de 8 vCPU (decisão anterior, registrada aqui)
- A conta de teste não permite aumento de cota. O desenho inicial usava 3 nós e2-standard-4 (12 vCPU) e não cabia.
- Correção: 3 nós e2-standard-2 (6 vCPU), sob demanda, `max_surge=0` e `max_unavailable=1` para o upgrade de nós não exigir um quarto nó.

### [17/12] Plano revisado antes do apply
- 15 recursos novos: 4 APIs, VPC, subnet com faixas de pods e services, Cloud Router e NAT, Service Account dos nós com 4 roles mínimas, cluster privado e node pool (e2-standard-2, 2 a 3 nós, Shielded).
- Conferido no plano: nós privados, API só para o IP /32 do operador, Dataplane V2, Workload Identity, Managed Prometheus desligado.
- Estimativa de custo (a confirmar no Billing): uns US$ 7 a 8 por dia com os 3 nós ligados.

### [17/12] Primeiro apply falhou: IAM desabilitada e GCE_STOCKOUT
- Sintoma 1: `Error creating service account ... IAM API has not been used ... accessNotConfigured`.
- Causa 1: bug meu. A conta de serviço dos nós não dependia de `google_project_service.apis`, então o Terraform tentou criá-la em paralelo com a ativação da API do IAM.
- Correção 1: `depends_on = [google_project_service.apis]` na conta de serviço (`gke.tf`).
- Sintoma 2: `Not all instances running in IGM after 35m ... [GCE_STOCKOUT] ... zone southamerica-east1-b does not have enough resources`.
- Como investiguei: `gcloud container operations list` mostrava `CREATE_CLUSTER` em `RUNNING` por mais de 30 minutos; o erro final trouxe o código do Compute Engine.
- Causa 2: falta de capacidade de VM na zona `b` naquele momento. O GKE cria um nó temporário do pool padrão (que depois é removido) e esse nó não subiu. Não é erro de configuração.
- Correção 2: trocar de zona sem mexer no código, porque os scripts leem a variável `ZONE` (`export ZONE=southamerica-east1-a`). O cluster que ficou com erro é recriado pelo Terraform.
- O que mudei para não repetir: zona é parâmetro; em produção eu usaria cluster regional, que espalha os nós em 3 zonas e tolera stockout de uma delas.

### [17/12] Zona trocada para `c` e cluster criado
- Com `ZONE=southamerica-east1-c` o cluster ficou pronto em 9m56s e o node pool em 23s. O cluster com erro da zona `b` foi destruído pelo próprio Terraform (7 criados, 1 destruído).

### [17/12] Pool com autoscaling 2 a 3, mas só 1 nó
- Sintoma: depois do apply, `kubectl get nodes` mostrava 1 nó, e o pool estava configurado com mínimo 2.
- Como investiguei: `describe` do node pool (autoscaling ativo, sem `statusMessage`), `operations list` sem pendências, grupo de instâncias com `targetSize: 1`, `isStable: true` e `list-errors` vazio.
- Causa: não era falha de capacidade. O autoscaler do GKE só adiciona nó quando existe pod sem lugar para rodar; ele não sobe o pool até o mínimo sozinho.
- Resultado: a plataforma inteira (Argo CD, Prometheus, Grafana, Alertmanager, Loki, Alloy, blackbox, Gitea) coube em 1 nó, com 70% de CPU e 76% de memória. Eu tinha previsto que não caberia; estava errado, e foi bom conferir antes de mexer no pool.
- Decisão em aberto: deixar o mínimo em 2 só vale se eu quiser alta disponibilidade; com 1 nó há ponto único de falha, mas custa a metade.

### [17/12] Eventos de aviso na subida (não eram problema)
- `FailedScheduling` por taint, `FailedMount` e probes falhando nos pods de `kube-system` apareceram nos primeiros minutos, enquanto o nó terminava de iniciar (`anetd`, `gke-metadata-server`). Resolveram sozinhos.
- Como separei ruído de problema: olhei a idade do evento (13 minutos, na criação do nó) e se o pod seguia sem estar pronto (não estava).

### [17/12] `kube-prometheus-stack` em `Degraded` na primeira sincronização
- Sintoma: `OutOfSync` e `Degraded` por uns 8 minutos.
- Causa: o chart usa jobs de hook (admission) e o Argo CD espera a remoção deles (`waiting for deletion of hook ... and 4 more hooks`); o Grafana ainda baixava imagem e o Prometheus foi o último a subir.
- Resolveu sozinho quando o Prometheus ficou `2/2`. O `observability-config` também ficou `OutOfSync` no início, porque seus `ServiceMonitor` e `PrometheusRule` dependem dos CRDs que o stack instala; o Argo tentou de novo e passou.

### [17/12] Dashboard com triângulos vermelhos e "No data" (cache do navegador)
- Sintoma: todos os painéis de métricas com triângulo vermelho e "No data", mesmo com o Prometheus mostrando todos os alvos `UP`.
- Como investiguei: o `Healthy` do Argo CD não testa consultas. Perguntei ao próprio Grafana pela API: fonte Prometheus saudável (`Successfully queried the Prometheus API`), dashboard carregado na versão nova e as 7 consultas do dashboard executadas via `/api/ds/query`, todas sem erro e com série.
- Causa: os painéis 1 a 6 não declaravam a fonte de dados e dependiam da padrão; o erro restante era a tela do navegador desatualizada.
- Correção: `datasource` explícito (`prometheus`) em cada painel; recarga forçada do navegador.
- O que mudei para não repetir: validar dashboard pela API do Grafana, não só pelo status do Argo.

### [17/12] Grafana por Cloudflare Tunnel e Access (D21)
- O túnel foi criado no painel da Cloudflare; a rota certa é "Published application routes" dentro do túnel (a tela Networking > Routes é de rede privada/WARP e não serve). O Access exigiu criar a organização Zero Trust (plano Free, US$ 0) antes.
- Ordem seguida de propósito: rota, depois política do Access (só o meu e-mail), conferência de que o endereço mostrava o login da Cloudflare, e só então liguei o conector no cluster. Assim a tela do Grafana nunca ficou pública.
- Token do túnel entregue ao cluster por `scripts/25-cloudflare-tunnel.sh`, lido sem eco; fora do Git e do chat.
- Problema de rotina: o `git pull` no Cloud Shell foi barrado porque o `chmod +x` local virou diferença de modo nos scripts; resolvi com `git checkout -- scripts` (o repositório já guarda os scripts como executáveis).

## 17/12 (tarde): teste de alerta de ponta a ponta

**O que foi feito:** derrubei o Gitea (`scale` a 0) para provar detecção e recuperação. Evidências em `docs/evidencias/` (01 a 09).

**1ª tentativa: o alerta ficou só em Pending.** O `GiteaIndisponivel` tem `for: 2m` e o Gitea voltou antes disso. Dois níveis de GitOps atuaram: pausei o `selfHeal` da Application `gitea`, mas a Application `root` (app-of-apps) reverteu a mudança, porque o Git manda `selfHeal: true`. O Argo restaurou o Gitea em segundos. Isso é o GitOps funcionando, e a recuperação foi mais rápida que o alerta.

**2ª tentativa (controlada): firing às 14:04 (Brasília).** Pausei o `selfHeal` na `root` primeiro e depois na `gitea`, e derrubei o Gitea. Sequência vista: Pending (`GiteaIndisponivel` e `GiteaLento`) → Firing (`GiteaIndisponivel`); `GiteaSemMetricas` entrou em Pending (Prometheus perdeu o alvo). O alerta apareceu no Grafana (Alerting > Active notifications), mas com **"Delivered to null"**: o receiver do teste era vazio, então a notificação não chegava a ninguém.
- Painel "Disponível" foi para FORA e a latência foi ao timeout de 5 s.
- Ao religar o `selfHeal`, o Gitea voltou (pod novo) e o alerta foi resolvido no Alertmanager (print 08).

**Achados no dashboard:** o texto "FORA" aparecia em verde (mapeamento sem cor) e "Repositórios" mostrava um valor por pod. Corrigido: FORA vermelho/NO AR verde e `max(gitea_repositories)`.

**Lição operacional:** a `root` ficou com `selfHeal: false` depois do teste porque o patch de restauração não foi aplicado nela. Sempre confirmar os dois níveis com `kubectl get application root gitea -o custom-columns=...`.

**Notificação no Discord:** o receiver passou a ser um webhook do Discord para alertas `severity=critical` (D22). A URL fica num Secret criado por `scripts/26-alertas-discord.sh` (lida sem eco), montado no Alertmanager com `webhook_url_file`. O Secret precisa existir antes de o Argo aplicar a configuração, senão o pod do Alertmanager fica em `ContainerCreating`.


## 17/12 (noite): todas as interfaces pelo Cloudflare, com falha fechada

- Argo CD, Gitea, Prometheus e Alertmanager entraram no mesmo túnel do Grafana (D21), cada um em `*.luanmoura.com` com um app do Access e a política `so-luan`.
- Uma revisão de segurança automática apontou o risco: Prometheus e Alertmanager não têm login, então um host sem política ficaria aberto. Correção: *Protect with Access* ligado nas 5 rotas (team name + AUD tag), para o `cloudflared` recusar requisição sem token do Access.
- Pegadinhas: faltava a rota do Prometheus (o app do Access existia, então não vazou, mas o host não funcionava); o Argo CD precisa de **No TLS Verify** na rota (certificado interno autoassinado); o botão de cópia do AUD tag copiou um valor errado uma vez (`812892`), por isso conferi cada valor colado contra o do app antes de salvar.
- Verificação sem login: os 5 hosts devolvem 302 para o login do Access.
- Gitea passou a usar `ROOT_URL=https://gitea.luanmoura.com/` (restart rápido).

## 17/12 (noite): Discord confirmado e NetworkPolicy testada

- **Discord:** o Alertmanager (0.35.1) carregou a configuração sem erro, mas nada chegava porque nenhum alerta `critical` tinha disparado (o `Watchdog` não vai ao Discord, por desenho). O `wget` não existe na imagem do Alertmanager; usei o `amtool`. A mensagem `[FIRING:1] TesteDiscord` chegou em ~30 s.
- **NetworkPolicy:** do namespace `default` o acesso ao Gitea deu timeout (bloqueado); do `monitoring` deu `HTTP 200`. O nome resolveu nos dois, então o bloqueio é da política, não de DNS. Detalhes em `docs/evidencias/10-teste-networkpolicy-e-discord.md`.
- **Higiene:** a senha inicial do Argo CD apareceu no chat ao ler o Secret; foi trocada logo em seguida. Lição: ler segredos no terminal, sem colar a saída na conversa.

## 17/12 (noite): pool redimensionado para 2 nós

- Três pontos de tamanhos diferentes: 1 nó (resolvível em minutos), 1 zona (exige cluster regional) e 1 réplica com SQLite (exige PostgreSQL e 2 ou mais réplicas). Só o primeiro dava para fazer com segurança.
- Executado no Cloud Shell: `gcloud container clusters resize f2m-gke --node-pool main --num-nodes 2 --zone southamerica-east1-c`. O segundo nó ficou `Ready` em ~1 min e as 9 Applications continuaram `Synced` e `Healthy`. Isso põe o cluster no que o Terraform já declarava (`node_min_count = 2`); o estado em tempo de execução e o código passam a coincidir.
- Limites ditos honestamente: os pods que já existiam **não foram redistribuídos** (continuam no primeiro nó até serem recriados); a zona e a réplica do Gitea continuam únicas. Em uma sessão nova do Cloud Shell, o `gcloud` pediu o projeto (`gcloud config set project lm-gitea-obs`) e o IP precisou ser reautorizado.

## 18/12 (manhã): branch protegida (parcialmente)

- Criado no GitHub o ruleset **`proteger-main`** (Active, alvo = branch padrão, `main`): **bloqueia force-push e exclusão**. Não exige PR, revisão nem status checks: o Argo CD lê a `main` e eu publico nela direto, então exigir PR quebraria o fluxo de hoje e quem trabalha sozinho não tem revisor.
- **Não testei** com um force-push real: um teste destrutivo na `main` não vale o risco (se a regra falhasse, reescreveria o histórico que o Argo obedece). Verificado apenas na tela: Active, "Applies to 1 target: main", exclusão e force-push marcados.

## 18/12 (meio-dia): backup do Gitea com restore provado

- O cluster já tinha as definições `VolumeSnapshot` (CRDs) mas não a classe; criei `f2m-pd-snapshot` e um snapshot `gitea-snap-18-12` do PVC `gitea-shared-storage` (5Gi): pronto em 45 s, sem parar o Gitea.
- Restore: PVC novo a partir do snapshot, montado só leitura em um pod de teste. Voltaram `gitea.db` (2,1 MB, cabeçalho `SQLite format 3`) e o repositório `demo-observabilidade.git`.
- **Erro meu no teste:** procurei o banco em `/data/gitea/gitea.db`; ele fica em `/data/gitea.db`. Conferi o caminho real antes de concluir que o backup falhava. O `ls --time-style` do BusyBox não existe e derrubou o pod depois de imprimir o resultado.
- **Achado que custaria dinheiro:** o `99-destroy.sh` não apagava snapshots, que são recursos do Google fora do cluster e sobreviveriam ao destroy. Corrigi: apaga os `VolumeSnapshot` antes dos PVCs e lista snapshots órfãos no final.
- Limites: manual, único, mesmo projeto e região, consistente com queda e não com a aplicação, e conferi cabeçalho e arquivos, não `PRAGMA integrity_check` completo. Detalhes em `docs/BACKUP.md`; saída do teste em `docs/evidencias/13-teste-backup-restore.md`.
- Textos que diziam "não há backup" foram ajustados para "snapshot manual com restore provado", sem prometer mais do que existe.
