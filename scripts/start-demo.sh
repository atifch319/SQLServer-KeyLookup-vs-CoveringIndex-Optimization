#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

if [[ ! -f .env ]]; then
  cp .env.example .env
  echo "Created .env from .env.example. Edit MSSQL_SA_PASSWORD before using this in a shared environment."
fi

set -a
# shellcheck disable=SC1091
source .env
set +a

docker compose up -d

PORT="${SQLSERVER_HOST_PORT:-14335}"
for i in $(seq 1 60); do
  STATUS="$(docker inspect keylookup-sqlserver-2025 --format '{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}')"
  echo "Container health: ${STATUS}"
  if [[ "$STATUS" == "healthy" ]]; then
    break
  fi
  sleep 3
done

sqlcmd -S "localhost,${PORT}" -U sa -P "${MSSQL_SA_PASSWORD}" -C -b -Q "SELECT @@VERSION;"
echo "SQL Server 2025 is reachable on localhost,${PORT}."
echo "Next: ./scripts/run-benchmarks.sh"
