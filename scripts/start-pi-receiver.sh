#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
STUN_HELPER="${SCRIPT_DIR}/rdt-srt-stun.py"
if [[ ! -f "${STUN_HELPER}" ]]; then
    STUN_HELPER="/usr/local/lib/rdt-os/rdt-srt-stun.py"
fi
LOCAL_PORT="${RDT_LOCAL_PORT:-9999}"
LATENCY="${RDT_SRT_LATENCY:-100}"
if [[ ! "${LATENCY}" =~ ^[0-9]+$ ]] || ((LATENCY < 20 || LATENCY > 5000)); then
    echo "RDT_SRT_LATENCY must be a number of milliseconds from 20 to 5000." >&2
    exit 1
fi
LATENCY_US=$((LATENCY * 1000))
STUN_SERVER="${RDT_STUN_SERVER:-stun.l.google.com:19302}"

for tool in ffplay srt-live-transmit python3; do
    if ! command -v "${tool}" >/dev/null 2>&1; then
        echo "${tool} is required. Install ffmpeg, srt-tools, and python3 first." >&2
        exit 1
    fi
done
if [[ ! -f "${STUN_HELPER}" ]]; then
    echo "Could not find the RDT STUN address helper next to this script or in /usr/local/lib/rdt-os." >&2
    exit 1
fi

echo "Finding this Pi's external UDP address on port ${LOCAL_PORT}..."
LOCAL_ENDPOINT="$(python3 "${STUN_HELPER}" --port "${LOCAL_PORT}" --server "${STUN_SERVER}")"
echo "Pi endpoint: ${LOCAL_ENDPOINT}"
read -r -p "Ubuntu VM's public IPv4:UDP-port: " PEER_ENDPOINT
if [[ ! "${PEER_ENDPOINT}" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}:[0-9]{1,5}$ ]]; then
    echo "Enter an IPv4 address followed by a port, for example 203.0.113.12:9999." >&2
    exit 1
fi
PEER_IP="${PEER_ENDPOINT%:*}"
PEER_PORT="${PEER_ENDPOINT##*:}"
if ! python3 - "${PEER_IP}" "${PEER_PORT}" <<'PY'
import ipaddress
import sys

try:
    ipaddress.IPv4Address(sys.argv[1])
    port = int(sys.argv[2])
    if not 1 <= port <= 65535:
        raise ValueError
except ValueError:
    raise SystemExit(1)
PY
then
    echo "The Ubuntu address or port is invalid." >&2
    exit 1
fi

if [[ -z "${RDT_STREAM_KEY:-}" ]]; then
    read -r -s -p "Shared key shown once by the Ubuntu sender: " RDT_STREAM_KEY
    echo
fi
if [[ ! "${RDT_STREAM_KEY}" =~ ^[A-Za-z0-9]{10,79}$ ]]; then
    echo "The shared key must contain 10 to 79 letters or numbers." >&2
    exit 1
fi

SRT_URL="srt://${PEER_IP}:${PEER_PORT}?mode=rendezvous&port=${LOCAL_PORT}&transtype=live&latency=${LATENCY_US}&pbkeylen=16&passphrase=${RDT_STREAM_KEY}"
echo "Waiting for the Ubuntu desktop stream. Press Ctrl+C in this terminal to stop."
trap 'exit 0' INT TERM

while true; do
    if srt-live-transmit "${SRT_URL}" file://con | \
        ffplay -hide_banner -loglevel warning -nostdin -fs \
            -fflags nobuffer -flags low_delay -framedrop -autoexit -i pipe:0; then
        :
    fi
    echo "The direct link closed; retrying in 3 seconds..."
    sleep 3
done
