#!/usr/bin/env bash
# Turn "deploy this here" into one concrete env file and one printed plan.
#
# Everything downstream already reads environment variables - the start scripts
# for the device flags, the gateway for URLs, timeouts and the font. So the only
# thing that has to differ between a CPU laptop, a 4090 and a Mac is which
# variables are set. This script decides them and writes them out; it never
# starts anything. Read the output before you run it.
#
#   bash scripts/plan.sh --mode gpu            # write deploy.env, print the plan
#   bash scripts/plan.sh --mode cpu --dry-run  # print only
#   ROOT=/srv/ocr-service bash scripts/plan.sh --mode hybrid
set -uo pipefail

# The script travels with the skill, so its own directory says nothing about
# where the service lives. Walk up looking for the registry - that file is the
# one thing every deployment has in the same place - and fall back to $ROOT,
# then to the working directory.
find_root() {
  local d="$1"
  while [ "$d" != / ] && [ -n "$d" ]; do
    [ -f "$d/task_registry.yaml" ] && { printf '%s' "$d"; return 0; }
    d="$(dirname "$d")"
  done
  return 1
}
ROOT="${ROOT:-$(find_root "$(cd "$(dirname "$0")" && pwd)" || pwd)}"
MODE="auto"
DRY=0
while [ $# -gt 0 ]; do
  case "$1" in
    --mode) MODE="${2:-}"; shift 2 ;;
    --mode=*) MODE="${1#--mode=}"; shift ;;
    --dry-run|--dry) DRY=1; shift ;;
    -h|--help) sed -n '2,20p' "$0"; exit 0 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done

BIN="${BIN:-${HOME}/llama.cpp/build/bin/llama-server}"
ENVFILE="${ENVFILE:-$ROOT/deploy.env}"

die() { echo "plan: $*" >&2; exit 1; }
note() { printf '  %s\n' "$*"; }

# ---------------------------------------------------------------- platform
OS="$(uname -s)"
case "$OS" in
  Linux*)  if grep -qi microsoft /proc/version 2>/dev/null; then PLAT=wsl; else PLAT=linux; fi ;;
  Darwin*) PLAT=macos ;;
  MINGW*|MSYS*|CYGWIN*) PLAT=windows ;;
  *) die "unsupported OS: $OS" ;;
esac
CPUS="$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 4)"

# ------------------------------------------------------------- accelerator
GPU_KIND="none"
GPU_NAME=""
if command -v nvidia-smi >/dev/null 2>&1 && nvidia-smi -L >/dev/null 2>&1; then
  GPU_KIND=cuda
  GPU_NAME="$(nvidia-smi -L 2>/dev/null | head -1 | sed 's/^GPU 0: //')"
  VRAM_MB="$(nvidia-smi --query-gpu=memory.total --format=csv,noheader,nounits 2>/dev/null | head -1)"
elif [ "$PLAT" = macos ] && [ -d /System/Library/Frameworks/Metal.framework ]; then
  GPU_KIND=metal
  GPU_NAME="Apple GPU (Metal)"
  VRAM_MB=""   # unified memory; there is no separate number to read
elif command -v rocm-smi >/dev/null 2>&1; then
  GPU_KIND=hipblas; GPU_NAME="AMD GPU (ROCm)"; VRAM_MB=""
elif command -v vulkaninfo >/dev/null 2>&1; then
  GPU_KIND=vulkan; GPU_NAME="Vulkan device"; VRAM_MB=""
fi

# Whether the *binary* can use the device. A CPU-only llama-server silently
# ignores -ngl, which reads exactly like "the GPU is just not helping". Caught
# here rather than after a two-minute inference that was still on the CPU.
BIN_GPU=""
if [ -x "$BIN" ]; then
  ver="$("$BIN" --version 2>&1 || true)"
  case "$ver" in
    *CUDA*|*cuda*) BIN_GPU="cuda" ;;
    *Metal*|*metal*) BIN_GPU="metal" ;;
    *Vulkan*|*vulkan*) BIN_GPU="vulkan" ;;
    *HIP*|*hip*) BIN_GPU="hipblas" ;;
  esac
