# RDT OS 画面共有

Raspberry Pi 4 のデスクトップへ、QEMU 上の Ubuntu デスクトップ画面を直接送ります。転送には FFmpeg、H.264、MPEG-TS、SRT/UDP を使います。ブラウザー、HTTP、WebRTC、Tailscale、映像リレーは使いません。音声は送りません。

## 接続方式

- Ubuntu と Pi がそれぞれ UDP で STUN に問い合わせ、自分の外部 IPv4 アドレスとポートを表示します。STUN は接続先を見つけるためだけに使い、映像は受け取りません。
- 表示された `IP:ポート` を相手側へ手入力し、Ubuntu が表示する共有キーを Pi に入力します。映像は SRT の暗号化を有効にして、2台間へ直接送ります。
- SRT rendezvous では両端が同時に接続を試します。通常はルーターのポート転送設定なしで接続できます。
- 厳しいファイアウォール、対称型 NAT、携帯回線の CGNAT などでは直接接続できない場合があります。QEMU のユーザーモードネットワークも NAT を重ねるため、環境によって接続を妨げることがあります。この構成には中継サーバーがないため、その場合は通信できません。
- STUN サーバーには問い合わせ時の公開 IP と UDP ポートが見えます。映像データは送信しません。

## Raspberry Pi 4

1. GitHub Actions の最新ビルドから `rdt-os-pi4-srt-p2p` をダウンロードし、イメージを書き込んで Pi 4 を起動します。
2. デスクトップの **RDT Stream Receiver** を開きます。端末に Pi の `IP:ポート` が表示されたら控えて、そのまま待ちます。

## Windows 上の QEMU / Ubuntu

QEMU の既存 Ubuntu ディスクを使います。PowerShell から必要なら次のスクリプトで起動できます。QEMU の画面は最小化されます。初回設定や接続情報の入力時はウィンドウを一度戻してください。

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\start-ubuntu-qemu.ps1 "C:\path\to\ubuntu.qcow2"
```

Ubuntu のデスクトップにログインし、**Ubuntu on Xorg** セッションを選びます。ビルド成果物の `scripts` フォルダーを Ubuntu VM から見える場所に置き、端末で実行します。

```sh
bash scripts/start-ubuntu-sender.sh
```

Ubuntu の公開 `IP:ポート` と共有キーが表示されたら、Pi の端末で求められている Ubuntu の `IP:ポート` と共有キーを入力します。Ubuntu 側の質問には控えておいた Pi の `IP:ポート` を入力します。接続がそろうと Pi の画面に Ubuntu デスクトップが表示されます。

Ubuntu の送信スクリプトは X11 デスクトップを取り込みます。QEMU の画面を最小化した状態でも、Windows が起きていて Ubuntu のデスクトップセッションが動作中なら送信できます。Windows が本当にスリープすると QEMU も一時停止し、映像は止まります。画面を消して使う場合は、Windows の電源設定でディスプレイ消灯とスリープを別々に設定してください。

初期値は 720p 以下、30 fps、4 Mbps、SRT 遅延 100 ms です。必要に応じて Ubuntu で次の環境変数を設定してから送信スクリプトを起動できます。`RDT_SRT_LATENCY` の単位は ms です。

```sh
RDT_FPS=24 RDT_BITRATE=2500k RDT_SRT_LATENCY=150 bash scripts/start-ubuntu-sender.sh
```

## ビルド

Windows では `build.bat` を実行します。WSL の Ubuntu が Raspberry Pi OS 64-bit イメージを作り、GitHub Actions でも同じビルドを実行できます。Pi イメージには `ffplay`、`srt-live-transmit` と受信ランチャーを含めます。

接続条件の参考: [FFmpeg X11 取り込み](https://ffmpeg.org/ffmpeg-devices.html#x11grab)、[FFmpeg SRT オプション](https://ffmpeg.org/ffmpeg-protocols.html#srt)、[SRT rendezvous 接続](https://github.com/Haivision/srt/blob/master/docs/apps/srt-live-transmit.md)、[QEMU ネットワーク方式](https://www.qemu.org/docs/master/system/qemu-manpage.html#network-options)。
