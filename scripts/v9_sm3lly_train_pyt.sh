#!/usr/bin/env bash
#
# v9_sm3lly_train_pyt.sh -- train the scripted-thinking Python student (v9pyt) on sm3lly's RTX 3090 while the GB10 trains
# the plain-tools control (backlog 0041). Same trainer, config and recipe as on the GB10; the 3090 has 24 GB, so this may
# run out of memory on the longest turn (4,231 tokens): if it does, the GB10 chain trains it later as planned.
#
# The heretic service holds GPU memory and is stopped for the run and restarted afterwards (as the evaluation drivers do).
# The container has the memory cap sm3lly's shared-node hook requires.
#
#   systemd-run --user --unit=powercoder-v9pyt-sm3lly --working-directory=$HOME/powercoder-grpo/repo \
#     /bin/bash scripts/v9_sm3lly_train_pyt.sh

set -uo pipefail

SERVICE="b00t-hive-inference-heretic-neo-coder.service"
HUB="$HOME/.cache/huggingface/.cache/hub"
IMAGE="localhost/powercoder-train-x86:20261024"
CAP="16g"

log() { echo "$(date -Is) v9pyt-sm3lly: $*"; }

systemctl --user stop "$SERVICE"
trap 'systemctl --user start "$SERVICE"; log "heretic restarted"' EXIT
log "heretic stopped; training"
podman run --rm --name powercoder-v9pyt-sm3lly --memory "$CAP" --memory-swap "$CAP" --device nvidia.com/gpu=all \
  --network none --security-opt label=disable -v "$PWD:/workspace" -w /workspace -v "$HUB:/hub:ro" \
  -e HF_HUB_OFFLINE=1 -e TRANSFORMERS_OFFLINE=1 -e PYTHONUNBUFFERED=1 -e PYTORCH_CUDA_ALLOC_CONF=expandable_segments:True \
  "$IMAGE" python -m training.agent_sft --config training/agent/config.qwen35-4b.v9pyt.yaml
log "training exit=$?"
