#!/usr/bin/env bash
# doctor - find the layer that is actually broken, before guessing at it.
#
# The stack has five layers (weights -> llama-server x2 -> gateway -> UI) and a
# failure in any of them looks the same from the outside: the page shows nothing
# or an error. Checking them in order, top to bottom, and reporting each one
# separately is the whole point. Run this after a deploy and before asking for
# help.
#
#   bash scripts/doctor.sh
#   CJK_FONT_PATH=/path/to.ttc bash scripts/doctor.sh
#
# Exits 0 only when every FAIL is gone. WARNs are survivable but usually mean
# something will bite later (missing font -> every QA score is meaningless).
set -uo pipefail

find_root() {
  local d="$1"
  while [ "$d" != / ] && [ -n "$d" ]; do
    [ -f "$d/task_registry.yaml" ] && { printf '%s' "$d"; return 0; }
    d="$(dirname "$d")"
  done
  return 1
}
ROOT="${ROOT:-$(find_root "$(cd "$(dirname "$0")" && pwd)" || pwd)}"
BIN="${BIN:-${HOME}/llama.cpp/build/bin/llama-server}"
MODEL_DIR="${MODEL_DIR:-${HOME}/models/minicpm-ocr}"
JEV_MODEL_DIR="${JEV_MODEL_DIR:-${HOME}/models/minicpm-ocr-jev}"
OCR_PORT="${OCR_PORT:-8080}"
JEV_PORT="${JEV_PORT:-8081}"
PORT="${PORT:-8000}"

fails=0; warns=0
pass() { printf '  ok   %s\n' "$*"; }
warn() { printf '  warn %s\n' "$*"; warns=$((warns + 1)); }
fail() { printf '  FAIL %s\n' "$*"; fails=$((fails + 1)); }
head() { printf '\n== %s ==\n' "$*"; }

have() { command -v "$1" >/dev/null 2>&1; }
http() { curl -fsS -m "${HTTP_TIMEOUT:-5}" "$@" 2>/dev/null || true; }
listening() {
  have ss && ss -ltn "sport = :$1" 2>/dev/null | grep -q LISTEN && return 0
  have lsof && lsof -nP -iTCP:"$1" -sTCP:LISTEN >/dev/null 2>&1 && return 0
  (echo > "/dev/tcp/127.0.0.1/$1") >/dev/null 2>&1
}

head "host"
OS="$(uname -s)"
case "$OS" in
  Linux*)
    if grep -qi microsoft /proc/version 2>/dev/null; then PLAT="wsl"; else PLAT="linux"; fi ;;
  Darwin*) PLAT="macos" ;;
  MINGW*|MSYS*|CYGWIN*) PLAT="windows" ;;
  *) PLAT="unknown" ;;
esac
printf '  platform %s (%s), cpus %s\n' "$PLAT" "$OS" "$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo '?')"

head "1 - weights"
for spec in "$MODEL_DIR/MiniCPM-OCR-1_0-Q8_0.gguf" "$MODEL_DIR/mmproj-model-f16-4x.gguf" \
            "$JEV_MODEL_DIR/MiniCPM-OCR-Jev-Q8_0.gguf" "$JEV_MODEL_DIR/mmproj-model-f16.gguf"; do
  if [ -s "$spec" ]; then
    pass "$(basename "$spec") $(du -h "$spec" | cut -f1)"
  else
    fail "missing $spec - run scripts/fetch_ocr_weights.sh / fetch_jev_weights.sh"
  fi
done

head "2 - llama-server"
if [ -x "$BIN" ]; then
  pass "$BIN exists"
  ver="$("$BIN" --version 2>&1 | head -3 | tr '\n' ' ')"
  printf '  %s\n' "${ver:-<no version output>}"
  # A CPU-only binary cannot answer GPU=1 no matter what the flags say, and the
  # symptom ("it ignores -ngl and is mysteriously slow") reads like a tuning
  # problem. Say it plainly instead.
  case "$ver" in
    *CUDA*|*cuda*) pass "GPU backends compiled in: CUDA" ;;
    *Vulkan*|*vulkan*) pass "GPU backends compiled in: Vulkan" ;;
    *Metal*|*metal*) pass "GPU backends compiled in: Metal" ;;
    *) warn "no GPU backend named in --version - this build may be CPU-only" ;;
  esac
else
  fail "llama-server not executable at $BIN - set BIN=..."
fi

