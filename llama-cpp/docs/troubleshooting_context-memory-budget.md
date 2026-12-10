# Troubleshooting: context-size memory budget (Qwen4-35B-A3B)

How much memory each context mode actually needs, and why 1M does not fit an
8 GB card. Numbers use GB = 10⁹ bytes (ISTA README convention).

## Model facts

| Property | Value | Source |
|---|---|---|
| Layers | 40 = 30 Gated DeltaNet (linear) + 10 sparse full-attention | `config.json` `layer_types` |
| Attention | 16 Q heads, **2 KV heads**, head_dim 256 | `config.json` |
| Experts | 256 routed/layer, top-8 + 1 shared; 32.2B of 34.53B weights | ISTA README |
| Trained context | 1,048,576 | `config.json` |
| Token embedding | 248,320 × 2048, BF16, 1.02 GB — **always in system RAM** | ISTA README |
| n-gram table | 20.5B params, 40.96 GB BF16 (21.76 GB Q8_0) — **SSD, mmap only** | ISTA README |
| MTP layer | 0.49 GB — loaded only with `--spec-type draft-mtp` | ISTA README |
| IQ3_XXS shards | 15.54 GB total (3.25 bpw over 34.53B weights) | ISTA README |
| mmproj | 0.90 GB BF16 vision tower | HF repo + `vision_config` |

## Where everything lives

```mermaid
flowchart LR
    SSD[("SSD<br/>model shards 15.5 GB<br/>n-gram table 41 GB")]
    subgraph RAM["System RAM — 32 GB host / 16 GB WSL2 default cap"]
        EMB["token embedding 1.02 GB<br/>always in RAM"]
        EXP["routed experts ~12.5 GB hot<br/>--n-cpu-moe 40"]
        MM["mmproj tower 0.90 GB<br/>when --no-mmproj-offload"]
    end
    subgraph VRAM["VRAM — 8 GB RTX 5060"]
        DENS["dense weights ~1.5 GB<br/>attention, output head, norms"]
        MTP["MTP layer 0.49 GB<br/>only with --spec-type draft-mtp"]
        KV["KV cache 5.76 KB/token<br/>10 sparse layers, q4_0"]
        COMP["compute buffers + CUDA ~0.8 GB"]
    end
    SSD -->|"mmap: one n-gram row per token"| EXP
    SSD -->|"mmap"| EMB
    SSD -->|"mmap"| DENS
```

The hybrid design is what makes long context possible: only the **10 sparse
layers** cache KV. The 30 linear-attention layers keep a fixed recurrent state
per sequence (tens of MB total) that does not grow with context.

## KV cache math

Per token, per sparse-attention layer:

- K = 2 KV heads × 256 dim = 512 elements; V likewise → 1,024 elements
- q4_0 = 4.5 bits/element (4-bit codes + 16 scales per 32 weights) → 1,024 × 4.5/8 = 576 B
- × 10 layers = **5,760 B/token ≈ 5.63 KiB/token**

| ctx | KV cache (q4_0) | KV at f16 (for scale) |
|---|---|---|
| 215K | 1.24 GB | 4.95 GB |
| 512K | 2.95 GB | 11.8 GB |
| 1M | 5.76 GB | 23.0 GB |

q4_0 for both K and V is the practical minimum — there is no lower cache type.

## VRAM budget per context mode

Segments (1 char = 0.25 GB): `█` dense weights ~1.5 · `▓` MTP 0.49 · `░` KV ·
`▒` mmproj + vision buffers ~1.2 · `╱` compute + CUDA ~0.8.

