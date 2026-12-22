#!/usr/bin/env bash
#
# v10_sm3lly_pyt.sh -- train the scripted-thinking Python student again (v10pyt) with the trainer fixed to drop earlier
# reasoning from served histories, then evaluate it on the 3090 (backlog 0041). The v9 thinking student, trained with
# that reasoning in its history, wrote its reasoning into the answer when served (21 of 90 held-out fits).
#
#   systemd-run --user --unit=powercoder-v10pyt-sm3lly --working-directory=$HOME/powercoder-grpo/repo \
#     /bin/bash scripts/v10_sm3lly_pyt.sh

set -uo pipefail

SERVICE="b00t-hive-inference-heretic-neo-coder.service"
UV="$HOME/.local/bin/uv"
HUB="$HOME/.cache/huggingface/.cache/hub"
IMAGE="localhost/powercoder-train-x86:20261024"
CAP="16g"
STUDENT="training/unsloth/out/agent-sft-qwen35-4b-20261028-v10pyt"

log() { echo "$(date -Is) v10pyt-sm3lly: $*"; }

if [ ! -f "$STUDENT/hash_manifest.json" ]; then
  systemctl --user stop "$SERVICE"
  log "heretic stopped; training"
  podman run --rm --name powercoder-v10pyt-sm3lly --memory "$CAP" --memory-swap "$CAP" --device nvidia.com/gpu=all \
    --network none --security-opt label=disable -v "$PWD:/workspace" -w /workspace -v "$HUB:/hub:ro" \
    -e HF_HUB_OFFLINE=1 -e TRANSFORMERS_OFFLINE=1 -e PYTHONUNBUFFERED=1 -e PYTORCH_CUDA_ALLOC_CONF=expandable_segments:True \
    "$IMAGE" python -m training.agent_sft --config training/agent/config.qwen35-4b.v10pyt.yaml
  status=$?
  systemctl --user start "$SERVICE"
  log "training exit=$status; heretic restarted"
  [ "$status" -eq 0 ] || exit "$status"
fi
log "evaluating"
"$UV" run --offline --no-sync python -m training.run_student_eval eval --root training/unsloth/out/v10-pyt-student-3090 \
  --label qwen-v10pyt --source "$STUDENT/merged-bf16" --model-path "" --reasoning qwen3 \
  --suites heldout,smoke,judgement,unsolvable --profile sm3lly --python-tools
log "evaluation exit=$?"
