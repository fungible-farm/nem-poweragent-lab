#!/usr/bin/env bash
#
# derived_evals.sh -- evaluate finished students on the derived-arithmetic suite (backlog 0041): questions whose answer is a
# sum, difference or mean over solver results, plus a minimum-voltage ranking never trained. This is where the Python shell,
# scripted thinking and the plain tools can still separate, because every other suite is at its ceiling.
#
#   scripts/derived_evals.sh <job>...      jobs: v11py v11pyt v11py-s43 v11py-s44 v11pyt-s43 v11pyt-s44 stock-py   (3090)
#                                                v9plain plain-s43 v11plain g11py                                  (GB10)
#
# Waits for the suite file and for each student's weights, so it can be queued behind training. One model at a time.

set -uo pipefail

HOST="$(hostname)"
UV="$HOME/.local/bin/uv"
OUT="training/unsloth/out"
SUITE="$OUT/derived-heldout-20261030/examples.jsonl"
SERVICE="b00t-hive-inference-heretic-neo-coder.service"
QWEN_HUB="$HOME/.cache/huggingface/.cache/hub"
QWEN_SNAPSHOT="models--Qwen--Qwen3.5-4B/snapshots/851bf6e806efd8d0a36b00ddf55e13ccb7b8cd0a"
if [ "$HOST" = "spark-9952" ]; then PROFILE="gb10"; WORK="${TRAIN_ROOT:-/home/brianh/promptexecution/fungible/nem-poweragent-lab}"; OFFLINE=""
else PROFILE="sm3lly"; WORK="$PWD"; OFFLINE="--offline"; fi

log() { echo "$(date -Is) derived-evals[$HOST]: $*"; }

until [ -f "$SUITE" ]; do sleep 60; done

run() {
  # $1 root name, $2 label, $3 source dir, $4 weights to wait for (or empty), $5... extra flags
  local root="$OUT/derived-$1" label="$2" source="$3" wait_for="$4"
  shift 4
  [ -e "$root" ] && { log "skip $root: exists"; return 0; }
  if [ -n "$wait_for" ]; then until [ -f "$wait_for" ]; do sleep 120; done; fi
  log "evaluate $root"
  "$UV" run $OFFLINE --no-sync python -m training.run_student_eval eval --root "$root" --label "$label" --source "$source" \
    --model-path "${MODEL_PATH:-}" --reasoning qwen3 --suites derived --profile "$PROFILE" "$@"
  log "end $root exit=$?"
}

V2="--python-tools --python-report-fields"
for job in "$@"; do
  case "$job" in
    v11py|v11pyt) d="$OUT/agent-sft-qwen35-4b-20261029-$job"; run "$job" "qwen-$job" "$WORK/$d/merged-bf16" "$WORK/$d/hash_manifest.json" $V2 ;;
    v11py-s*|v11pyt-s*) d="$OUT/agent-sft-qwen35-4b-20261029-$job"; run "$job" "qwen-$job" "$WORK/$d/merged-bf16" "$WORK/$d/hash_manifest.json" $V2 ;;
    stock-py) MODEL_PATH="$QWEN_SNAPSHOT" run "$job" "qwen-stock-py" "$QWEN_HUB" "" $V2 ;;
    v9plain) d="$OUT/agent-sft-qwen35-4b-20261027-v9plain"; run "$job" "qwen-$job" "$WORK/$d/merged-bf16" "$WORK/$d/hash_manifest.json" ;;
    plain-s*) d="$OUT/agent-sft-qwen35-4b-20261027-v9$job"; run "$job" "qwen-$job" "$WORK/$d/merged-bf16" "$WORK/$d/hash_manifest.json" ;;
    v11plain) d="$OUT/agent-sft-qwen35-4b-20261029-v11plain"; run "$job" "qwen-$job" "$WORK/$d/merged-bf16" "$WORK/$d/hash_manifest.json" ;;
    g11py) d="$OUT/agent-sft-granite42-8b-20261030-g11py"
           run "$job" "granite-$job" "$WORK/$d/merged-bf16" "$WORK/$d/hash_manifest.json" $V2 --reasoning nemotron_v3 --gpu-memory-fraction 0.26 ;;
    *) log "unknown job $job"; exit 2 ;;
  esac
done
log "all jobs complete"
