# Teste da NetworkPolicy e da notificação no Discord (17/12/2026)

## NetworkPolicy do namespace `gitea` (default-deny + libera só o `monitoring` na porta 3000)

Origem **default** (deve ser bloqueada):

    kubectl run teste-bloqueado -n default --rm -i --restart=Never --image=curlimages/curl --command -- \
      curl -sS -m 5 -o /dev/null -w "HTTP %{http_code}\n" http://gitea-http.gitea.svc.cluster.local:3000/api/healthz

    curl: (28) Connection timed out after 5003 milliseconds
    HTTP 000

Origem **monitoring** (deve ser permitida):

    kubectl run teste-liberado -n monitoring --rm -i --restart=Never --image=curlimages/curl --command -- \
      curl -sS -m 5 -o /dev/null -w "HTTP %{http_code}\n" http://gitea-http.gitea.svc.cluster.local:3000/api/healthz

    HTTP 200

**Leitura:** o nome resolveu nos dois casos (não é falha de DNS); no `default` os pacotes foram descartados na
porta 3000 (timeout), no `monitoring` a resposta veio. O bloqueio é seletivo, não uma falha de rede.
O aviso `couldn't attach to pod` do segundo teste é só o pod terminar antes de o `kubectl` anexar; o resultado
veio pelos logs.

## Notificação no Discord (Alertmanager, alertas `severity=critical`)

Alerta de teste criado com `amtool` (a imagem do Alertmanager não tem `wget`):

    amtool --alertmanager.url=http://localhost:9093 alert add TesteDiscord severity=critical namespace=monitoring \
      --annotation=summary="Teste de notificacao do Alertmanager"

Mensagem recebida no canal em cerca de 30 s (o `group_wait`):

    [FIRING:1] TesteDiscord monitoring (critical)
    Labels: alertname=TesteDiscord, namespace=monitoring, severity=critical
    Annotations: summary = Teste de notificacao do Alertmanager

A URL do webhook fica no Secret `alertmanager-discord` (criado por `scripts/26-alertas-discord.sh`) e nunca vai ao Git.
