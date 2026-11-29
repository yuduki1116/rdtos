#!/usr/bin/env bash
set -Eeuo pipefail

APP_DIR="${RDT_STREAM_APP_DIR:-/usr/local/share/rdt-os}"
PORT="${RDT_STREAM_PORT:-8765}"
URL="http://127.0.0.1:${PORT}/rdt-p2p.html?mode=receive"

if [[ ! -f "${APP_DIR}/rdt-p2p.html" ]]; then
    echo "Could not find ${APP_DIR}/rdt-p2p.html." >&2
    exit 1
fi

if ! command -v python3 >/dev/null 2>&1; then
    echo "python3 is required to open the local receiver page." >&2
    exit 1
fi

python3 -m http.server "${PORT}" \
    --bind 127.0.0.1 \
    --directory "${APP_DIR}" &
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

echo "Pi 4 receiver is ready at ${URL}"
echo "The local page server is bound to 127.0.0.1 only."
if command -v chromium >/dev/null 2>&1; then
    chromium --no-first-run --disable-session-crashed-bubble --start-fullscreen "${URL}"
elif command -v xdg-open >/dev/null 2>&1; then
    xdg-open "${URL}" >/dev/null 2>&1 || true
    echo "Close this terminal when you finish receiving the stream."
    wait "${SERVER_PID}"
else
    echo "Open the URL above in Chromium on the Pi 4."
    wait "${SERVER_PID}"
fi
