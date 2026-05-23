#!/usr/bin/env python3
"""
detect.py - Run open-source AI-text detectors against an input and aggregate scores.

Tiers (each runs independently; missing deps are skipped, not fatal):
  - Zippy       lightweight, CPU, ~5MB deps           thinkst/zippy
  - RADAR       medium, RoBERTa, ~500MB model         TrustSafeAI/RADAR-Vicuna-7B
  - Binoculars  heavy, Falcon-7B pair, ~14GB models   ahans30/Binoculars (GPU strongly recommended)

Usage:
  python detect.py input.txt
  python detect.py input.txt --json
  python detect.py --text "the string to detect"
  cat input.txt | python detect.py --json

Output (--json):
  {
    "input_chars": 432,
    "input_words": 76,
    "detectors": {
      "zippy":      {"available": true,  "label": "AI",    "score": 12.34},
      "radar":      {"available": true,  "label": "AI",    "ai_probability": 0.91},
      "binoculars": {"available": false, "reason": "..."}
    }
  }
"""
from __future__ import annotations

import argparse
import json
import sys
from typing import Any


def read_input(args: argparse.Namespace) -> str:
    if args.text is not None:
        return args.text
    if args.file:
        with open(args.file, "r", encoding="utf-8") as f:
            return f.read()
    return sys.stdin.read()


def run_zippy(text: str) -> dict[str, Any]:
    # Zippy's __init__ calls `files('zippy').joinpath(...).read_text()` without
    # specifying encoding. On Windows that defaults to cp1252 and crashes on the
    # prelude file's UTF-8 bytes. Patch Path.read_text to default to utf-8 for
    # the duration of the Zippy call, then restore.
    import pathlib

    _orig_read_text = pathlib.Path.read_text

    def _utf8_read_text(self, encoding=None, errors=None, **kwargs):  # type: ignore[no-untyped-def]
        if encoding is None:
            encoding = "utf-8"
        return _orig_read_text(self, encoding=encoding, errors=errors, **kwargs)

    pathlib.Path.read_text = _utf8_read_text  # type: ignore[assignment]
    try:
        try:
            from zippy import Zippy  # type: ignore
        except ImportError as e:
            return {
                "available": False,
                "reason": f"zippy not installed ({e}); run: pip install thinkst-zippy",
            }
        try:
            z = Zippy()
            result = z.run_on_text_chunked(text)
            if result is None:
                return {
                    "available": True,
                    "label": None,
                    "score": None,
                    "note": "input too short",
                }
            label, score = result
            return {"available": True, "label": label, "score": float(score), "engine": "lzma"}
        except Exception as e:
            return {"available": False, "reason": f"zippy failed at runtime: {e}"}
    finally:
        pathlib.Path.read_text = _orig_read_text  # type: ignore[assignment]


def run_radar(text: str) -> dict[str, Any]:
    try:
        import torch  # type: ignore
        import torch.nn.functional as F  # type: ignore
        from transformers import (  # type: ignore
            AutoModelForSequenceClassification,
            AutoTokenizer,
        )
    except ImportError as e:
        return {
            "available": False,
            "reason": f"transformers/torch not installed ({e}); run: pip install transformers torch",
        }
    try:
        model_id = "TrustSafeAI/RADAR-Vicuna-7B"
        if not getattr(run_radar, "_cached", None):
            tokenizer = AutoTokenizer.from_pretrained(model_id)
            model = AutoModelForSequenceClassification.from_pretrained(model_id)
            device = "cuda" if torch.cuda.is_available() else "cpu"
            model = model.to(device)
            model.eval()
            run_radar._cached = (tokenizer, model, device)  # type: ignore[attr-defined]
        tokenizer, model, device = run_radar._cached  # type: ignore[attr-defined]

        with torch.no_grad():
            inputs = tokenizer(
                text,
                padding=True,
                truncation=True,
                max_length=512,
                return_tensors="pt",
            )
            inputs = {k: v.to(device) for k, v in inputs.items()}
            logits = model(**inputs).logits
            # Class 0 = AI-generated (per upstream HF Space inference code)
            ai_prob = F.log_softmax(logits, dim=-1)[:, 0].exp().item()
        return {
            "available": True,
            "label": "AI" if ai_prob >= 0.5 else "Human",
            "ai_probability": float(ai_prob),
            "device": device,
        }
    except Exception as e:
        return {"available": False, "reason": f"RADAR failed at runtime: {e}"}


def run_binoculars(text: str) -> dict[str, Any]:
    try:
        from binoculars import Binoculars  # type: ignore
    except ImportError as e:
        return {
            "available": False,
            "reason": (
                f"binoculars not installed ({e}); run: "
                "pip install git+https://github.com/ahans30/Binoculars.git"
            ),
        }
    try:
        if not getattr(run_binoculars, "_cached", None):
            run_binoculars._cached = Binoculars()  # type: ignore[attr-defined]
        bino = run_binoculars._cached  # type: ignore[attr-defined]
        score = bino.compute_score(text)
        verdict = bino.predict(text)
        if isinstance(score, list):
            score = score[0]
        if isinstance(verdict, list):
            verdict = verdict[0]
        label = "AI" if "AI" in str(verdict) else "Human"
        return {
            "available": True,
            "label": label,
            "score": float(score),
            "verdict": str(verdict),
        }
    except Exception as e:
        return {"available": False, "reason": f"Binoculars failed at runtime: {e}"}


def print_human(report: dict[str, Any]) -> None:
    print(f"\nAI DETECTION ({report['input_chars']} chars, {report['input_words']} words)")
    print("=" * 50)
    for name, result in report["detectors"].items():
        if not result.get("available"):
            print(f"  {name:<12} skipped  - {result.get('reason', 'unknown')}")
            continue
        label = result.get("label") or "?"
        if name == "zippy":
            score = result.get("score")
            score_str = f"score={score:.2f}" if score is not None else "score=n/a"
        elif name == "radar":
            p = result.get("ai_probability")
            score_str = f"P(AI)={p:.3f}" if p is not None else "P(AI)=n/a"
        elif name == "binoculars":
            s = result.get("score")
            score_str = f"score={s:.4f}" if s is not None else "score=n/a"
        else:
            score_str = ""
        print(f"  {name:<12} {label:<6}  {score_str}")
    print()


def main() -> int:
    parser = argparse.ArgumentParser(description="Run AI-text detectors against input.")
    parser.add_argument("file", nargs="?", help="path to a text file (default: stdin)")
    parser.add_argument("--text", help="inline text to detect (overrides file/stdin)")
    parser.add_argument("--json", action="store_true", help="emit JSON")
    parser.add_argument(
        "--only",
        choices=["zippy", "radar", "binoculars"],
        action="append",
        help="restrict to specific detector(s); repeatable",
    )
    args = parser.parse_args()

    text = read_input(args)
    if not text.strip():
        print("ERROR: no input text", file=sys.stderr)
        return 1

    selected = set(args.only) if args.only else {"zippy", "radar", "binoculars"}

    detectors: dict[str, dict[str, Any]] = {}
    if "zippy" in selected:
        detectors["zippy"] = run_zippy(text)
    if "radar" in selected:
        detectors["radar"] = run_radar(text)
    if "binoculars" in selected:
        detectors["binoculars"] = run_binoculars(text)

    report = {
        "input_chars": len(text),
        "input_words": len(text.split()),
        "detectors": detectors,
    }

    if args.json:
        print(json.dumps(report, indent=2))
    else:
        print_human(report)
    return 0


if __name__ == "__main__":
    sys.exit(main())
