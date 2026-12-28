#!/usr/bin/env sh
# Bootstrap una tantum: un container temporaneo clona questo repo, crea lo stack
# "doco-cd" da doco-cd/compose.yaml (e gli altri stack di .doco-cd.yaml) ed esce.
# Da lì in poi doco-cd gestisce sé stesso come qualsiasi altro stack.
# Lancialo UNA volta per host, poi mai più.
#
# Uso:  ./bootstrap/bootstrap.sh
#       REPO_URL=https://github.com/<owner>/<repo>.git ./bootstrap/bootstrap.sh
# Repo privato:  export GIT_ACCESS_TOKEN=<PAT read-only>  prima di lanciarlo.
set -eu

# Git Bash su Windows riscrive i path che iniziano con "/" (es. /var/run/docker.sock).
# Su Linux/macOS questa variabile non ha effetto.
export MSYS_NO_PATHCONV=1

# Stessa versione di doco-cd/compose.yaml.
IMAGE="ghcr.io/kimdre/doco-cd:0.145.0"
# Deve coincidere con il volume "data" del progetto compose "doco-cd".
DATA_VOLUME="doco-cd_data"
REPO_URL="${REPO_URL:-https://github.com/Bi0nicman/dococd-test.git}"
# Host a cui può essere inviato GIT_ACCESS_TOKEN: quello di REPO_URL.
GIT_AUTH_DOMAINS="${GIT_AUTH_DOMAINS:-"- domains: [github.com]"}"

docker volume create "$DATA_VOLUME" >/dev/null

docker run --rm \
  -v /var/run/docker.sock:/var/run/docker.sock \
  -v "$DATA_VOLUME":/data \
  -e SELF_UPDATE_ENABLED=true \
  -e GIT_ACCESS_TOKEN="${GIT_ACCESS_TOKEN:-}" \
  -e GIT_AUTH_DOMAINS="$GIT_AUTH_DOMAINS" \
  -e GIT_AUTH_ALLOW_ANY_HOST="${GIT_AUTH_ALLOW_ANY_HOST:-false}" \
  -e SOPS_AGE_KEY="${SOPS_AGE_KEY:-}" \
  -e POLL_CONFIG="- url: $REPO_URL
  reference: main" \
  "$IMAGE" apply-self --bootstrap
