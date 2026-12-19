# Backup do Gitea (snapshot do disco) e restore

**Estado honesto (18/12/2026):** existe um backup **manual**, feito uma vez, com restore **provado** em um volume separado. Não é agendado, não sai do projeto nem da região, e é **consistente com queda, não com a aplicação**. O que isso significa e o que falta está na seção final.

## O que foi feito

O disco do Gitea é o PVC `gitea-shared-storage` (5Gi, `standard-rwo`). O GKE traz as definições de snapshot instaladas (CRDs `VolumeSnapshot`), mas não traz a classe; eu a criei:

```yaml
apiVersion: snapshot.storage.k8s.io/v1
kind: VolumeSnapshotClass
metadata:
  name: f2m-pd-snapshot
driver: pd.csi.storage.gke.io
deletionPolicy: Delete   # apagar o VolumeSnapshot apaga a cópia no Google (evita snapshot órfão depois do destroy)
```

```yaml
apiVersion: snapshot.storage.k8s.io/v1
kind: VolumeSnapshot
metadata:
  name: gitea-snap-18-12
  namespace: gitea
spec:
  volumeSnapshotClassName: f2m-pd-snapshot
  source:
    persistentVolumeClaimName: gitea-shared-storage
```

O snapshot ficou `READYTOUSE: true` em 45 segundos, sem parar o Gitea.

## Restore (provado)

Um PVC novo foi criado a partir do snapshot (`dataSource` com `kind: VolumeSnapshot`) e montado **só para leitura** em um pod de teste, sem tocar no volume do Gitea:

```yaml
spec:
  storageClassName: standard-rwo
  dataSource: { name: gitea-snap-18-12, kind: VolumeSnapshot, apiGroup: snapshot.storage.k8s.io }
  accessModes: [ReadWriteOnce]
  resources: { requests: { storage: 5Gi } }
```

Resultado observado no volume restaurado:

- `/data/gitea.db`: 2.183.168 bytes, cabeçalho **`SQLite format 3`**;
- `/data/git/gitea-repositories/gitea_admin/demo-observabilidade.git`: o repositório de demonstração voltou;
- a estrutura do Gitea (`ssh`, `jwt`, `avatars`, `queues` etc.) está presente.

Depois do teste, o pod e o PVC de teste foram apagados. O snapshot ficou.

## O que eu errei no teste (e corrigi)

Na primeira verificação, procurei o banco em `/data/gitea/gitea.db`; ele fica na raiz do volume, `/data/gitea.db`. O backup estava certo e o meu teste estava errado: conferi o caminho real antes de concluir qualquer coisa. O `ls --time-style` do BusyBox também não existe e fez o pod terminar com erro depois de imprimir o resultado.

## Limites (assumidos, não escondidos)

- **Consistente com queda, não com a aplicação.** O snapshot foi tirado com o Gitea rodando. O SQLite se recupera de uma queda (é como puxar o cabo da tomada), mas o certo em produção é pausar a escrita ou usar o dump do próprio Gitea, e conferir a integridade com `PRAGMA integrity_check` (o pod de teste só conferiu o cabeçalho; a imagem dele não tem `sqlite3`).
- **Manual e único.** Não há agendamento nem retenção. Em produção: `CronJob` ou GKE Backup, com política de retenção.
- **Mesmo projeto e mesma região.** Se a conta ou o projeto forem perdidos, o backup vai junto. Em produção: cópia para outro projeto ou região.
- **Não prova restore completo da aplicação.** Provei que o **volume** volta com banco e repositórios; não subi um Gitea inteiro em cima dele.
- **Limpeza:** o `scripts/99-destroy.sh` apaga os `VolumeSnapshot` antes dos PVCs e lista snapshots órfãos no final. Sem isso o snapshot sobreviveria ao destroy e continuaria cobrando.
