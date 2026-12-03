#!/usr/bin/env bash
# Bring the whole service up in one shot, from a cold distro or from a box where
# some of it is already running. This is what the Windows logon task calls.
#
# Order matters and is enforced by waiting: llama-server writes nothing useful
# until the model is in memory, and "process exists" tells you nothing - a server
# still loading answers on the port but cannot serve. So each stage blocks on its
# own HTTP probe before the next one starts.
#
# Every stage is idempotent. Re-running this is the supported way to recover a
# half-started box, not a mistake: a backend already listening is left alone, and
# anything else is (re)started.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
LOG_DIR="${LOG_DIR:-$ROOT/logs}"
OCR_PORT="${OCR_PORT:-8080}"
JEV_PORT="${JEV_PORT:-8081}"
PORT="${PORT:-8000}"

# How long to give each model server to load before calling it broken. Two Q8
# models of a few GB each off the Windows filesystem on this box measured ~50 s;
# anything past six minutes means it is stuck, not slow.
LOAD_TIMEOUT_S="${LOAD_TIMEOUT_S:-360}"

mkdir -p "$LOG_DIR"

log() { echo "[$(date +%H:%M:%S)] $*"; }

listening() {
  # Three ways because this now runs on Linux, macOS and WSL: `ss` is the only
  # one that is always right on Linux and never present on macOS, and without a
  # working check every re-run relaunches a backend that is already up and the
  # two fight over the port until one dies.
  if command -v ss >/dev/null 2>&1; then
    ss -ltn "sport = :$1" 2>/dev/null | grep -q LISTEN && return 0
  fi
  if command -v lsof >/dev/null 2>&1; then
    lsof -nP -iTCP:"$1" -sTCP:LISTEN >/dev/null 2>&1 && return 0
  fi
  (exec 3<>"/dev/tcp/127.0.0.1/$1") >/dev/null 2>&1
}

wait_up() {
  # $1 port, $2 path -> block until it answers, or the budget runs out.
  local port="$1" path="$2" deadline=$((SECONDS + LOAD_TIMEOUT_S))
  while [ "$SECONDS" -lt "$deadline" ]; do
    if curl -fsS -m 3 -o /dev/null "http://127.0.0.1:$port$path" 2>/dev/null; then
      return 0
    fi
    sleep 2
  done
  return 1
}

launch() {
  # $1 name, $2 log path, $3.. command. setsid puts the child in its own session
  # so the scheduled task's session ending cannot take the service with it -
  # that is the usual way a job started at logon silently dies.
  local name="$1" log="$LOG_DIR/$2.log"; shift 2
  # macOS has no setsid, and the job of detaching is the same: without it the
  # child dies with whatever session started it (a launchd agent, a scheduled
  # task, an ssh login), which is the most common way this service silently
  # disappears.
  if command -v setsid >/dev/null 2>&1; then
    setsid nohup "$@" >>"$log" 2>&1 &
  else
    nohup "$@" >>"$log" 2>&1 &
  fi
  log "$name starting (log: $log)"
}

log "== MiniCPM-OCR 服务启动 =="

if listening "$OCR_PORT"; then
  log "OCR backend already listening on $OCR_PORT - leaving it alone"
else
  # PORT is passed explicitly because every start script defaults it, and this
  # one would inherit the gateway's 8000 otherwise.
  launch ocr-backend ocr-backend env PORT="$OCR_PORT" bash "$ROOT/scripts/start_ocr_server.sh"
fi

if listening "$JEV_PORT"; then
  log "Jev backend already listening on $JEV_PORT - leaving it alone"
else
  launch jev-backend jev-backend env PORT="$JEV_PORT" bash "$ROOT/scripts/start_jev_server.sh"
fi

log "waiting for the backends to load models (up to ${LOAD_TIMEOUT_S}s each)"
if ! wait_up "$OCR_PORT" /health; then
  echo "OCR backend did not answer on :$OCR_PORT/health - see $LOG_DIR/ocr-backend.log" >&2
  exit 1
fi
log "OCR backend up"
if ! wait_up "$JEV_PORT" /health; then
  echo "Jev backend did not answer on :$JEV_PORT/health - see $LOG_DIR/jev-backend.log" >&2
  exit 1
fi
log "Jev backend up"

# Restart the gateway unconditionally when something already holds the port.
# Unlike the models it starts in about a second, so discarding an old instance
# costs nothing, and it is the only way this script can pick up a code change
# without someone first remembering to kill a process.
if listening "$PORT"; then
  log "something already on :$PORT - restarting it"
  pkill -f "ocr_service.entrypoint:app" 2>/dev/null || true
  sleep 2
fi

# HOST must be 0.0.0.0, not the 127.0.0.1 that start_gateway.sh defaults to:
# requests arrive through the Windows portproxy, which is not a local caller.
launch gateway gateway env PORT="$PORT" HOST=0.0.0.0 bash "$ROOT/scripts/start_gateway.sh"

if ! wait_up "$PORT" /ready; then
  echo "gateway did not answer on :$PORT/ready - see $LOG_DIR/gateway.log" >&2
  exit 1
fi
log "gateway up"

log "gateway up"

# Publishing to the LAN is Windows-only: WSL sits behind the host's NAT, so it
# needs a portproxy, and macOS/Linux boxes just bind 0.0.0.0 and are done.
case "$(uname -s)" in
  Linux*)
    if grep -qi microsoft /proc/version 2>/dev/null && command -v netsh.exe >/dev/null 2>&1; then
      "$ROOT/scripts/expose_lan.sh" || echo "warning: LAN publish failed - reachable inside WSL only" >&2
    fi ;;
  MINGW*|MSYS*|CYGWIN*)
    "$ROOT/scripts/expose_lan.sh" || echo "warning: LAN publish failed" >&2 ;;
esac

log "== 启动完成 =="
curl -fsS "http://127.0.0.1:$PORT/ready" && echo
