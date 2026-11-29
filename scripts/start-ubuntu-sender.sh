#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
STUN_HELPER="${SCRIPT_DIR}/rdt-srt-stun.py"
LOCAL_PORT="${RDT_LOCAL_PORT:-9999}"
FPS="${RDT_FPS:-30}"
BITRATE="${RDT_BITRATE:-4M}"
LATENCY="${RDT_SRT_LATENCY:-100}"
if [[ ! "${LATENCY}" =~ ^[0-9]+$ ]] || ((LATENCY < 20 || LATENCY > 5000)); then
    echo "RDT_SRT_LATENCY must be a number of milliseconds from 20 to 5000." >&2
    exit 1
fi
LATENCY_US=$((LATENCY * 1000))
STUN_SERVER="${RDT_STUN_SERVER:-stun.l.google.com:19302}"

for tool in ffmpeg srt-live-transmit python3 xrandr; do
    if ! command -v "${tool}" >/dev/null 2>&1; then
        echo "${tool} is required. Install ffmpeg, srt-tools, python3, and xrandr first." >&2
        exit 1
    fi
done

if [[ -z "${DISPLAY:-}" ]]; then
    echo "No X11 desktop is available. Log in to Ubuntu's 'Ubuntu on Xorg' session first." >&2
    exit 1
fi
if [[ "${XDG_SESSION_TYPE:-x11}" == "wayland" ]]; then
    echo "This sender captures X11. Select 'Ubuntu on Xorg' at the login screen, then retry." >&2
    exit 1
fi

DISPLAY_SIZE="${RDT_CAPTURE_SIZE:-$(xrandr --current | awk '/ connected/ {for (i=1;i<=NF;i++) if ($i ~ /^[0-9]+x[0-9]+\+/) {sub(/\+.*/, "", $i); print $i; exit}}')}"
if [[ ! "${DISPLAY_SIZE}" =~ ^[0-9]+x[0-9]+$ ]]; then
    echo "Could not read the Ubuntu desktop size from xrandr. Set RDT_CAPTURE_SIZE=WIDTHxHEIGHT." >&2
    exit 1
fi

echo "Finding the Ubuntu VM's external UDP address on port ${LOCAL_PORT}..."
LOCAL_ENDPOINT="$(python3 "${STUN_HELPER}" --port "${LOCAL_PORT}" --server "${STUN_SERVER}")"
echo "Ubuntu endpoint: ${LOCAL_ENDPOINT}"

if [[ -z "${RDT_STREAM_KEY:-}" ]]; then
    RDT_STREAM_KEY="$(python3 -c 'import secrets; print(secrets.token_hex(16))')"
    echo "Shared key for the Pi (copy this once): ${RDT_STREAM_KEY}"
fi
if [[ ! "${RDT_STREAM_KEY}" =~ ^[A-Za-z0-9]{10,79}$ ]]; then
    echo "The shared key must contain 10 to 79 letters or numbers." >&2
    exit 1
fi

read -r -p "Pi's public IPv4:UDP-port (shown by its receiver): " PEER_ENDPOINT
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
    echo "The Pi address or port is invalid." >&2
    exit 1
fi

SRT_URL="srt://${PEER_IP}:${PEER_PORT}?mode=rendezvous&port=${LOCAL_PORT}&transtype=live&latency=${LATENCY_US}&pbkeylen=16&passphrase=${RDT_STREAM_KEY}"
echo "Streaming ${DISPLAY_SIZE} at ${FPS} fps, up to ${BITRATE}. Press Ctrl+C to stop."
trap 'exit 0' INT TERM

while true; do
    if ffmpeg -hide_banner -loglevel warning -nostdin \
        -f x11grab -framerate "${FPS}" -video_size "${DISPLAY_SIZE}" -i "${DISPLAY:-:0.0}" \
        -an -vf "scale=w='min(1280,iw)':h='min(720,ih)':force_original_aspect_ratio=decrease:force_divisible_by=2" \
        -c:v libx264 -preset ultrafast -tune zerolatency -profile:v baseline \
        -pix_fmt yuv420p -g "${FPS}" -keyint_min "${FPS}" \
        -b:v "${BITRATE}" -maxrate "${BITRATE}" -bufsize 1M \
        -f mpegts pipe:1 | srt-live-transmit file://con "${SRT_URL}"; then
        :
    fi
    echo "The direct link closed; retrying in 3 seconds..."
    sleep 3
done
