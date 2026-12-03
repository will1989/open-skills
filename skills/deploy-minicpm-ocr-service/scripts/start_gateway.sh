#!/usr/bin/env bash
# Start the gateway. The two llama-server processes must already be running:
# the gateway builds its HTTP clients at import but never waits for a backend,
# so a wrong URL here is a request-time failure, not a boot failure. Check
# GET /ready after starting - /health deliberately never touches them.
set -euo pipefail

cd "$(dirname "$0")/.."
export PYTHONPATH="$PWD/src${PYTHONPATH:+:$PYTHONPATH}"
export OCR_BACKEND_URL="${OCR_BACKEND_URL:-http://127.0.0.1:8080}"
export JEV_BACKEND_URL="${JEV_BACKEND_URL:-http://127.0.0.1:8081}"
export REGISTRY_PATH="${REGISTRY_PATH:-$PWD/task_registry.yaml}"

exec python3 -m uvicorn ocr_service.entrypoint:app \
  --host "${HOST:-127.0.0.1}" \
  --port "${PORT:-8000}" \
  --workers 1
