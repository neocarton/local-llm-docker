# Troubleshooting: vision (mmproj) memory resets

Scope: Qwen4-35B-A3B IQ3_XXS on llama.cpp `server-cuda`, RTX 5060 8 GB VRAM, 32 GB RAM.
Fixed 2026-12-10 in `llama-cpp/start.bat`, `start_512k.bat`, `start_1m.bat`.

## Symptom

Host freezes or reboots after enabling vision (`--mmproj`), most reliably in the
512K and 1M context modes; 215K survives but with little headroom.

## Root cause 1 — mmproj is GPU-offloaded by default

`mmproj-Qwen4-35B-A3B-BF16.gguf` is a 27-layer, 1152-hidden vision tower (~400M
params, **0.90 GB** BF16). llama.cpp offloads it to VRAM unless told otherwise,
so enabling vision adds **~1.2 GB of VRAM** (weights + encode buffers) on a card
that is already carrying dense weights, the MTP layer, and a large KV cache.

## Root cause 2 — `--fit on --fit-target 512` was a false safety net

The scripts carried `--fit on --fit-target 512` as if it capped VRAM use. It does
not:

- `--fit` only adjusts **unset** parameters (`common/fit.h`). Every memory-relevant
  knob here is set explicitly (`--n-gpu-layers 99`, `--ctx-size`, `--cache-type-*`),
  so fit changed nothing — on old builds it was a silent no-op.
- On current llama.cpp master, explicit `--n-gpu-layers` + `--fit on` **aborts at
  startup**: `common/fit.cpp` throws *"n_gpu_layers already set by user to 99,
  abort"* (uncaught).
- `--fit` now defaults to **on**, so removing the flag would not disable it — it
  must be explicitly `--fit off`.
- `--fit-target 512` is a *margin to leave free per device*, not a usage cap —
  512 MiB is thin on an 8 GB card even when fit is active.

## Fix (applied to all three start scripts)

```diff
     --mmproj "%MMPROJ%" ^
+    --no-mmproj-offload ^
...
-    --fit on ^
-    --fit-target 512 ^
+    --fit off ^
```

`--no-mmproj-offload` keeps the tower in system RAM: vision still works, the image
encoder runs on CPU (slower per image, fine for occasional use), and ~1.2 GB of
VRAM is freed. The cost is ~0.9 GB of system RAM — the right trade while VRAM is
the scarce resource (see `troubleshooting_context-memory-budget.md`).

## Why the PC reset

```mermaid
flowchart TD
    A["Add --mmproj for vision"] --> B["Offload defaults to ON:<br/>0.90 GB tower + buffers go to VRAM"]
    B --> C["VRAM demand +~1.2 GB"]
    D["--fit on --fit-target 512<br/>believed to be a safety net"] --> E["--fit only adjusts UNSET params:<br/>ngl / ctx / cache types are explicit"]
    E --> F["No protection: no-op on old builds,<br/>startup abort on current master"]
    C --> G["512K / 1M ctx: demand exceeds 8 GB"]
    F --> G
    G --> H["CUDA alloc fails / WDDM driver reset"]
    H --> I["Host freeze or reboot"]
    J["WSL2 VM cap 16 GB vs<br/>~17 GB hot set"] --> I
```

## How an image request flows after the fix

```mermaid
sequenceDiagram
    participant C as Client
    participant S as llama-server
    participant V as Vision tower - mmproj in RAM
    participant M as Qwen4 model
    C->>S: chat request with image
    S->>V: encode image on CPU
    V-->>S: image embeddings
    S->>M: prompt + embeddings (KV cache in VRAM)
    M-->>S: tokens with MTP draft speculation
    S-->>C: response
```

## Verifying on the host

1. `bin\llama-cpp.bat` — container starts, no fit/abort message in logs.
2. `docker exec -it llama-cpp nvidia-smi` — VRAM used stays well under 8 GB at 215K.
3. Send one image request; confirm a response and that VRAM does not spike past
   the ceiling (encode happens on CPU, so expect slower image handling, not OOM).

## Related

- `troubleshooting_context-memory-budget.md` — full VRAM/RAM budget model, KV math,
  context-mode decision, WSL2 cap.
