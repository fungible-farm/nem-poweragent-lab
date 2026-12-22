#!/usr/bin/env bash
#
# v8_sm3lly_chain.sh -- the two stock-model evaluations of backlog 0041 on sm3lly's RTX 3090, in parallel with the
# GB10 training: stock Qwen3.5-4B WITH the Python shell on the four suites, then the two-epoch control (plain tools)
# on the two suites it never ran (judgement, unsolvable). One model at a time; the heretic service is stopped for each
# run and restarted afterwards by the driver.
#
#   systemd-run --user --unit=powercoder-v8-sm3lly --working-directory=$HOME/powercoder-grpo/repo \
#     /bin/bash scripts/v8_sm3lly_chain.sh

set -uo pipefail

UV="$HOME/.local/bin/uv"
OUT="training/unsloth/out"
QWEN_HUB="$HOME/.cache/huggingface/.cache/hub"
QWEN_SNAPSHOT="models--Qwen--Qwen3.5-4B/snapshots/851bf6e806efd8d0a36b00ddf55e13ccb7b8cd0a"
CONTROL="$OUT/agent-sft-qwen35-4b-20261025-r7e2/merged-bf16"

log() { echo "$(date -Is) v8-sm3lly: $*"; }

eval_one() {
  # $1 root name, $2 label, $3 source, $4 model path, $5 suites, $6... extra flags
  local root="$OUT/$1" label="$2" source="$3" model_path="$4" suites="$5"
  shift 5
  if [ -e "$root" ]; then log "skip $root: exists"; return 0; fi
  log "start $root"
  "$UV" run --offline --no-sync python -m training.run_student_eval eval --root "$root" --label "$label" \
    --source "$source" --model-path "$model_path" --reasoning qwen3 --suites "$suites" --profile sm3lly "$@"
  log "end $root exit=$?"
}

eval_one v8-qwen-base-python qwen-base-py "$QWEN_HUB" "$QWEN_SNAPSHOT" "heldout,smoke,judgement,unsolvable" --python-tools
eval_one v8-r7e2-extra-suites qwen-r7e2 "$CONTROL" "" "judgement,unsolvable"
log "chain complete"