fi

# ------------------------------------------------------------ mode choice
# auto: use the GPU when both the device and the binary can do it.
case "$MODE" in
  auto)
    if [ "$GPU_KIND" = none ]; then MODE=cpu
    elif [ -n "$BIN_GPU" ] && [ "$BIN_GPU" != "$GPU_KIND" ]; then
      note "device is $GPU_KIND but $BIN was built for $BIN_GPU"
      MODE=cpu
    else MODE=gpu
    fi ;;
  cpu|gpu|hybrid) ;;
  *) die "MODE must be auto|cpu|gpu|hybrid (got '$MODE')" ;;
esac

if [ "$MODE" != cpu ] && [ "$GPU_KIND" = none ]; then
  die "mode '$MODE' asked for but no accelerator found - use --mode cpu, or install the driver ($(basename "$0") cannot do that for you)"
fi
if [ "$MODE" != cpu ] && [ ! -x "$BIN" ]; then
  die "mode '$MODE' needs a GPU-enabled llama-server and none was found at $BIN"
fi
if [ "$MODE" != cpu ] && [ -z "$BIN_GPU" ] && [ -x "$BIN" ]; then
  note "WARNING: $BIN does not name any GPU backend in --version."
  note "         It may be a CPU build. GPU=1 would be ignored and you would"
  note "         get CPU speed while believing otherwise. Check references/<os>.md."
fi

# Per-model device. hybrid keeps the big model on the accelerator and leaves the
# QA model on the CPU: Jev answers one short classification per request, so VRAM
# spent on it buys a caller nothing on a box where VRAM is the constraint.
MMDEV="$GPU_KIND"
[ "$GPU_KIND" = none ] && MMDEV=cuda   # never read: no GPU means no GPU flags
OCR_GPU=0; JEV_GPU=0
case "$MODE" in
  gpu)    OCR_GPU=1; JEV_GPU=1 ;;
  hybrid) OCR_GPU=1; JEV_GPU=0 ;;
  cpu)    OCR_GPU=0; JEV_GPU=0 ;;
esac

# Threads only matter for whatever stays on the CPU. Giving all cores to the
# sampler threads of a fully-offloaded model slows it down; giving one core to a
# CPU-only model makes it crawl.
if [ "$PLAT" = macos ]; then THREADS="$(("$CPUS" > 8 ? 8 : "$CPUS"))"
elif [ "$MODE" = cpu ]; then THREADS="$CPUS"
else THREADS="$(("$CPUS" > 16 ? 8 : ("$CPUS" / 2 > 2 ? "$CPUS" / 2 : 2)))" 2>/dev/null || THREADS=4
fi

# Both models offloaded need room for weights plus KV cache. Under ~8 GB the
# honest answer is hybrid, not "gpu and hope".
GPU_LAYERS=99
if [ -n "${VRAM_MB:-}" ] && [ "$VRAM_MB" -lt 8192 ] && [ "$MODE" = gpu ]; then
  note "WARNING: only ${VRAM_MB} MB VRAM. Two offloaded models may not fit;"
  note "         consider --mode hybrid. Keeping -ngl 99 as asked."
fi

# Font: without a real CJK font the QA render is blank boxes and every score is
# nonsense while looking like a number. Per-OS defaults, verified below.
case "$PLAT" in
  macos)   FONT_CANDIDATES="/System/Library/Fonts/PingFang.ttc /System/Library/Fonts/STHeiti Light.ttc /Library/Fonts/Arial Unicode.ttf" ;;
  # Inside WSL the Linux path is listed first on purpose: it is the native
  # filesystem, where the Windows one is a 9p mount that PIL reads slowly.
  wsl|windows) FONT_CANDIDATES="/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc /mnt/c/Windows/Fonts/msyh.ttc C:/Windows/Fonts/msyh.ttc" ;;
  *) FONT_CANDIDATES="/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc /usr/share/fonts/truetype/noto/NotoSansCJK-Regular.ttc /usr/share/fonts/opentype/noto/NotoSansCJKsc-Regular.otf" ;;