head "3 - accelerator really visible"
case "$PLAT" in
  linux|wsl|windows)
    if have nvidia-smi && nvidia-smi -L >/dev/null 2>&1; then
      pass "NVIDIA: $(nvidia-smi -L | head -1)"
      nvidia-smi --query-gpu=memory.used,memory.total --format=csv,noheader,nounits 2>/dev/null \
        | awk -F', ' '{printf "  VRAM used %s / %s MB\n", $1, $2}'
    else
      warn "nvidia-smi missing or no GPU visible - cpu mode only"
    fi ;;
  macos)
    if [ -d /System/Library/Frameworks/Metal.framework ]; then
      pass "Metal framework present"
      warn "cannot confirm GPU use from here - look for 'Metal' in $ROOT/logs/ocr-backend.log"
    else fail "no Metal framework - unexpected on macOS" ; fi ;;
esac

head "4 - processes and ports"
for pair in "OCR:$OCR_PORT" "Jev:$JEV_PORT" "gateway:$PORT"; do
  name="${pair%%:*}"; p="${pair##*:}"
  if listening "$p"; then pass "$name listening on :$p"
  else fail "$name not listening on :$p - see $ROOT/logs/*.log or run scripts/start_all.sh"; fi
done

# Listening proved nothing on the 4090 box: a backend that cannot accept a real
# image still listens and still answers /health. Slot count and per-slot context
# are what separate "running" from "able to serve this workload", and both exist
# only when the backend was started with --metrics --slots --props.
for pair in "OCR:$OCR_PORT" "Jev:$JEV_PORT"; do
  name="${pair%%:*}"; p="${pair##*:}"
  listening "$p" || continue
  # Jev answers /health with 200 while being unable to score anything, so this
  # is here to order the layers, not to prove the backend can serve.
  if [ -n "$(http "http://127.0.0.1:$p/health")" ]; then
    pass "$name /health answers"
  else
    fail "$name answers nothing on /health - see $ROOT/logs/*.log"
    continue
  fi
  slots="$(http "http://127.0.0.1:$p/slots")"
  if [ -z "$slots" ]; then
    warn "$name has no /slots - start it with --metrics --slots --props to see slot count and per-slot context"
    continue
  fi
  pass "$name slots: $(printf '%s' "$slots" | tr -cd '"' | wc -c | awk '{print $1/2}') (this is -np)"
  # /props reports n_ctx_slot on new builds, n_ctx on older ones. Per-slot is
  # -c / -np, so a backend can listen happily with 1024 per slot: long documents
  # then truncate with no error, which reads like a model-quality regression.
  # Both keys appear here (n_ctx is the pool, n_ctx_slot the per-slot share) and
  # only the last digits before the next comma belong to the first one matched,
  # so take one line at a time rather than stripping digits from the whole body.
  per="$(http "http://127.0.0.1:$p/props" | tr ',' '\n' \
         | sed -n 's/.*"n_ctx_slot"[[:space:]]*:[[:space:]]*\([0-9]*\).*/\1/p' | head -1)"
  [ -n "$per" ] || per="$(http "http://127.0.0.1:$p/props" | tr ',' '\n' \
         | sed -n 's/.*"n_ctx"[[:space:]]*:[[:space:]]*\([0-9]*\).*/\1/p' | head -1)"
  if [ -n "$per" ] && [ "$per" -lt 4096 ]; then
    fail "$name per-slot context is $per (<4096) - long documents truncate silently; raise -c or lower -np"
  elif [ -n "$per" ]; then
    pass "$name per-slot context $per"
  else
    warn "$name /props gave no context size - check whether --props was passed"
  fi
done
# All ports up plus near-zero VRAM is the "-ngl accepted but ignored" signature:
# flags are in place, nothing got faster, and every check above passes. It is
# only visible here, where both facts are in hand at once.
if have nvidia-smi; then
  used="$(nvidia-smi --query-gpu=memory.used --format=csv,noheader,nounits 2>/dev/null | head -1)"
  if listening "$OCR_PORT" && [ -n "$used" ] && [ "$used" -lt 512 ]; then
    fail "backends listen but only ${used} MB VRAM used - -ngl did not take effect, models are on CPU"
  fi
fi

head "5 - HTTP answers"
ready="$(http "http://127.0.0.1:$PORT/ready")"
if [ -n "$ready" ]; then
  pass "/ready -> $ready"
  case "$ready" in *'"ocr":false'*|*'"ocr": false'*) fail "/ready says the OCR backend is unreachable";; esac
  case "$ready" in *'"jev":false'*|*'"jev": false'*) warn "/ready says Jev is unreachable - results come back degraded";; esac
else
  fail "no answer from GET /ready"
fi
tasks="$(http "http://127.0.0.1:$PORT/tasks")"
if [ -n "$tasks" ]; then
  pass "/tasks -> ${tasks:0:160}"
  case "$tasks" in *business_license*) ;; *) fail "/tasks lacks the expected tasks - is REGISTRY_PATH right?";; esac