```
                      0       2       4       6       8 GB
                      |-------|-------|-------|-------|
215K · mmproj on GPU  ██████▓▓░░░░░▒▒▒▒▒╱╱╱ 5.2  ok
215K · mmproj in RAM  ██████▓▓░░░░░╱╱╱ 4.0  ok
512K · mmproj on GPU  ██████▓▓░░░░░░░░░░░░▒▒▒▒▒╱╱╱ 6.9  tight
512K · mmproj in RAM  ██████▓▓░░░░░░░░░░░░╱╱╱ 5.7  ok
1M   · mmproj on GPU  ██████▓▓░░░░░░░░░░░░░░░░░░░░░░░▒▒▒▒▒╱╱╱ 9.8  OVER
1M   · mmproj in RAM  ██████▓▓░░░░░░░░░░░░░░░░░░░░░░░╱╱╱ 8.6  OVER
```

Dense-weight share is the softest estimate (2.33B non-expert weights on the
higher-precision ladder, IQ4_XS..Q8_0); totals carry ±0.5 GB. The conclusion is
not sensitive to it: **1M exceeds 8 GB even with the mmproj in RAM.**

## System RAM budget and the WSL2 cap

With `--n-cpu-moe 40`, every routed expert lives in system RAM and is hot during
inference. Docker Desktop's WSL2 VM defaults to **50% of host RAM = 16 GB** on a
32 GB machine, and shares that cap with searxng/qdrant/ollama:

```
                                16 GB (WSL2 default cap)
                                |
routed experts (hot)            █████████████████████████ 12.5
token embedding                 ▓▓ 1.0
mmproj tower (CPU offload)      ▒▒ 0.9
process + OS + other containers ░░░░░░ 3.0
total                           ███████████████████████████████████ 17.4  OVER default cap
```

Raise the cap (`%USERPROFILE%\.wslconfig`, then `wsl --shutdown`):

```ini
[wsl2]
memory=24GB
```

The 41 GB n-gram table is mmap'd from SSD and never resident — but it churns the
page cache, which is exactly what gets reclaimed first under VM memory pressure.

## Choosing a context mode

```mermaid
flowchart TD
    Q["Choose context mode — 8 GB VRAM card"] --> K{"ctx size"}
    K -->|"215K · start.bat"| A["~4.0 GB VRAM — safe"]
    K -->|"512K · start_512k.bat"| B["~5.7 GB VRAM — fits, low headroom"]
    K -->|"1M · start_1m.bat"| D["~8.6 GB VRAM — exceeds 8 GB"]
    D --> F["Not viable: use 512K,<br/>or hardware with more VRAM"]
```

## Knob reference

| Knob | Current | Verdict |
|---|---|---|
| `--cache-type-k/v q4_0` | q4_0 | Minimum practical; f16 quadruples KV |
| `--n-cpu-moe 40` | all 40 layers | All experts → CPU RAM; required on 8 GB |
| `--n-gpu-layers 99` | all layers | Dense weights + attention on GPU |
| `--no-mmproj-offload` | added 2026-12-10 | Tower → RAM; frees ~1.2 GB VRAM |
| `--fit off` | was `on` + `--fit-target 512` | Fit is a no-op/abort with explicit params |
| `GGML_CUDA_DISABLE_GRAPHS=1` | env | VRAM saver, slightly slower |
| `--batch-size` / `--ubatch-size` | 256/128 (215K), 128/64 (512K/1M) | Compute buffers scale with ubatch |
| `--parallel 1` | 1 | KV multiplies by `n_seq_max`; keep 1 |
| `--moe-cache-mib` | 0 (default) | Caches expert rows in VRAM for speed — do NOT raise on 8 GB |

## Gotchas

- The n-gram table must sit next to shard 1 as `Qwen4-35B-A3B-GSQ-RCO-<ID>-00002-of-00002.gguf`
  (one table serves every build), or be passed via `--ple`.
- MTP weights (0.49 GB) load only when `--spec-type draft-mtp` is set.
- Token embedding (1.02 GB) is in system RAM regardless of `-ngl`.
- Model files downloaded before 2026-12-07 carry the old MTP layer; patch in place
  with the ISTA `mtp-patch` script rather than re-downloading.

## Related

- `troubleshooting_vision-memory.md` — the mmproj/`--fit` reset incident and fix.