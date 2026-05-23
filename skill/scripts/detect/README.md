# detect.py - AI detection layer

Runs open-source AI-text detectors against an input and aggregates their verdicts. Used by `/humanize` for before/after detection scoring, and runnable standalone.

## Three tiers

| Tier | Detector | Disk | First-run download | Runtime | Notes |
|---|---|---|---|---|---|
| 1 | **Zippy** ([thinkst/zippy](https://github.com/thinkst/zippy)) | ~5 MB | 0 | CPU, ~50× faster than RoBERTa-based detectors | Compression-ratio heuristic. Coarse signal but always works. |
| 2 | **RADAR** ([TrustSafeAI/RADAR-Vicuna-7B](https://huggingface.co/TrustSafeAI/RADAR-Vicuna-7B)) | ~600 MB code+model | ~500 MB on first call | CPU works, GPU much faster | RoBERTa-large fine-tuned adversarially against Vicuna-7B. Robust to paraphrasing. |
| 3 | **Binoculars** ([ahans30/Binoculars](https://github.com/ahans30/Binoculars)) | ~14 GB+ | ~14 GB Falcon-7B + Falcon-7B-Instruct | GPU strongly recommended | State-of-the-art zero-shot detection. Beats GPTZero in benchmarks. |

Each is independent. Missing dependencies are reported as `available: false` in the JSON output; the script never crashes because a tier is missing.

## Install

### Tier 1 only (recommended baseline)
```bash
pip install thinkst-zippy
```

### Tier 1 + 2
```bash
pip install thinkst-zippy transformers torch
```

### All three
```bash
pip install thinkst-zippy transformers torch
pip install git+https://github.com/ahans30/Binoculars.git
```

First run of RADAR or Binoculars triggers a model download. Subsequent runs use the local cache (`~/.cache/huggingface/`).

## Usage

```bash
# Scan a file with all installed detectors
python detect.py draft.txt

# JSON output (what /humanize consumes)
python detect.py draft.txt --json

# Pipe text in
echo "Some text here" | python detect.py --json

# Inline text
python detect.py --text "Some text here"

# Restrict to specific detectors
python detect.py draft.txt --only zippy
python detect.py draft.txt --only zippy --only radar
```

## Output shape (JSON)

```json
{
  "input_chars": 432,
  "input_words": 76,
  "detectors": {
    "zippy":      { "available": true,  "label": "AI",    "score": 12.34 },
    "radar":      { "available": true,  "label": "AI",    "ai_probability": 0.91, "device": "cpu" },
    "binoculars": { "available": false, "reason": "binoculars not installed; run: pip install git+https://github.com/ahans30/Binoculars.git" }
  }
}
```

### Interpreting scores

- **Zippy `score`**: scaled compression-ratio delta. Higher absolute value = stronger signal. Sign is encoded in `label`. Direct cross-detector comparison is not meaningful; what matters is the before/after delta on the same text.
- **RADAR `ai_probability`**: float in [0, 1]. Threshold at 0.5.
- **Binoculars `score`**: raw cross-perplexity ratio. Lower means more AI-like under the upstream default threshold.

For the `/humanize` flow, the useful question is "did the score for the same text drop after rewriting?" — not the absolute number.

### Input-length sensitivity

- **Zippy** needs roughly 300+ characters to give a reliable signal. Shorter inputs often flip label with low confidence (score < 0.02). If you're scanning a tweet-length snippet, expect noisy results.
- **RADAR** truncates input at 512 tokens (~2000 characters). Longer pieces are evaluated on the first chunk only; if you want full coverage, split the text and average scores.
- **Binoculars** handles longer contexts via the underlying Falcon-7B context window (~2048 tokens). Splits long pieces into chunks internally.

## Performance notes

- **Zippy** is fast enough to call on every `/humanize` invocation without thought.
- **RADAR** on CPU takes a few seconds per call; on GPU it's near-instant. The model is cached in process memory by `detect.py`, so back-to-back calls (before and after a rewrite) only pay the load cost once.
- **Binoculars** is heavy. Skip it unless you have a GPU and want the strongest signal. The default Falcon-7B pair takes ~30 GB of VRAM at fp16; configure smaller models if needed.

## Caveats

- These detectors are research / educational tools. Open-source SOTA (Binoculars) is the closest available proxy for what Turnitin / GPTZero / Originality.ai do internally, but it does not exactly replicate any commercial pipeline.
- Detection probabilities are not calibrated across detectors. A "0.9 from RADAR" is not directly comparable to a "0.9 from Zippy". Always look at deltas on the same input.
- RADAR is licensed for non-commercial use only.
