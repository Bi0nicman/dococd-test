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
  runner/                                        compose per far girare doco-cd
                                   ▲
doco-cd (poll ogni 60s o webhook) ─┘  git pull → docker compose up dello stack cambiato
```

- **Questo repo è l'unica fonte di verità.** Per sapere cosa gira basta guardare `deploy/`. Il rollback è un `git revert` di un commit `deploy: ...`.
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
6. **Avvia doco-cd** (Docker Desktop):
   ```bash
   cd runner
   cp .env.example .env      # GITHUB_REPO=<owner>/<repo-gitops>
   docker compose up -d
   docker compose logs -f app
   ```
7. Apri http://localhost:8081 (fe-alpha) e http://localhost:8082 (fe-beta). La pagina mostra lo SHA del commit sorgente.

## Esperimenti consigliati

| Prova | Cosa fare | Cosa osservare |
|---|---|---|
| Deploy di un'app | cambia `index.html` in `fe-alpha`, push | commit del bot qui su `deploy/fe-alpha`; dopo ≤60s doco-cd ricrea solo `fe-alpha` |
| Rollback | `git revert <commit deploy>` in questo repo | doco-cd torna allo SHA precedente senza nessuna build |
| Promote concorrente | push in contemporanea su `fe-alpha` e `fe-beta` | i due commit di deploy si serializzano (la CI ha un retry su pull/rebase) |
| Drift | `docker stop` di un container o modifica manuale | cosa fa doco-cd al poll successivo (vedi `reconciliation` nella documentazione) |
| Rimozione | elimina un documento da `.doco-cd.yaml` | se lo stack resta in piedi o viene rimosso (vedi `destroy`) |
| Webhook | esponi `runner` con un tunnel, imposta `WEBHOOK_SECRET`, aggiungi un webhook GitHub **su questo repo** verso `https://<url>/v1/webhook` (`application/json`, solo push) | deploy immediato invece di aspettare il poll |
| Ambienti | file `.doco-cd.<target>.yaml` + `target:` in `POLL_CONFIG` | staging e prod dallo stesso repo GitOps |

Documentazione: https://doco.cd (App-Settings, Deploy-Settings, Poll-Settings, Setup-Webhook).
