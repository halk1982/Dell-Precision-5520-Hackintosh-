#!/bin/bash
# Use Monterey to select the full installer or the verified Recovery path.
set -euo pipefail

fail() {
    printf '%s\n' "$*" >&2
    exit 1
}

field() {
    plutil -extract "$1" raw -o - "$2"
}

case "${1:-installer}" in
    installer|recovery) mode=${1:-installer} ;;
    *) fail "Usage: bash tahoe-boot-mode.sh [installer|recovery]" ;;
esac

info=$(diskutil info -plist "/Volumes/Install macOS Tahoe")
uuid=$(printf '%s' "$info" | field VolumeUUID -)
[[ "$uuid" == '742232D5-8A84-3A2A-8331-DB9CB8ACDCDB' ]] || fail "Connect the original 64 GB Tahoe stick."
disk=$(printf '%s' "$info" | field ParentWholeDisk -)
[[ "$disk" =~ ^disk[0-9]+$ ]] || fail "Could not identify the installer disk."
esp="$disk"s1
sudo diskutil mount "$esp"
efi=$(diskutil info -plist "$esp" | field MountPoint -)
oc="$efi/EFI/OC"
cfg="$oc/config.plist"
backup="$oc/config.recovery-verified.plist"

baseline="$cfg"
if [[ -e "$backup" ]]; then baseline="$backup"; fi
[[ $(field Misc.Tools.0.Name "$baseline") == 'Shut down (Tahoe test EFI)' ]] || fail "Unexpected USB EFI."
[[ $(field UEFI.Drivers.1.Path "$baseline") == HfsPlus.efi ]] || fail "Expected HfsPlus.efi from the working Recovery EFI."
[[ $(field Kernel.Add.16.BundlePath "$baseline") == USBToolBox.kext ]] || fail "Expected USBToolBox.kext."
[[ $(field Kernel.Add.16.Enabled "$baseline") == true ]] || fail "Expected USBToolBox.kext to be enabled."
[[ $(field Kernel.Add.17.BundlePath "$baseline") == UTBMap.kext ]] || fail "Expected the Dell UTBMap.kext."
[[ $(field Kernel.Add.17.Enabled "$baseline") == true ]] || fail "Expected UTBMap.kext to be enabled."
[[ $(field Misc.BlessOverride.0 "$baseline") == '\com.apple.recovery.boot\' ]] || fail "Expected the original Recovery boot path."
[[ $(plutil -extract Misc.BlessOverride raw -expect array -o - "$baseline") == 1 ]] || fail "Unexpected additional boot path."

draft=$(mktemp "${TMPDIR:-/tmp}/Precision5520-installer.XXXXXX")
efi_draft=''
cleanup() {
    rm -f "$draft"
    if [[ -n "$efi_draft" ]]; then sudo rm -f "$efi_draft"; fi
}
trap cleanup EXIT
cp "$baseline" "$draft"
plutil -replace Misc.BlessOverride -xml '<array/>' "$draft"
plutil -lint "$draft"
cmp -s "$cfg" "$baseline" || cmp -s "$cfg" "$draft" || fail "The active config has other edits."

if [[ "$mode" == installer ]]; then
    if [[ ! -e "$backup" ]]; then sudo cp -n "$cfg" "$backup"; fi
    sudo cmp "$baseline" "$backup"
    source_cfg="$draft"
    message="Tahoe full installer test ready."
else
    source_cfg="$baseline"
    message="Verified Tahoe Recovery config restored."
fi

if ! cmp -s "$cfg" "$source_cfg"; then
    efi_draft=$(sudo mktemp "$oc/.tahoe-mode.XXXXXX")
    sudo cp "$source_cfg" "$efi_draft"
    sudo cmp "$source_cfg" "$efi_draft"
    sudo mv -f "$efi_draft" "$cfg"
    efi_draft=''
fi
sudo cmp "$source_cfg" "$cfg"
printf '%s\n' "$message"
