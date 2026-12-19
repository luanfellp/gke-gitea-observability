# Teste de backup e restore do Gitea (18/12/2026)

Snapshot (Cloud Shell):

    kubectl -n gitea wait --for=jsonpath='{.status.readyToUse}'=true volumesnapshot/gitea-snap-18-12 --timeout=300s
    NAME               READYTOUSE   SOURCEPVC              RESTORESIZE   SNAPSHOTCLASS     CREATIONTIME   AGE
    gitea-snap-18-12   true         gitea-shared-storage   5Gi           f2m-pd-snapshot   45s            48s

Restore em volume separado (PVC `gitea-restore-teste` criado do snapshot, montado só leitura em um pod de teste):

    == banco
    -rw-rw-r--    1 1000     1000       2183168 Dec 18 01:11 /data/gitea.db
    == cabecalho (deve dizer SQLite format 3)
    SQLite format 3
    == repositorios restaurados
    /data/git/gitea-repositories/gitea_admin/demo-observabilidade.git

Leitura: o banco e o repositório de demonstração voltaram no volume restaurado. A conferência foi de cabeçalho e de arquivos,
não de integridade completa do SQLite (a imagem de teste não tem `sqlite3`). Detalhes e limites em `docs/BACKUP.md`.
