#!/usr/bin/env bash
set -Eeuo pipefail

if [[ "$(uname -s)" != "Linux" ]] || ! command -v apt-get >/dev/null 2>&1; then
    echo "This setup expects Ubuntu or Debian on Linux (including WSL)." >&2
    exit 1
fi

if ! command -v sudo >/dev/null 2>&1; then
    echo "sudo is required to install pi-gen dependencies." >&2
    exit 1
fi

required_packages=(
    coreutils quilt parted qemu-user-static debootstrap zerofree zip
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

# pi-gen checks for qemu-aarch64 by command name, while Ubuntu's static QEMU
# package names the executable qemu-aarch64-static.
if [[ -x /usr/bin/qemu-aarch64-static ]]; then
    sudo ln -sfn /usr/bin/qemu-aarch64-static /usr/bin/qemu-aarch64
fi
