# llama-cpp-nariq

NariQ trellis-coded **Qwen3.8-27B** (3.0 / 2.5 / 2.0 bits per weight) served by the
[nari-llama.cpp fork](https://github.com/nari-labs/nari-llama.cpp) — a llama.cpp fork
required to load NariQ GGUFs. Stock llama.cpp, Ollama and LM Studio cannot load these
files. Paper: [arXiv:2611.26157](https://arxiv.org/abs/2611.26157).

The 3.0 bpw file (10.1 GB) matches the 53.8 GB BF16 checkpoint on long-horizon agentic
benchmarks (DeepSWE, Terminal-Bench 2.1, AIME, RealWorldQA).

## Prerequisites

1. Fork source checkout in `nari-llama.cpp/` (gitignored, like `llama-cpp-prismml/llama.cpp`):

    ```bat
    git clone --depth 1 --branch b12431-nariv0 https://github.com/nari-labs/nari-llama.cpp nari-llama.cpp
    ```

2. Model files (10.1 GB + 0.93 GB vision projector):

    ```bat
    ..\bin\download_hf_model.bat --model "nari-labs/Qwen3.8-27B-NariQ-GGUF" --file "Qwen3.8-27B-NariQ-3.0bpw.gguf"
    ..\bin\download_hf_model.bat --model "nari-labs/Qwen3.8-27B-NariQ-GGUF" --file "Qwen3.8-27B-NariQ-mmproj-BF16.gguf"
    ```

## Build

```bat
build.bat
```

Builds `llama.cpp:nariq-server-cuda` from the fork's `.devops/cuda.Dockerfile`
(`--target server`; CUDA 12.8, entrypoint `llama-server`, healthcheck on `:8080/health`).

## Start / stop / logs

```bat
start.bat    :: container llama-cpp-nariq, API at http://localhost:8089/
stop.bat
log.bat
attach.bat
```

Server args are in `env.bat`: `-ngl 99 -c 131072 --jinja`, thinking-mode sampling
(`--temp 1.0 --top-p 0.95 --top-k 20 --min-p 0`), `--mmproj` vision projector,
`--metrics`. In-container port is 8080 (published to `HOST_PORT`).

### Long context variants (512K / 1M)

```bat
start_512k.bat
start_1m.bat
```

The native context is 262,144; these extend further with YaRN rope scaling
(`--yarn-orig-ctx 262144 --rope-scale 4`), a `qwen35.context_length` override
(the arch key Qwen3.8 uses), a q4_0 KV cache and flash attention.

GPU memory (3.0 bpw weights 10.1 GB + projector 0.9 GB + q4_0 KV ~9.2 KB/token):

| Script | Context | KV type | Total ≈ |
|---|---:|---|---:|
| `start.bat` | 131K | BF16 (~64 KB/token) | 20 GB |
| `start_512k.bat` | 512K | q4_0 | 16 GB |
| `start_1m.bat` | 1M | q4_0 | 21 GB |

1M fits a 24 GB card but is tight (display, other containers, CUDA overhead);
comfortable on 32 GB. No MTP draft flags — the NariQ files ship without the MTP
module.

## Model switching / sizing

Edit `env.bat`:

| File | `MODEL` | Size | Fits (24 GB, with projector) |
|---|---|---:|---:|
| 3.0 bpw (default) | `Qwen3.8-27B-NariQ-3.0bpw.gguf` | 10.1 GB | ~135K ctx |
| 2.5 bpw | `Qwen3.8-27B-NariQ-2.5bpw.gguf` | 8.4 GB | ~160K ctx |
| 2.0 bpw | `Qwen3.8-27B-NariQ-2.0bpw.gguf` | 6.8 GB | ~184K ctx |

Full 262K context needs ~30 / 28 / 27 GB GPU memory respectively. Lower `CTX_SIZE`
if a display or another container shares the GPU. `PARALLEL=1` by default — the BF16
KV cache grows ~64 KB/token, so `-np 4` at 131K context needs ~34 GB.

Notes:

- No MTP (multi-token prediction) module in the NariQ files.
- LoRA adapters on NariQ weights are rejected.
- Fork is tuned for SM120 (RTX PRO 6000); other NVIDIA cards (Ampere/Ada/Hopper) run
  but are slower than comparable stock GGUFs for now. Optional speed flags from the
  model card: `-fa on -ctk bf16 -ctv bf16`.
- Container needs NVIDIA Container Toolkit (`--gpus all`).
