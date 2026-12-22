#!/usr/bin/env bash
#
# phase1_sm3lly_chain.sh -- the Phase 1 claim's runs on sm3lly's RTX 3090, one after another (backlog 0039).
#
#   1. rejection-sampling control: the pilot's loop and seeds, weights +1 for graded passes only
#   2. GRPO replication, seed 2
#   3. GRPO replication, seed 3
#
# Each is a run_grpo_pilot.py root (it suspends heretic for its duration, restarts it, and compares the
# r7 student with the final student on the held-out pool and the smoke set). One run failing does not stop
# the next: each root keeps its own journal. Run on sm3lly from the repo checkout:
#
#   systemd-run --user --unit=powercoder-phase1-chain --working-directory=$HOME/powercoder-grpo/repo \
#     /bin/bash scripts/phase1_sm3lly_chain.sh

set -uo pipefail

UV="$HOME/.local/bin/uv"
STUDENT="training/unsloth/out/agent-sft-qwen35-4b-20261024-r7"
OUT="training/unsloth/out"

run() {
  # $1: root name; remaining: extra driver args
  local root="$1"; shift
  if [ -e "$OUT/$root" ]; then echo "$(date -Is) skip $root: exists"; return 0; fi
  echo "$(date -Is) start $root"
  "$UV" run --offline --no-sync python -m training.run_grpo_pilot --root "$OUT/$root" --student "$STUDENT" \
    --profile sm3lly "$@"
  echo "$(date -Is) end $root exit=$?"
}

run grpo-rft-r7 --weighting rft
run grpo-pilot-r7-seed2 --seed 20261025 --update-seed 43
run grpo-pilot-r7-seed3 --seed 20261026 --update-seed 44
echo "$(date -Is) chain complete"
