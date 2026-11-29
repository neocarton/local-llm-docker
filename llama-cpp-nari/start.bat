@echo off
setlocal enabledelayedexpansion

call env.bat

echo Starting %CONTAINER_NAME%...
echo   Model: %MODEL%

docker run -d ^
    --gpus all ^
    --env NVIDIA_VISIBLE_DEVICES=all ^
    --volume "%MODELS_DIR%:/models:ro" ^
    --publish %HOST_PORT%:8080 ^
    --rm ^
    --name %CONTAINER_NAME% ^
    %IMAGE% ^
    --host 0.0.0.0 ^
    --port 8080 ^
    -m %MODEL% ^
    --mmproj %MMPROJ% ^
    --jinja ^
    -ngl %GPU_LAYERS% ^
    -c %CTX_SIZE% ^
    -np %PARALLEL% ^
    --temp 1.0 ^
    --top-p 0.95 ^
    --top-k 20 ^
    --min-p 0 ^
    --metrics

if %errorlevel% equ 0 (
    echo Container %CONTAINER_NAME% started successfully.
    echo Llama.cpp API available at: http://localhost:%HOST_PORT%/
) else (
    echo Failed to start container %CONTAINER_NAME%.
)
echo.
