#!/usr/bin/env bash
#
# v11_runs.sh -- train and evaluate the v11 students (backlog 0041), on either host: the v2 shell (exists(), report numbers,
# the finished report sentence), the planning rows, and the redesigned thinking. Jobs: v11py v11pyt v11plain.
#
#   scripts/v11_runs.sh <job>...
#
# Evaluated on held-out, smoke, judgement, unsolvable and the planning suite (the Python arms with the v2 shell). The host is
# detected as in seed_runs.sh: sm3lly stops its heretic service for each GPU run and starts it afterwards.

set -uo pipefail

HOST="$(hostname)"
UV="$HOME/.local/bin/uv"
OUT="training/unsloth/out"
SUITES="heldout,smoke,judgement,unsolvable,planning"
HUB="$HOME/.cache/huggingface/.cache/hub"
SERVICE="b00t-hive-inference-heretic-neo-coder.service"
if [ "$HOST" = "spark-9952" ]; then
  IMAGE="c890642db1726a2f21c39444bda33d7399f8bb8c485fddf7e7ed541378084d9c"; PROFILE="gb10"; CAPS=""; WORK="${TRAIN_ROOT:-/home/brianh/promptexecution/fungible/nem-poweragent-lab}"
else
  IMAGE="localhost/powercoder-train-x86:20261024"; PROFILE="sm3lly"; CAPS="--memory 16g --memory-swap 16g"; WORK="$PWD"
fi
OFFLINE=""; [ "$PROFILE" = "sm3lly" ] && OFFLINE="--offline"

log() { echo "$(date -Is) v11-runs[$HOST]: $*"; }

train() {
  if [ -f "$WORK/$2/hash_manifest.json" ]; then log "skip training $1: done"; return 0; fi
  [ "$PROFILE" = "sm3lly" ] && systemctl --user stop "$SERVICE"
  log "train $1"
  # shellcheck disable=SC2086
  podman run --rm --name "v11run-${1//./-}" $CAPS --device nvidia.com/gpu=all --network none --security-opt label=disable \
    -v "$WORK:/workspace" -w /workspace -v "$HUB:/hub:ro" -e HF_HUB_OFFLINE=1 -e TRANSFORMERS_OFFLINE=1 \
    -e PYTHONUNBUFFERED=1 -e PYTORCH_CUDA_ALLOC_CONF=expandable_segments:True \
    "$IMAGE" python -m training.agent_sft --config "training/agent/config.$1.yaml"
  local status=$?
  [ "$PROFILE" = "sm3lly" ] && systemctl --user start "$SERVICE"
  log "end training $1 exit=$status"
  return $status
}

evaluate() {
  local root="$OUT/$1" label="$2" student="$3"
  shift 3
  if [ -e "$root" ]; then log "skip $root: exists"; return 0; fi
  log "evaluate $root"
  "$UV" run $OFFLINE --no-sync python -m training.run_student_eval eval --root "$root" --label "$label" \
    --source "$student/merged-bf16" --model-path "" --reasoning qwen3 --suites "$SUITES" --profile "$PROFILE" "$@"
  log "end evaluate $root exit=$?"
}

for job in "$@"; do
  case "$job" in
    v11py)    stem="qwen35-4b.v11py";    dir="$OUT/agent-sft-qwen35-4b-20261029-v11py";    flags="--python-tools --python-report-fields" ;;
    v11pyt)   stem="qwen35-4b.v11pyt";   dir="$OUT/agent-sft-qwen35-4b-20261029-v11pyt";   flags="--python-tools --python-report-fields" ;;
    v11plain) stem="qwen35-4b.v11plain"; dir="$OUT/agent-sft-qwen35-4b-20261029-v11plain"; flags="" ;;
    *) log "unknown job $job"; exit 2 ;;
  esac
  train "$stem" "$dir" || { log "stopping: training $job failed"; exit 1; }
  # shellcheck disable=SC2086
  evaluate "$job" "qwen-$job" "$WORK/$dir" $flags
done
log "all jobs complete"
