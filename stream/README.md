# RDT direct screen stream

This package sends the Ubuntu VM's selected screen/window to the Raspberry Pi 4 using browser WebRTC.

## Connection design

- Video is sent directly between the two browsers over WebRTC.
- ICE uses one configurable STUN server for NAT discovery. The default is `stun:stun.l.google.com:19302`.
- No TURN server is configured, so video is never relayed by a TURN server. If direct ICE connectivity is blocked by the networks, the connection fails instead of relaying.
- There is no signaling server. Copy the offer from Ubuntu to the Pi 4, then copy the answer back to Ubuntu. The offer/answer contains connection candidates and temporary ICE credentials; share it only with the intended Pi 4 and do not post it publicly.
- The STUN service can see the public source IP used for discovery. It does not receive the video stream.
- No router port forwarding is required. The local page server binds to `127.0.0.1` only.
- Video only is sent; audio is disabled.

## Ubuntu VM on Windows

Extract the bundle somewhere visible inside the Ubuntu VM, open a terminal in its folder, and run:

```sh
bash scripts/start-ubuntu-sender.sh
```

In the browser, select **Ubuntu screen sender**, click **Start screen share**, and choose the Ubuntu screen or window. Copy the offer text to the Pi 4 receiver.

## Raspberry Pi 4

On the RDT OS desktop, open **RDT Stream Receiver**. Paste the Ubuntu offer and create an answer. Copy the answer back to Ubuntu and apply it there. The Pi 4 video window should show the selected Ubuntu screen after the connection reaches “connected”.

If the Pi image does not include the receiver app, the same script can run from the extracted bundle with:

```sh
RDT_STREAM_APP_DIR="$PWD/stream" bash scripts/start-pi-receiver.sh
```

The STUN server must be reachable over outbound UDP. STUN-only direct connectivity cannot work through every NAT or carrier network; this build intentionally has no relay fallback.
