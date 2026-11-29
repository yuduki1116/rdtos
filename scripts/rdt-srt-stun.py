#!/usr/bin/env python3
"""Discover this device's IPv4 UDP mapping with a small RFC 5389 STUN probe."""

from __future__ import annotations

import argparse
import secrets
import socket
import struct
import sys

MAGIC_COOKIE = 0x2112A442


def stun_address(sock: socket.socket, server: str, server_port: int) -> tuple[str, int]:
    addresses = socket.getaddrinfo(server, server_port, socket.AF_INET, socket.SOCK_DGRAM)
    if not addresses:
        raise RuntimeError(f"Could not resolve STUN server: {server}")
    target = addresses[0][4]

    transaction_id = secrets.token_bytes(12)
    request = struct.pack("!HHI12s", 0x0001, 0, MAGIC_COOKIE, transaction_id)
    sock.settimeout(4.0)
    sock.sendto(request, target)
    response, source = sock.recvfrom(2048)

    if source[0] != target[0] or len(response) < 20:
        raise RuntimeError("Received an invalid STUN response")
    message_type, message_length, cookie = struct.unpack("!HHI", response[:8])
    if message_type != 0x0101 or cookie != MAGIC_COOKIE or response[8:20] != transaction_id:
        raise RuntimeError("The STUN server returned an unexpected response")
    if message_length > len(response) - 20:
        raise RuntimeError("The STUN response is incomplete")

    end = 20 + message_length
    offset = 20
    while offset + 4 <= end:
        attr_type, attr_length = struct.unpack("!HH", response[offset : offset + 4])
        value_start = offset + 4
        value_end = value_start + attr_length
        if value_end > end:
            break
        value = response[value_start:value_end]

        if attr_type in (0x0020, 0x0001) and len(value) >= 8:
            family = value[1]
            if family != 0x01:
                offset = value_end + ((4 - attr_length % 4) % 4)
                continue
            port = struct.unpack("!H", value[2:4])[0]
            packed_ip = value[4:8]
            if attr_type == 0x0020:
                port ^= MAGIC_COOKIE >> 16
                mask = struct.pack("!I", MAGIC_COOKIE)
                packed_ip = bytes(a ^ b for a, b in zip(packed_ip, mask))
            return socket.inet_ntop(socket.AF_INET, packed_ip), port

        offset = value_end + ((4 - attr_length % 4) % 4)

    raise RuntimeError("The STUN response did not contain an IPv4 mapped address")


def main() -> int:
    parser = argparse.ArgumentParser(description="Print this device's public IPv4:UDP-port mapping")
    parser.add_argument("--port", type=int, default=9999, help="local UDP port to probe (default: 9999)")
    parser.add_argument(
        "--server",
        default="stun.l.google.com:19302",
        help="STUN host:port (default: stun.l.google.com:19302)",
    )
    args = parser.parse_args()

    try:
        if not 1 <= args.port <= 65535:
            raise ValueError("The local port must be between 1 and 65535")
        server, separator, port_text = args.server.rpartition(":")
        if not separator or not server or not port_text.isdigit():
            raise ValueError("STUN server must be written as host:port")
        server_port = int(port_text)
        if not 1 <= server_port <= 65535:
            raise ValueError("The STUN server port must be between 1 and 65535")

        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
            sock.bind(("0.0.0.0", args.port))
            address, mapped_port = stun_address(sock, server, server_port)
        print(f"{address}:{mapped_port}")
        return 0
    except (OSError, RuntimeError, ValueError) as exc:
        print(f"STUN discovery failed: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
