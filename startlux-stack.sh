#!/bin/sh
# startlux-stack: llama.cpp (GPU) + startlux-decide в одном процессе для dinit
# Модель: StartLux-Decision v1.1 4B AutoThink

MODEL_NAME="StartLux-Decision-v1.1-4B-AutoThink"
MODEL_GGUF="${MODEL_NAME}-Q4_K_M.gguf"
LLAMA_IMAGE="ghcr.io/ggml-org/llama.cpp:server-cuda"
STARTLUX_IMAGE="localhost/startlux-decide:1.1.0"

cleanup() {
    podman stop -t 5 startlux-decide 2>/dev/null
    podman stop -t 5 llama-server    2>/dev/null
    exit 0
}
trap cleanup TERM INT

podman rm -f startlux-decide llama-server 2>/dev/null

podman network exists backend || podman network create backend

podman run -d --name llama-server \
    --network backend \
    --device nvidia.com/gpu=all \
    -v "$HOME/.models:/models:ro" \
    -p 8080:8080 \
    "$LLAMA_IMAGE" \
    -m "/models/$MODEL_GGUF" \
    --host 0.0.0.0 --port 8080 \
    --n-gpu-layers 15 \
    -fa off \
    -c 2048 --parallel 1 --ctx-checkpoints 0 -b 1024 -ub 512

until curl -sf http://127.0.0.1:8080/health >/dev/null 2>&1; do
    podman container exists llama-server || { echo "llama-server умер при загрузке"; exit 1; }
    sleep 2
done
echo "llama-server готов"

podman run -d --name startlux-decide \
    --network backend \
    -e STARTLUX_LLAMACPP_BIDIR=server \
    -p 127.0.0.1:8090:8090 \
    -v "$HOME/.models:/models:ro" \
    "$STARTLUX_IMAGE" \
    serve --model "/models/$MODEL_NAME" \
    --backend llamacpp --llamacpp-url http://llama-server:8080 \
    --host 0.0.0.0 --port 8090 \
    --think-mode auto

while podman container exists llama-server >/dev/null 2>&1 \
   && podman container exists startlux-decide >/dev/null 2>&1; do
    sleep 5
done
echo "один из контейнеров исчез — перезапуск стека"
exit 1
