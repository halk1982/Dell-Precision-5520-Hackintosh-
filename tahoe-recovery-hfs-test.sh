#!/bin/bash
# Switch the Tahoe USB to Apple's HFS+ EFI driver for one Recovery read test.
set -euo pipefail

fail() {
    printf '%s\n' "$*" >&2
    exit 1
}

field() {
    plutil -extract "$1" raw -o - "$2"
}

case "${1:-apply}" in
    apply|restore) action=${1:-apply} ;;
    *) fail "Usage: bash tahoe-recovery-hfs-test.sh [apply|restore]" ;;
esac

installer="/Volumes/Install macOS Tahoe"
info=$(diskutil info -plist "$installer")
uuid=$(printf '%s' "$info" | field VolumeUUID -)
[[ "$uuid" == '742232D5-8A84-3A2A-8331-DB9CB8ACDCDB' ]] || fail "Connect the original 64 GB Tahoe stick."
disk=$(printf '%s' "$info" | field ParentWholeDisk -)
[[ "$disk" =~ ^disk[0-9]+$ ]] || fail "Could not identify the installer disk."
esp="$disk"s1
sudo diskutil mount "$esp"
efi=$(diskutil info -plist "$esp" | field MountPoint -)
oc="$efi/EFI/OC"
cfg="$oc/config.plist"
backup="$oc/config.before-hfs-test.plist"
driver="$oc/Drivers/HfsPlus.efi"
[[ $(field Misc.Tools.0.Name "$cfg") == 'Shut down (Tahoe test EFI)' ]] || fail "Unexpected USB EFI."
[[ $(field Misc.Debug.Target "$cfg") == 67 ]] || fail "Expected the active Recovery debug EFI."

local_dir=$(mktemp -d "${TMPDIR:-/tmp}/Precision5520-hfs-test.XXXXXX")
efi_draft=''
cleanup() {
    rm -f "$local_dir/HfsPlus.efi" "$local_dir/config.plist"
    rmdir "$local_dir"
    if [[ -n "$efi_draft" ]]; then sudo rm -f "$efi_draft"; fi
}
trap cleanup EXIT

if [[ "$action" == apply ]]; then
    [[ $(field UEFI.Drivers.1.Path "$cfg") == OpenHfsPlus.efi ]] || fail "Expected OpenHfsPlus.efi in UEFI.Drivers[1]."
    [[ ! -e "$backup" ]] || cmp -s "$cfg" "$backup" || fail "Existing HFS test backup differs from the active config."
    curl -fL --proto '=https' 'https://raw.githubusercontent.com/acidanthera/OcBinaryData/640e7e9240938f2529e725351e1e1150dc3569db/Drivers/HfsPlus.efi' \
        -o "$local_dir/HfsPlus.efi"
    hash=$(shasum -a 256 "$local_dir/HfsPlus.efi" | awk '{print $1}')
    [[ "$hash" == 'a55b5fff36578864ba6792c4c6369c71f6f35b61dd5a853ddf8583cd36c31d8f' ]] || fail "The HFS+ driver hash differs."
    [[ ! -e "$driver" ]] || cmp -s "$driver" "$local_dir/HfsPlus.efi" || fail "An existing HfsPlus.efi differs from this test driver."
    cp "$cfg" "$local_dir/config.plist"
    plutil -replace UEFI.Drivers.1.Path -string HfsPlus.efi "$local_dir/config.plist"
    sudo cp -n "$cfg" "$backup"
    sudo cmp "$cfg" "$backup"
    sudo cp "$local_dir/HfsPlus.efi" "$driver"
    sudo cmp "$local_dir/HfsPlus.efi" "$driver"
    source_cfg="$local_dir/config.plist"
    message="Tahoe Recovery HFS+ test ready."
else
    [[ $(field UEFI.Drivers.1.Path "$backup") == OpenHfsPlus.efi ]] || fail "Expected the original OpenHfsPlus.efi config backup."
    cp "$backup" "$local_dir/config.plist"
    plutil -replace UEFI.Drivers.1.Path -string HfsPlus.efi "$local_dir/config.plist"
    cmp -s "$cfg" "$backup" || cmp -s "$cfg" "$local_dir/config.plist" || fail "The active config has other edits."
    source_cfg="$backup"
    message="Original HFS+ driver configuration restored."
fi

plutil -lint "$source_cfg"
efi_draft=$(sudo mktemp "$oc/.hfs-test.XXXXXX")
sudo cp "$source_cfg" "$efi_draft"
sudo cmp "$source_cfg" "$efi_draft"
sudo mv -f "$efi_draft" "$cfg"
efi_draft=''
sudo cmp "$source_cfg" "$cfg"
printf '%s\n' "$message"
