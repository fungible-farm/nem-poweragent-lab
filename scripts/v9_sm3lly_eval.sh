#!/usr/bin/env bash
#
# v9_sm3lly_eval.sh -- evaluate the two v9 Python students on sm3lly's 3090 (backlog 0041), so the thinking and the
# non-thinking student are compared on one machine while the GB10 trains the plain control. Both WITH the shell, on
# held-out, smoke, judgement and unsolvable. The chain on the GB10 evaluates the same students there later, which
# measures the hardware effect on a student's score.
#
#   systemd-run --user --unit=powercoder-v9-sm3lly-eval --working-directory=$HOME/powercoder-grpo/repo \
#     /bin/bash scripts/v9_sm3lly_eval.sh

set -uo pipefail

UV="$HOME/.local/bin/uv"
OUT="training/unsloth/out"
SUITES="heldout,smoke,judgement,unsolvable"

log() { echo "$(date -Is) v9-sm3lly-eval: $*"; }

eval_one() {
  # $1 root name, $2 label, $3 source
  local root="$OUT/$1"
  if [ -e "$root" ]; then log "skip $root: exists"; return 0; fi
  log "start $root"
  "$UV" run --offline --no-sync python -m training.run_student_eval eval --root "$root" --label "$2" --source "$3" \
    --model-path "" --reasoning qwen3 --suites "$SUITES" --profile sm3lly --python-tools
  log "end $root exit=$?"
}

eval_one v9-pyt-student-3090 qwen-v9pyt "$OUT/agent-sft-qwen35-4b-20261027-v9pyt/merged-bf16"
eval_one v9-py-student-3090 qwen-v9py "$OUT/agent-sft-qwen35-4b-20261027-v9py/merged-bf16"
log "complete"
