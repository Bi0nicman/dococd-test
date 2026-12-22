# dococd-gitops-test

Repo **GitOps** di prova per capire come [doco-cd](https://github.com/kimdre/doco-cd) si inserisce in un flusso GitOps.
Non contiene codice applicativo. Descrive *cosa deve girare*, e doco-cd lo applica.

## I tre repo

```
fe-alpha  (app)    codice + Dockerfile + CI ──┐  build → ghcr.io/<owner>/fe-alpha:<sha>
fe-beta   (app)    codice + Dockerfile + CI ──┤  build → ghcr.io/<owner>/fe-beta:<sha>
                                              │  promote: commit del nuovo tag qui ▼
dococd-gitops-test (questo)                   │
  .doco-cd.yaml            ◄──────────────────┘  quali stack esistono
  deploy/fe-alpha/compose.yaml                   immagine fissata a un tag preciso
  deploy/fe-beta/compose.yaml
  deploy/doco-cd/compose.yaml                    doco-cd stesso (si aggiorna da qui)
  bootstrap/bootstrap.sh                         primo avvio, una volta per host
                                   ▲
doco-cd (poll ogni 60s o webhook) ─┘  git pull → docker compose up dello stack cambiato
```

- **Questo repo è l'unica fonte di verità.** Per sapere cosa gira basta guardare `deploy/`, compresa la versione di doco-cd. Il rollback è un `git revert` di un commit `deploy: ...`.
- **doco-cd si aggiorna da solo** ([opzione self-updating](https://doco.cd/latest/Advanced/Self-Updating/)). Il suo stack è elencato in `.doco-cd.yaml` come quello delle app. Per cambiarne la versione si fa un commit, non si entra sul server. Il bootstrap serve solo a creare il primo container.
- **doco-cd legge solo questo repo.** Non sa nulla dei repo app e non builda nulla: fa pull dal registry e riconcilia con `docker compose`. È un modello *pull*: la CI non ha accesso ai server.
- **I repo app non sanno nulla di doco-cd.** Sanno solo buildarsi e quale file aggiornare qui. Ogni commit di deploy contiene il link al commit sorgente.

## Setup

1. **Pusha questo repo** su GitHub:
   ```bash
   git remote add origin https://github.com/<owner>/<repo-gitops>.git
   git push -u origin main
   ```
2. **Crea un fine-grained PAT** (*Settings → Developer settings → Fine-grained tokens*), con accesso al solo repo GitOps e permesso *Contents: Read and write*.
3. **In ognuno dei repo `fe-alpha` e `fe-beta`** (*Settings → Secrets and variables → Actions*):
   - Variable `GITOPS_REPO` = `<owner>/<repo-gitops>`
   - Secret `GITOPS_TOKEN` = il PAT
4. **Pusha i repo app.** Il push su `main` lancia la CI, che builda e sostituisce `CHANGE_ME` in `deploy/<app>/compose.yaml`.
5. **Rendi pubblici i package GHCR** `fe-alpha` e `fe-beta` (*profilo → Packages → package → Package settings*), oppure configura le credenziali del registry su doco-cd.
6. **Controlla l'URL del repo** in `deploy/doco-cd/compose.yaml` (`POLL_CONFIG`) e in `bootstrap/bootstrap.sh` (`REPO_URL`), poi pusha.
   Repo privato: segui i commenti in `deploy/doco-cd/compose.yaml` (token in un file sull'host, montato come secret) ed esporta `GIT_ACCESS_TOKEN` prima del bootstrap.
7. **Bootstrap di doco-cd**, una sola volta per host (Docker Desktop + Git Bash, o Linux):
   ```bash
   ./bootstrap/bootstrap.sh
   docker ps                                   # doco-cd-doco-cd-1, fe-alpha, fe-beta
   docker logs -f doco-cd-doco-cd-1            # "polling repository" → "job completed successfully"
   ```
   Il container temporaneo clona il repo, crea gli stack ed esce. **Non rilanciarlo**: da qui in poi doco-cd gestisce sé stesso.
   Se avevi la vecchia installazione standalone (`runner/`, container `doco-cd`), rimuovila prima: `docker rm -f doco-cd`. Due istanze sugli stessi stack si contenderebbero i container. Poi, se vuoi, `docker volume rm runner_data`.
8. Apri http://localhost:8081 (fe-alpha) e http://localhost:8082 (fe-beta). La pagina mostra lo SHA del commit sorgente.

## Esperimenti consigliati

| Prova | Cosa fare | Cosa osservare |
|---|---|---|
| Deploy di un'app | cambia `index.html` in `fe-alpha`, push | commit del bot qui su `deploy/fe-alpha`; dopo ≤60s doco-cd ricrea solo `fe-alpha` |
| Rollback | `git revert <commit deploy>` in questo repo | doco-cd torna allo SHA precedente senza nessuna build |
| Promote concorrente | push in contemporanea su `fe-alpha` e `fe-beta` | i due commit di deploy si serializzano (la CI ha un retry su pull/rebase) |
| Drift | `docker stop` di un container o modifica manuale | cosa fa doco-cd al poll successivo (vedi `reconciliation` nella documentazione) |
| Rimozione | elimina un documento da `.doco-cd.yaml` | se lo stack resta in piedi o viene rimosso (vedi `destroy`) |
| Upgrade di doco-cd | cambia tag + digest dell'immagine in `deploy/doco-cd/compose.yaml` e in `bootstrap/bootstrap.sh`, push | parte un secondo container doco-cd, diventa healthy, il vecchio viene rimosso (`docker ps` durante il poll) |
| Rollback di doco-cd | `git revert` del commit di upgrade | stesso scambio, verso la versione precedente |
| Upgrade fallito | in `deploy/doco-cd/compose.yaml` aggiungi alla healthcheck `test: ["CMD", "false"]` e cambia un'env qualsiasi, push | doco-cd tiene la versione attuale e non riprova finché non arriva un nuovo commit |
| Webhook | imposta `WEBHOOK_SECRET_FILE` ed esponi doco-cd con un tunnel/reverse proxy **sulla stessa rete Docker** (aggiungere una porta host fa passare lo scambio alla strategia `applier`, con un breve restart). Aggiungi un webhook GitHub **su questo repo** verso `https://<url>/v1/webhook` (`application/json`, solo push) | deploy immediato invece di aspettare il poll |
| Ambienti | file `.doco-cd.<target>.yaml` + `target:` in `POLL_CONFIG` | staging e prod dallo stesso repo GitOps |

Documentazione: https://doco.cd (App-Settings, Deploy-Settings, Poll-Settings, Setup-Webhook).
