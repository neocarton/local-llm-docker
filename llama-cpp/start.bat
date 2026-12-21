@echo off
setlocal enabledelayedexpansion

call env.bat

echo Starting %CONTAINER_NAME%...
echo   Model: %MODEL%

docker run ^
    --gpus all ^
    --env NVIDIA_VISIBLE_DEVICES=all ^
    --env GGML_CUDA_DISABLE_GRAPHS=1 ^
    --volume "%MODELS_DIR%:/models:ro" ^
    --volume "%CHAT_TEMPLATES_DIR%:/chat-templates:ro" ^
    --volume "%KV_CACHE_DIR%:/.kv_cache" ^
    --publish %HOST_PORT%:8080 ^
    --rm ^
    --name %CONTAINER_NAME% ^
    %IMAGE% ^
    --port 8080 ^
    --model "%MODEL%" ^
    --mmproj "%MMPROJ%" ^
    --no-mmproj-offload ^
    --jinja ^
    --reasoning-effort xhigh ^
    --ctx-size 215000 ^
    --flash-attn on ^
    --cache-type-k q4_0 ^
    --cache-type-v q4_0 ^
    --spec-type draft-mtp ^
    --spec-draft-n-max 3 ^
    --parallel 1 ^
    --batch-size 256 ^
    --ubatch-size 128 ^
    --mtmd-batch-max-tokens 1024 ^
    --image-min-tokens 1024 ^
    --fit on ^
    --fit-target 1024 ^
    --load-mode mmap ^
    --metrics

if %errorlevel% equ 0 (
    echo Container %CONTAINER_NAME% started successfully.
    echo Llama.cpp API available at: http://localhost:%HOST_PORT%/
) else (
    echo Failed to start container %CONTAINER_NAME%.
)
echo.
