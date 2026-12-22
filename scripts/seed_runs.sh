#!/usr/bin/env bash
#
# seed_runs.sh -- train and evaluate extra-seed students (backlog 0041), on either host. The Python and plain arms were
# each one training run (seed 42); a task bootstrap cannot show run-to-run variance (Phase 1's GRPO seeds scored 72, 65
# and 45 of 90 from one start). Seeds 43 and 44 of each arm give three runs per arm.
#
#   scripts/seed_runs.sh <job>...      jobs: py-s43 pyt-s43 plain-s43 py-s44 pyt-s44 plain-s44
#
# Same trainer, data and recipe as the seed-42 student; only the seed differs. Evaluated on held-out, smoke, judgement
# and unsolvable (the Python arms with the shell). The host is detected: sm3lly stops its heretic service for each GPU
# run and starts it afterwards (the training container needs the memory cap its shared-node hook requires).

set -uo pipefail

HOST="$(hostname)"
UV="$HOME/.local/bin/uv"
OUT="training/unsloth/out"
SUITES="heldout,smoke,judgement,unsolvable"
HUB="$HOME/.cache/huggingface/.cache/hub"
SERVICE="b00t-hive-inference-heretic-neo-coder.service"
if [ "$HOST" = "spark-9952" ]; then
  IMAGE="c890642db1726a2f21c39444bda33d7399f8bb8c485fddf7e7ed541378084d9c"; PROFILE="gb10"; CAPS=""; WORK="${TRAIN_ROOT:-/home/brianh/promptexecution/fungible/nem-poweragent-lab}"
else
  IMAGE="localhost/powercoder-train-x86:20261024"; PROFILE="sm3lly"; CAPS="--memory 16g --memory-swap 16g"; WORK="$PWD"
fi
OFFLINE=""; [ "$PROFILE" = "sm3lly" ] && OFFLINE="--offline"

log() { echo "$(date -Is) seed-runs[$HOST]: $*"; }

train() {
  # $1: config stem, $2: output directory
  if [ -f "$WORK/$2/hash_manifest.json" ]; then log "skip training $1: done"; return 0; fi
  [ "$PROFILE" = "sm3lly" ] && systemctl --user stop "$SERVICE"
  log "train $1"
  # shellcheck disable=SC2086
  podman run --rm --name "seedrun-${1//./-}" $CAPS --device nvidia.com/gpu=all --network none --security-opt label=disable \
    -v "$WORK:/workspace" -w /workspace -v "$HUB:/hub:ro" -e HF_HUB_OFFLINE=1 -e TRANSFORMERS_OFFLINE=1 \
    -e PYTHONUNBUFFERED=1 -e PYTORCH_CUDA_ALLOC_CONF=expandable_segments:True \
    "$IMAGE" python -m training.agent_sft --config "training/agent/config.$1.yaml"
  local status=$?
  [ "$PROFILE" = "sm3lly" ] && systemctl --user start "$SERVICE"
  log "end training $1 exit=$status"
  return $status
}

evaluate() {
  # $1: result root name, $2: label, $3: student directory, $4...: extra flags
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
    py-s*)    seed="${job#py-s}";    stem="qwen35-4b.v9py-s$seed";    dir="$OUT/agent-sft-qwen35-4b-20261027-v9py-s$seed";    flags="--python-tools" ;;
    pyt-s*)   seed="${job#pyt-s}";   stem="qwen35-4b.v10pyt-s$seed";  dir="$OUT/agent-sft-qwen35-4b-20261028-v10pyt-s$seed"; flags="--python-tools" ;;
    plain-s*) seed="${job#plain-s}"; stem="qwen35-4b.v9plain-s$seed"; dir="$OUT/agent-sft-qwen35-4b-20261027-v9plain-s$seed"; flags="" ;;
    *) log "unknown job $job"; exit 2 ;;
  esac
  train "$stem" "$dir" || { log "stopping: training $job failed"; exit 1; }
  # shellcheck disable=SC2086
  evaluate "seed-$job" "qwen-$job" "$WORK/$dir" $flags
done
log "all jobs complete"
