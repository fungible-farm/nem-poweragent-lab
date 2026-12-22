"""Peak GPU memory of one GRPO update sequence against its length (backlog 0017).

The first GRPO updates on sm3lly's RTX 3090 (24 GB) died with ``torch.OutOfMemoryError`` inside
the first optimizer step, with sequences up to ``config.grpo-qwen35-4b.yaml``'s ``seq_len`` of 8192.
Rather than choose a smaller ``seq_len`` by guess, this runs ``training.grpo.update``'s own
forward and backward (same base, adapter, gradient checkpointing and ``logits_to_keep``) at a
ladder of lengths and prints ``torch.cuda.max_memory_allocated`` for each, so the cut that drops
turns (``skipped_too_long`` is counted, never truncated) is one measured length.

Named stand-in: the probe feeds random token ids of each length instead of real rollouts.
Memory depends on the shape, not the token values.
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path

# Lengths probed, in tokens: the update's data spans 1336..8181 (median 3500, p90 5680; r7 pilot attempt 3).
PROBE_LENGTHS: tuple[int, ...] = (2048, 4096, 5120, 6144, 7168, 8192)
# Scored completion tokens per probe sequence; ``logits_to_keep`` makes logits cost scale with this, not the length.
PROBE_COMPLETION_TOKENS: int = 512


def main() -> None:
    """Print one JSON line per length: the peak allocated GiB, or ``"oom"``."""
    import torch
    import yaml
    from peft import PeftModel
    from transformers import AutoModelForImageTextToText

    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--config", type=Path, required=True)
    parser.add_argument("--init-adapter", type=Path, required=True)
    args = parser.parse_args()
    model_cfg = yaml.safe_load(args.config.read_text())["model"]
    model = PeftModel.from_pretrained(
        AutoModelForImageTextToText.from_pretrained(model_cfg["name"], local_files_only=True, dtype=torch.bfloat16,
                                                    device_map={"": "cuda"}, attn_implementation="sdpa"),
        args.init_adapter, is_trainable=True)
    model.config.use_cache = False
    model.gradient_checkpointing_enable()
    model.train()  # checkpointing only applies in training mode; grpo.update must do the same
    model.enable_input_require_grads()
    print(json.dumps({"loaded_gib": round(torch.cuda.memory_allocated() / 2**30, 2)}), flush=True)
    for length in PROBE_LENGTHS:
        torch.cuda.empty_cache()
        torch.cuda.reset_peak_memory_stats()
        ids = torch.randint(1000, 100000, (1, length), device="cuda")
        try:
            tail = model(input_ids=ids, logits_to_keep=PROBE_COMPLETION_TOKENS + 1).logits
            tail.float().logsumexp(-1).mean().backward()
            result: float | str = round(torch.cuda.max_memory_allocated() / 2**30, 2)
        except torch.OutOfMemoryError:
            result = "oom"
        model.zero_grad(set_to_none=True)
        print(json.dumps({"length": length, "peak_gib": result}), flush=True)
        if result == "oom":
            break


if __name__ == "__main__":
    main()
