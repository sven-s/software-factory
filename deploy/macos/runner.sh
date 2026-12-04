#!/bin/bash
# Umgebung der Software Factory unter macOS (läuft als Benutzer factory).
#   runner.sh            → wartet auf Docker (Colima) und startet den Runner (so ruft launchd ihn auf)
#   runner.sh <befehl…>  → führt einen Befehl mit derselben Umgebung aus (z. B. gh, docker, add-repo.sh)
# Pfade lassen sich per Umgebungsvariable überschreiben, nichts davon steht im Runner-Code.
set -euo pipefail
export HOME="${HOME_OVERRIDE:-/Users/factory}"
export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
FACTORY_DIR="${FACTORY_DIR:-$(cd "$(dirname "$0")/../.." && pwd)}"
DATA="${FACTORY_DATA:-/usr/local/var/software-factory}"
SECRETS="${FACTORY_SECRETS:-/usr/local/etc/software-factory/secrets.env}"
export FACTORY_CONFIG="${FACTORY_CONFIG:-/usr/local/etc/software-factory/config.json}"
export FACTORY_METRICS="${FACTORY_METRICS:-$DATA/metrics.jsonl}"
# Die Caddyfile muss in der Colima-VM sichtbar sein: Datenordner ist gemountet, /usr/local/etc bewusst nicht
export FACTORY_CADDYFILE="${FACTORY_CADDYFILE:-$DATA/Caddyfile}"
export DOCKER_HOST="${DOCKER_HOST:-unix://$HOME/.colima/default/docker.sock}"

# secrets.env zeilenweise als KEY=VALUE lesen, nie ausführen (Leerzeichen um "=" und am Ende werden ignoriert)
re='^[[:space:]]*([A-Za-z_][A-Za-z0-9_]*)[[:space:]]*=[[:space:]]*(.*)$'
while IFS= read -r line || [ -n "$line" ]; do
  line="${line%$'\r'}"
  case "$line" in ''|'#'*) continue ;; esac
  if [[ "$line" =~ $re ]]; then
    val="${BASH_REMATCH[2]}"; val="${val%"${val##*[![:space:]]}"}"
    export "${BASH_REMATCH[1]}=$val"
  else
    echo "secrets.env: Zeile ohne KEY=VALUE ignoriert" >&2
  fi
done < "$SECRETS"

cd "$FACTORY_DIR"
if [ $# -gt 0 ]; then exec "$@"; fi

# Dienst: erst starten, wenn Colima/Docker bereit ist
n=0
until docker info >/dev/null 2>&1; do
  [ $((n % 12)) -eq 0 ] && echo "{\"t\":\"$(date -u +%FT%TZ)\",\"event\":\"runner:waiting-for-docker\"}"
  n=$((n + 1)); sleep 5
done
exec bun run "$FACTORY_DIR/runner/main.ts"
