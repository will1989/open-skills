#!/usr/bin/env bash
# MiniCPM-OCR-Jev backend: the QA model that scores whether a transcription
# matches the photograph. Same one-process-per-model rule as the OCR backend.
#
# -np 1 and the small -b/-ub are deliberate: every request here is a single
# short classification, so there is nothing to batch and nothing to interleave.
# Raising them buys nothing and costs VRAM.
set -euo pipefail

BIN="${BIN:-${HOME}/llama.cpp/build/bin/llama-server}"
MODEL_DIR="${MODEL_DIR:-${HOME}/models/minicpm-ocr-jev}"
PORT="${PORT:-8081}"
THREADS="${THREADS:-6}"

GPU_FLAGS=()
_gpu="${JEV_GPU:-${GPU:-0}}"
if [ "$_gpu" = "1" ]; then
  GPU_FLAGS=( -ngl "${JEV_NGPU:-${NGPU:-99}}"
              -mmdev "${JEV_MMDEV:-${MMDEV:-cuda}}" --mmproj-offload )
fi

exec "$BIN" \
  -m "${MODEL_DIR}/MiniCPM-OCR-Jev-Q8_0.gguf" \
  --mmproj "${MODEL_DIR}/mmproj-model-f16.gguf" \
  --host "${HOST:-127.0.0.1}" --port "$PORT" \
  -c 8192 -np 1 \
  -b 2048 -ub 2048 \
  -t "$THREADS" \
  "${GPU_FLAGS[@]}"
