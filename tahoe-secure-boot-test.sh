#!/bin/bash
# Test the Secure Boot model matching the Tahoe EFI's MacBookPro16,1 SMBIOS.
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
    *) fail "Usage: bash tahoe-secure-boot-test.sh [apply|restore]" ;;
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
backup="$oc/config.before-secure-boot-test.plist"

baseline="$cfg"
if [[ -e "$backup" ]]; then baseline="$backup"; fi
[[ $(field Misc.Tools.0.Name "$baseline") == 'Shut down (Tahoe test EFI)' ]] || fail "Unexpected USB EFI."
[[ $(field PlatformInfo.Generic.SystemProductName "$baseline") == 'MacBookPro16,1' ]] || fail "Unexpected SMBIOS."
[[ $(field Misc.Security.SecureBootModel "$baseline") == Disabled ]] || fail "Expected the pre-test Secure Boot setting."
[[ $(plutil -extract Misc.BlessOverride raw -expect array -o - "$baseline") == 0 ]] || fail "Switch to full installer mode first."

draft=$(mktemp "${TMPDIR:-/tmp}/Precision5520-secure-boot.XXXXXX")
efi_draft=''
cleanup() {
    rm -f "$draft"
    if [[ -n "$efi_draft" ]]; then sudo rm -f "$efi_draft"; fi
}
trap cleanup EXIT
cp "$baseline" "$draft"
plutil -replace Misc.Security.SecureBootModel -string Default "$draft"
plutil -lint "$draft"
cmp -s "$cfg" "$baseline" || cmp -s "$cfg" "$draft" || fail "The active config has other edits."

if [[ "$action" == apply ]]; then
    if [[ ! -e "$backup" ]]; then sudo cp -n "$cfg" "$backup"; fi
    sudo cmp "$baseline" "$backup"
    source_cfg="$draft"
    message="Tahoe Secure Boot model test ready."
else
    [[ -f "$backup" ]] || fail "The pre-test backup is missing."
    source_cfg="$backup"
    message="Previous Tahoe Secure Boot setting restored."
fi

if ! cmp -s "$cfg" "$source_cfg"; then
    efi_draft=$(sudo mktemp "$oc/.secure-boot-test.XXXXXX")
    sudo cp "$source_cfg" "$efi_draft"
    sudo cmp "$source_cfg" "$efi_draft"
    sudo mv -f "$efi_draft" "$cfg"
    efi_draft=''
fi
field Misc.Security.SecureBootModel "$cfg"
printf '%s\n' "$message"
