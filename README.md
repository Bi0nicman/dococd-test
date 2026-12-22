# dococd-gitops-test

Repo di prova per capire come [doco-cd](https://github.com/kimdre/doco-cd) si inserisce in un flusso GitOps.
Contiene due frontend di test (`fe-alpha` e `fe-beta`): sono pagine statiche servite da nginx.

## Struttura

```
apps/                     codice sorgente (quello che cambiano gli sviluppatori)
  fe-alpha/  Dockerfile + index.html
  fe-beta/   Dockerfile + index.html
deploy/                   stato desiderato (quello che legge doco-cd)
  fe-alpha/compose.yaml   immagine fissata a ghcr.io/<owner>/fe-alpha:<sha>
  fe-beta/compose.yaml
.doco-cd.yaml             dice a doco-cd quali stack esistono (uno per app)
.github/workflows/        CI: build, push su GHCR, poi promote (commit del nuovo tag)
runner/                   compose per far girare doco-cd sull'host di deploy
```

## Flusso

```
dev push su apps/fe-alpha ──► GitHub Actions
                               ├─ build + push ghcr.io/<owner>/fe-alpha:<sha>
                               └─ commit "deploy: fe-alpha -> <sha>" in deploy/fe-alpha/compose.yaml
                                                     │
doco-cd (poll ogni 60s o webhook) ◄──────────────────┘
   └─ git pull ► legge .doco-cd.yaml ► docker compose up per lo stack cambiato
```

- **Git è l'unica fonte di verità.** Per sapere cosa gira basta guardare `deploy/`. Per fare rollback basta un `git revert` del commit di deploy.
- **doco-cd non builda nulla.** Fa pull dal registry e riconcilia con `docker compose` sull'host in cui gira. È un modello *pull*: la CI non ha accesso SSH ai server.
- Un push su `fe-beta` aggiorna solo `deploy/fe-beta`, quindi viene ricreato solo lo stack `fe-beta`.

## Setup

1. **Crea il repo su GitHub** (es. `dococd-gitops-test`, pubblico per semplificare il test) e fai push:
   ```bash
   git remote add origin https://github.com/<owner>/dococd-gitops-test.git
   git push -u origin main
   ```
   Il push lancia il workflow, che builda entrambe le app e sostituisce `CHANGE_ME` in `deploy/*/compose.yaml`.
   Se il primo push non tocca `apps/`, lancialo a mano: *Actions → build-and-promote → Run workflow*.
2. **Rendi pubblici i package GHCR** (`fe-alpha` e `fe-beta`): *profilo → Packages → package → Package settings → Change visibility*.
   In alternativa, configura le credenziali del registry su doco-cd.
3. **Avvia doco-cd** in locale con Docker Desktop:
   ```bash
   cd runner
   cp .env.example .env      # imposta GITHUB_REPO=<owner>/dococd-gitops-test
   docker compose up -d
   docker compose logs -f app
   ```
4. Controlla: http://localhost:8081 (fe-alpha) e http://localhost:8082 (fe-beta). La pagina mostra lo SHA del commit.

## Esperimenti consigliati

| Prova | Cosa fare | Cosa osservare |
|---|---|---|
| Deploy di un'app | cambia il messaggio in `apps/fe-alpha/index.html`, push | commit del bot su `deploy/fe-alpha`; dopo ≤60s doco-cd ricrea solo `fe-alpha` |
| Rollback | `git revert <commit di deploy>`, push | doco-cd torna allo SHA precedente senza nessuna build |
| Drift | `docker stop fe-alpha-web-1` oppure modifiche a mano | cosa fa doco-cd al poll successivo (vedi `reconciliation` nella documentazione) |
| Rimozione | elimina un documento da `.doco-cd.yaml` | se lo stack resta in piedi o viene rimosso (vedi `destroy` nella documentazione) |
| Webhook | esponi `runner` con un tunnel (es. cloudflared/ngrok), imposta `WEBHOOK_SECRET`, aggiungi un webhook GitHub su `https://<url>/v1/webhook` (content type `application/json`, solo push) | deploy immediato invece di aspettare il poll |
| Ambienti | file `.doco-cd.<target>.yaml` + `target:` in `POLL_CONFIG` | staging e prod dallo stesso repo |

Documentazione: https://doco.cd (App-Settings, Deploy-Settings, Poll-Settings, Setup-Webhook).
