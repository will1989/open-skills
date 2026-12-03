#!/usr/bin/env bash
# MiniCPM-OCR-1.0 backend. One llama-server per model - llama.cpp binds a
# single model per process, so this is not a preference, it is the only shape.
set -euo pipefail

BIN="${BIN:-${HOME}/llama.cpp/build/bin/llama-server}"
MODEL_DIR="${MODEL_DIR:-${HOME}/models/minicpm-ocr}"
PORT="${PORT:-8080}"
THREADS="${THREADS:-6}"

# GPU build only. The CPU box these defaults came from has none; on the GPU server's
# 4090 this is the whole point. 99 puts every layer in VRAM (the model is ~0.8G)
# and -mmdev cuda keeps the vision projector beside it instead of round-tripping
# to host memory per image. See DEPLOYMENT.md before raising NGPU past what fits.
# Which device this one process runs on is decided per role, so the two models
# can disagree: `hybrid` mode keeps the big OCR model on the GPU and leaves Jev
# on the CPU, because Jev is one short classification at the end of a request
# and giving it VRAM buys nothing a caller can feel. Role-specific variables
# win; GPU/MMDEV/NGPU are the shared fallback that makes cpu/gpu modes one knob.
GPU_FLAGS=()
_gpu="${OCR_GPU:-${GPU:-0}}"
if [ "$_gpu" = "1" ]; then
  GPU_FLAGS=( -ngl "${OCR_NGPU:-${NGPU:-99}}"
              -mmdev "${OCR_MMDEV:-${MMDEV:-cuda}}" --mmproj-offload )
fi

exec "$BIN" \
  -m "${MODEL_DIR}/MiniCPM-OCR-1_0-Q8_0.gguf" \
  --mmproj "${MODEL_DIR}/mmproj-model-f16-4x.gguf" \
  --host "${HOST:-127.0.0.1}" --port "$PORT" \
  -c 8192 -np "${NP:-2}" -cb \
  -t "$THREADS" \
  "${GPU_FLAGS[@]}" \
  --jinja
