#!/usr/bin/env bash
#
# phase1_sm3lly_gemma.sh -- the Gemma 4 E4B-it comparator on sm3lly's RTX 3090 (backlog 0039), after
# powercoder-phase1-chain ends. The user chose the copy already on sm3lly: 2imi9/gemma-4-E4B-it-NVFP4A16
# (4-bit weights, 16-bit activations), so the score is a floor on the full-precision model's.
#
#   systemd-run --user --unit=powercoder-phase1-gemma --working-directory=$HOME/powercoder-grpo/repo \
#     /bin/bash scripts/phase1_sm3lly_gemma.sh

set -uo pipefail

UV="$HOME/.local/bin/uv"
ROOT="training/unsloth/out/phase1-gemma4-e4b-nvfp4"
HUB="$HOME/.cache/huggingface/hub"
SNAPSHOT="models--2imi9--gemma-4-E4B-it-NVFP4A16/snapshots/e0e30e108d790596f61fc0b59f5c851f7fe01ea9"
POLL_S=300

while systemctl --user is-active --quiet powercoder-phase1-chain; do sleep "$POLL_S"; done
echo "$(date -Is) phase1-gemma: chain ended; starting"
[ -e "$ROOT" ] && { echo "$ROOT exists"; exit 1; }
"$UV" run --offline --no-sync python -m training.run_student_eval eval --root "$ROOT" --label gemma4-e4b \
  --source "$HUB" --model-path "$SNAPSHOT" --tool-parser gemma4 --reasoning gemma4 \
  --suites heldout,smoke,judgement,unsolvable,benchmark --profile sm3lly
echo "$(date -Is) phase1-gemma: exit=$?"
