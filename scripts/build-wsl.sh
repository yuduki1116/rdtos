#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
PROJECT_DIR="$(cd -- "${SCRIPT_DIR}/.." && pwd -P)"

if [[ "$(uname -s)" != "Linux" ]]; then
    echo "Run this builder from Ubuntu on WSL or another Debian-based Linux system." >&2
    exit 1
fi

if ! command -v apt-get >/dev/null 2>&1; then
    echo "This builder expects an Ubuntu or Debian WSL distribution." >&2
    exit 1
fi

if ! command -v sudo >/dev/null 2>&1; then
    echo "sudo is required to install pi-gen dependencies and build the image." >&2
    exit 1
fi

# Keep pi-gen's large working tree on WSL's Linux filesystem. pi-gen warns
# against building on the Windows-mounted /mnt/c filesystem.
PIGEN_HOME="${HOME}/.cache/rdt-os"
PIGEN_DIR="${PIGEN_HOME}/pi-gen-arm64"
mkdir -p "${PIGEN_HOME}"

required_packages=(
    coreutils quilt parted qemu-user-binfmt debootstrap zerofree zip
    dosfstools e2fsprogs libarchive-tools libcap2-bin grep rsync xz-utils
    file git curl bc gpg pigz xxd arch-test bmap-tools kmod
)

missing_packages=()
for package in "${required_packages[@]}"; do
    if ! dpkg-query -W -f='${Status}' "${package}" 2>/dev/null | grep -q 'install ok installed'; then
        missing_packages+=("${package}")
    fi
done

if ((${#missing_packages[@]})); then
    echo "Installing pi-gen build dependencies. sudo may ask for your Linux password."
    sudo apt-get update
    sudo apt-get install -y "${missing_packages[@]}"
fi

if [[ ! -d "${PIGEN_DIR}/.git" ]]; then
    git clone --depth 1 --branch arm64 https://github.com/RPi-Distro/pi-gen.git "${PIGEN_DIR}"
else
    git -C "${PIGEN_DIR}" fetch --depth 1 origin arm64
    git -C "${PIGEN_DIR}" checkout -B arm64 origin/arm64
fi

RDT_STAGE="${PIGEN_DIR}/stage3/99-rdt"
mkdir -p "${RDT_STAGE}"

cat > "${RDT_STAGE}/00-packages" <<'PACKAGES'
ffmpeg
gstreamer1.0-tools
gstreamer1.0-plugins-base
gstreamer1.0-plugins-good
gstreamer1.0-libav
mpv
v4l-utils
PACKAGES

cat > "${RDT_STAGE}/00-run-chroot.sh" <<'CHROOT_SCRIPT'
#!/bin/bash -e
install -d /etc/rdt-os
cat > /etc/rdt-os/profile <<'PROFILE'
name=RDT OS
target=Raspberry Pi 4, 64-bit
video=ffmpeg,gstreamer,mpv
PROFILE
CHROOT_SCRIPT
chmod +x "${RDT_STAGE}/00-run-chroot.sh"

cat > "${PIGEN_DIR}/config" <<'CONFIG'
IMG_NAME='rdt-os'
PI_GEN_RELEASE='RDT OS'
RELEASE='trixie'
USE_QEMU=1
DEPLOY_COMPRESSION='none'
TARGET_HOSTNAME='rdt-os'
LOCALE_DEFAULT='ja_JP.UTF-8'
TIMEZONE_DEFAULT='Asia/Tokyo'
KEYBOARD_KEYMAP='jp'
KEYBOARD_LAYOUT='Japanese'
ENABLE_SSH=0
STAGE_LIST='stage0 stage1 stage2 stage3 stage4'
CONFIG

echo "Building RDT OS (Raspberry Pi 4, 64-bit, QEMU image mode)."
echo "Build files and cache: ${PIGEN_DIR}"
echo "This can take a while and needs substantial free space on the Linux filesystem."

(
    cd "${PIGEN_DIR}"
    sudo ./build.sh
)

shopt -s nullglob
images=("${PIGEN_DIR}"/deploy/*rdt-os*.img)
if ((${#images[@]} == 0)); then
    echo "Build finished, but no RDT OS .img file was found in ${PIGEN_DIR}/deploy." >&2
    echo "Check the pi-gen log and deploy folder." >&2
    exit 1
fi

OUTPUT_DIR="${PROJECT_DIR}/dist"
mkdir -p "${OUTPUT_DIR}"
for image in "${images[@]}"; do
    cp --preserve=timestamps -- "${image}" "${OUTPUT_DIR}/"
done

echo
echo "RDT OS image copied to: ${OUTPUT_DIR}"
printf '  %s\n' "${images[@]##*/}"
