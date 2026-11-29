@echo off

call ../env.bat

:: ============================================================
:: llama-cpp-nariq
:: NariQ trellis-coded Qwen3.8-27B on the nari-llama.cpp fork (CUDA)
:: Fork is required: stock llama.cpp / Ollama / LM Studio cannot load NariQ GGUFs.
:: ============================================================

set IMAGE=llama.cpp:nariq-server-cuda
set CONTAINER_NAME=llama-cpp-nariq
set HOST_PORT=8089
set MODEL="/models/nari-labs/Qwen3.8-27B-NariQ-GGUF/Qwen3.8-27B-NariQ-3.0bpw.gguf"
set MMPROJ="/models/nari-labs/Qwen3.8-27B-NariQ-GGUF/Qwen3.8-27B-NariQ-mmproj-BF16.gguf"
set GPU_LAYERS=99
set CTX_SIZE=131072
set PARALLEL=1

set MODELS_DIR=%LOCAL_LLM_DATA_BASE_DIR%/models
set KV_CACHE_DIR=%LOCAL_LLM_DATA_BASE_DIR%/.kv_cache