else
  fail "no answer from GET /tasks"
fi
ui="$(http -o /dev/null -w '%{http_code}' "http://127.0.0.1:$PORT/")"
[ "$ui" = "200" ] && pass "GET / serves the test bench (200)" \
  || fail "GET / -> '${ui:-no answer}' - the page colleagues open is down"

head "6 - rendering (silently wrong results if broken)"
font="${CJK_FONT_PATH:-}"
if [ -z "$font" ]; then
  case "$PLAT" in
    macos) font="/System/Library/Fonts/PingFang.ttc" ;;
    windows) font="/mnt/c/Windows/Fonts/msyh.ttc" ;;
    *) font="/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc" ;;
  esac
  printf '  (guessing a font path for %s: %s)\n' "$PLAT" "$font"
fi
if [ -f "$font" ]; then
  pass "CJK font found: $font"
else
  warn "CJK font not found at $font - set CJK_FONT_PATH to a real CJK font"
  for cand in /usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc \
              /System/Library/Fonts/PingFang.ttc /mnt/c/Windows/Fonts/msyh.ttc; do
    [ -f "$cand" ] && warn "candidate that does exist: $cand"
  done
fi

head "7 - reachability from colleagues"
self_ip="$(hostname -I 2>/dev/null | awk '{print $1}')"
[ -n "$self_ip" ] && pass "this box $self_ip" || warn "could not determine this box's address"
case "$PLAT" in
  wsl)
    # Everything below runs inside the VM, so it can only check what is visible
    # from here. The three things that actually decide whether a colleague can
    # connect live on the host: the portproxy address, whether it still matches
    # this VM's address, and the firewall rule's RemoteAddress. A stale scope on
    # that rule presents as "works on this box, refused for them" while every
    # check above passes.
    if have netsh.exe || have powershell.exe; then
      # netsh prints "<listen-address> <port> <connect-address> <port>" with no
      # delimiter to anchor on, so match the columns rather than a pattern - a
      # grep for the port number alone also matches the WSL address.
      proxy="$(netsh.exe interface portproxy show all 2>/dev/null | tr -d '\r' \
               | awk -v p="$PORT" '$2 == p || $4 == p' | sed 's/^ *//' || true)"
      if [ -n "$proxy" ]; then
        pass "portproxy: $(printf '%s' "$proxy" | tr -s ' ' | sed 's/^ *//')"
        case "$proxy" in
          *"$self_ip"*) pass "portproxy points at this VM ($self_ip)" ;;
          *) fail "portproxy points elsewhere, this VM is $self_ip - re-run scripts/expose_lan.sh" ;;
        esac
      else
        fail "no portproxy for :$PORT on the host - run scripts/expose_lan.sh"
      fi
      scope="$(powershell.exe -NoProfile -Command \
        "(Get-NetFirewallRule -DisplayName 'MiniCPM-OCR Gateway (TCP $PORT)' -ErrorAction SilentlyContinue | Get-NetFirewallAddressFilter).RemoteAddress" \
        2>/dev/null | tr -d '\r' | grep . || true)"
      if [ -n "$scope" ]; then
        warn "firewall allows only RemoteAddress $scope - anyone outside it gets refused"
      else
        warn "no MiniCPM-OCR firewall rule found on the host - inbound will be dropped"
      fi
    else
      warn "cannot reach netsh/powershell from here - check the portproxy and firewall from the host"
    fi ;;
  *)
    # Binding is what actually decides this. Reading it from `ss` is the direct
    # answer on Linux, but git-bash on Windows has neither ss nor lsof, and there
    # a missing tool must not be reported as "not bound" - so fall back to
    # connecting on the box's own LAN address, which only succeeds when the
    # gateway is on 0.0.0.0.
    if have ss && ss -ltn "sport = :$PORT" 2>/dev/null | grep -q "0.0.0.0:$PORT"; then
      pass "gateway bound on 0.0.0.0"
    elif [ -n "$self_ip" ] && [ "$self_ip" != 127.0.0.1 ] \
         && (echo > "/dev/tcp/$self_ip/$PORT") >/dev/null 2>&1; then
      pass "gateway answers on its LAN address $self_ip"
    elif (echo > "/dev/tcp/127.0.0.1/$PORT") >/dev/null 2>&1; then
      warn "gateway answers on 127.0.0.1 only - remote colleagues will be refused (needs HOST=0.0.0.0)"
    else
      fail "nothing answering on :$PORT"
    fi ;;
esac

printf '\n'
if [ "$fails" -gt 0 ]; then
  printf '%s FAIL, %s warn\n' "$fails" "$warns"
  exit 1
fi
printf 'all checks passed, %s warn\n' "$warns"
