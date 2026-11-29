#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
PROJECT_DIR="$(cd -- "${SCRIPT_DIR}/.." && pwd -P)"
WEB_DIR="${PROJECT_DIR}/stream"
PORT="${RDT_STREAM_PORT:-8765}"
URL="http://127.0.0.1:${PORT}/rdt-p2p.html?mode=send"

if [[ ! -f "${WEB_DIR}/rdt-p2p.html" ]]; then
    echo "Could not find stream/rdt-p2p.html next to this script." >&2
    exit 1
fi

if ! command -v python3 >/dev/null 2>&1; then
    echo "python3 is required to open the local sender page." >&2
    exit 1
fi

python3 -m http.server "${PORT}" \
    --bind 127.0.0.1 \
    --directory "${WEB_DIR}" &
SERVER_PID=$!
cleanup() {
    kill "${SERVER_PID}" 2>/dev/null || true
}
trap cleanup EXIT INT TERM

for _ in {1..30}; do
    if ! kill -0 "${SERVER_PID}" 2>/dev/null; then
        echo "Could not start the local web page server on port ${PORT}." >&2
        exit 1
    fi
    if (echo >"/dev/tcp/127.0.0.1/${PORT}") >/dev/null 2>&1; then
        break
    fi
    sleep 0.2
done

echo "Ubuntu screen sender is ready at ${URL}"
echo "This server listens on this Ubuntu VM only; it does not open a router port."
if command -v xdg-open >/dev/null 2>&1; then
    xdg-open "${URL}" >/dev/null 2>&1 || true
else
    echo "Open the URL above in a browser inside the Ubuntu VM."
fi
echo "Leave this terminal running while streaming. Press Ctrl+C to stop."
wait "${SERVER_PID}"
