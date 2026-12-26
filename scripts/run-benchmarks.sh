#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
if command -v pwsh >/dev/null 2>&1; then
  pwsh -File "$ROOT/scripts/run-benchmarks.ps1"
else
  echo "PowerShell (pwsh) is required to run the benchmark harness on this platform."
  echo "Alternatively run the SQL scripts in /database with sqlcmd against KeyLookupOptimizationDemo."
  exit 1
fi
