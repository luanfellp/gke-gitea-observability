# Encerramento do ambiente

Registro de como o ambiente do teste foi desmontado depois da avaliação, em 18/12/2026.
O repositório continua como documentação do projeto. O ambiente em si não existe mais.

## Resumo

| Item | Estado | Como foi confirmado |
|---|---|---|
| Cluster GKE `f2m-gke` | Destruído | `terraform destroy`: `Destroy complete! Resources: 15 destroyed.` |
| Rede (VPC, sub-rede, NAT) | Destruída | Mesma execução do Terraform |
| Discos de PVC | Nenhum sobrou | `gcloud compute disks list --filter="name~pvc"` vazio |
| Snapshots | Nenhum sobrou | `gcloud compute snapshots list` vazio |
| Clusters e IPs reservados | Nenhum | `gcloud container clusters list` vazio e `gcloud compute addresses list`: 0 itens |
| Bucket do state do Terraform | Apagado | `gcloud storage rm -r`: 22 objetos e o bucket removidos |
| Projeto do Google Cloud | Encerrado | Console: exclusão programada para depois de 17/01/2027 (até lá é recuperável) |
| Túnel e políticas da Cloudflare | Apagados | Feito manualmente no painel |

## Ordem executada

1. `scripts/99-destroy.sh` no Cloud Shell: apagou a Application `root` do Argo CD, tentou apagar snapshots e PVCs.
2. Limpeza manual dos filhos do Argo CD e dos namespaces (ver "O que deu errado").
3. `terraform destroy` concluído (cluster em 5 min 6 s).
4. Conferência de discos, snapshots, clusters e IPs órfãos: tudo vazio.
5. Remoção do bucket do state.
6. Encerramento do projeto no Console do Google Cloud.

## O que deu errado

Três problemas apareceram no destroy. Os três vieram da ordem das operações, e nenhum deixou recurso órfão no final.

1. **Apps filhos do Argo CD continuaram vivos.** Apagar a Application `root` não apagou os filhos (`gitea`, `kube-prometheus-stack`, `loki` etc.), e o `selfHeal` manteve os pods rodando. Os PVCs ficaram em `Terminating`, presos pelos pods que ainda os usavam.
   Correção: apagar as Applications filhas (`kubectl -n argocd delete applications --all`) e depois os namespaces `gitea` e `monitoring`. Os PVs e os discos sumiram sozinhos (política de reclaim `Delete`).
2. **Trava do state do Terraform (`default.tflock`).** Uma execução anterior interrompida deixou a trava. Antes de destravar, foi conferido que não havia Terraform rodando e que o host da trava era o mesmo Cloud Shell; só então foi usado `terraform force-unlock`.
3. **Disco órfão seria cobrado.** Por isso a ordem importa: primeiro os volumes, depois o cluster. Se o cluster fosse destruído antes, os discos dos PVCs ficariam fora do Terraform e continuariam cobrando.

## O que melhorar no script

- Apagar também as Applications filhas do Argo CD antes dos PVCs, ou desligar o `selfHeal` antes.
- Esperar o PVC sumir (`kubectl wait --for=delete`) em vez de seguir com timeout.
- Tratar a trava do state com uma mensagem clara em vez de falhar no Terraform.
- O script nunca tinha sido executado de ponta a ponta antes deste dia. Agora foi.

## Como reconstruir

Tudo está no repositório: infraestrutura em `terraform/`, aplicações em `gitops/` e `argocd/`, passo a passo em `scripts/` e na documentação (`ARQUITETURA.md`, `DECISOES.md`, `BACKUP.md`, `SEGURANCA.md`).
Um novo ambiente exigiria um projeto novo no Google Cloud (o ID `lm-gitea-obs` não pode ser reutilizado), novo bucket de state e novo túnel da Cloudflare.

