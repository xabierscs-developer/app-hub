#!/usr/bin/env bash
# Portable backend/frontend checks. Run with Java 21, Node 24 and Docker available.
set -euo pipefail
GYM_APP_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
GYM_WORKSPACE="$(cd -- "$GYM_APP_DIR/../../.." && pwd)"
python3 "$GYM_APP_DIR/scripts/verify-contracts.py"
(
  cd -- "$GYM_WORKSPACE/mic-gymtrackingai"
  ./mvnw -B verify
)
(
  cd -- "$GYM_WORKSPACE/spa-gymtrackingai"
  npm ci
  npm run check
  if [[ -n "${E2E_BASE_URL:-}" ]]; then
    npm run test:e2e
  fi
)
