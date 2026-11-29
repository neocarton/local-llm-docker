@echo off
setlocal enabledelayedexpansion

call env.bat

echo Starting %CONTAINER_NAME% (512K context)...
echo   Model: %MODEL%

docker run -d ^
    --gpus all ^
    --env NVIDIA_VISIBLE_DEVICES=all ^
    --env GGML_CUDA_DISABLE_GRAPHS=1 ^
    --volume "%MODELS_DIR%:/models:ro" ^
    --volume "%KV_CACHE_DIR%:/.kv_cache" ^
    --publish %HOST_PORT%:8080 ^
    --rm ^
    --name %CONTAINER_NAME% ^
    %IMAGE% ^
    --port 8080 ^
    --host 0.0.0.0 ^
    -m "%MODEL%" ^
    --mmproj "%MMPROJ%" ^
    --jinja ^
    --ctx-size 512000 ^
    --override-kv qwen35.context_length=int:512000 ^
    --yarn-orig-ctx 262144 ^
    --rope-scale 4 ^
    --rope-scaling yarn ^
    --cache-type-k q4_0 ^
    --cache-type-v q4_0 ^
    --flash-attn on ^
    --parallel 1 ^
    --batch-size 128 ^
    --ubatch-size 64 ^
    --fit-target 256 ^
    --load-mode mmap ^
    --no-repack ^
    --metrics

if %errorlevel% equ 0 (
    echo Container %CONTAINER_NAME% started successfully.
    echo Llama.cpp API available at: http://localhost:%HOST_PORT%/
) else (
    echo Failed to start container %CONTAINER_NAME%.
)
echo.