esac
CJK_FONT_PATH="${CJK_FONT_PATH:-}"
if [ -z "$CJK_FONT_PATH" ]; then
  for c in $FONT_CANDIDATES; do [ -f "$c" ] && { CJK_FONT_PATH="$c"; break; }; done
fi

MODEL_DIR="${MODEL_DIR:-${HOME}/models/minicpm-ocr}"
JEV_MODEL_DIR="${JEV_MODEL_DIR:-${HOME}/models/minicpm-ocr-jev}"

# ------------------------------------------------------------------ report
printf 'plan: %s\n' "$ROOT"
printf '  platform      %s (cpus %s)\n' "$PLAT" "$CPUS"
printf '  accelerator   %s%s\n' "$GPU_KIND" "${GPU_NAME:+ - $GPU_NAME}${VRAM_MB:+ (${VRAM_MB} MB)}"
printf '  binary        %s%s\n' "$BIN" "$([ -x "$BIN" ] && echo '' || echo ' (NOT FOUND)')"
printf '  mode          %s -> OCR_GPU=%s JEV_GPU=%s (-mmdev %s)\n' \
  "$MODE" "$OCR_GPU" "$JEV_GPU" "$MMDEV"
printf '  threads       %s\n' "$THREADS"
printf '  cjk font      %s\n' "${CJK_FONT_PATH:-NOT FOUND - set CJK_FONT_PATH}"

missing=0
for f in "$MODEL_DIR/MiniCPM-OCR-1_0-Q8_0.gguf" "$MODEL_DIR/mmproj-model-f16-4x.gguf" \
         "$JEV_MODEL_DIR/MiniCPM-OCR-Jev-Q8_0.gguf" "$JEV_MODEL_DIR/mmproj-model-f16.gguf"; do
  [ -s "$f" ] || { note "missing weight: $f"; missing=$((missing+1)); }
done
[ "$missing" -gt 0 ] && note "-> run scripts/fetch_ocr_weights.sh and scripts/fetch_jev_weights.sh first"
[ -z "$CJK_FONT_PATH" ] && note "-> install a CJK font, then set CJK_FONT_PATH (QA scores are garbage without it)"

# -------------------------------------------------------------------- write
cat >"$ENVFILE" <<EOF
# Generated by scripts/plan.sh --mode $MODE on $PLAT. Sourced by every start
# script; edit and re-run rather than hand-patching command lines.
export ROOT="$ROOT"
export BIN="$BIN"
export MODEL_DIR="$MODEL_DIR"
export JEV_MODEL_DIR="$JEV_MODEL_DIR"

# mode: $MODE
export OCR_GPU=$OCR_GPU
export JEV_GPU=$JEV_GPU
export MMDEV="$MMDEV"
export NGPU=$GPU_LAYERS
export THREADS=$THREADS

export PORT=8000
export OCR_PORT=8080
export JEV_PORT=8081
# HOST is deliberately absent. Only the gateway must bind 0.0.0.0 - start_all.sh
# passes it to the gateway alone - and exporting it here would put both model
# servers on every interface too, which nothing needs and no firewall rule here
# covers.
export CJK_FONT_PATH="${CJK_FONT_PATH:-}"
EOF

if [ "$DRY" = 1 ]; then
  printf '  (dry run - nothing written)\n'
else
  printf '  wrote %s\n' "$ENVFILE"
  printf '\nnext:\n'
  printf '  . %s\n' "$ENVFILE"
  printf '  bash "$ROOT/scripts/start_all.sh"\n'
  printf '  bash scripts/doctor.sh\n'
fi
