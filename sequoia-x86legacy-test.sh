#!/bin/bash
# Apply or roll back the single SecureBootModel change on the Sequoia USB.
set -euo pipefail

fail() { printf '%s\n' "$*" >&2; exit 1; }
field() { plutil -extract "$1" raw -o - "$2"; }

action=${1:-apply}
case "$action" in
    apply|restore) ;;
    *) fail "Usage: bash sequoia-x86legacy-test.sh [apply|restore]" ;;
esac

installer="/Volumes/Install macOS Sequoia"
info=$(diskutil info -plist "$installer")
[[ $(field MountPoint - <<< "$info") == "$installer" ]] || fail "Sequoia installer volume is not mounted."
disk=$(field ParentWholeDisk - <<< "$info")
[[ "$disk" =~ ^disk[0-9]+$ ]] || fail "Cannot identify installer disk."
whole=$(diskutil info -plist "$disk")
size=$(field TotalSize - <<< "$whole")
[[ $(field Internal - <<< "$whole") == false && "$size" -gt 63000000000 && "$size" -lt 65000000000 ]] || fail "Expected the external 64.2 GB installer stick."

esp="${disk}s1"
info=$(diskutil info -plist "$esp")
[[ $(field Content - <<< "$info") == EFI ]] || fail "Expected the installer's EFI partition."
mountpoint=$(field MountPoint - <<< "$info" 2>/dev/null) || mountpoint=''
if [[ -n "$mountpoint" ]]; then sudo diskutil unmount "$esp"; fi
sudo diskutil mount "$esp"
mountpoint=$(diskutil info -plist "$esp" | field MountPoint -)
[[ -n "$mountpoint" ]] || fail "Missing EFI mount point."
oc="$mountpoint/EFI/OC"
cfg="$oc/config.plist"
backup="$oc/config.before-sequoia-x86legacy.plist"
[[ $(field Misc.Tools.0.Name "$cfg") == 'Shut down (Tahoe test EFI)' ]] || fail "Unexpected picker marker."
[[ $(field PlatformInfo.Generic.SystemProductName "$cfg") == 'MacBookPro16,1' ]] || fail "Unexpected SMBIOS."
[[ $(field Misc.Security.ApECID "$cfg") == 0 ]] || fail "Unexpected ApECID."

baseline="$backup"
if [[ ! -e "$backup" ]]; then
    [[ "$action" == apply ]] || fail "Missing rollback copy."
    baseline="$cfg"
fi
[[ $(field Misc.Security.SecureBootModel "$baseline") == Default ]] || fail "Expected the Default baseline."
draft=$(mktemp "${TMPDIR:-/tmp}/sequoia-x86legacy.XXXXXX")
pending=''
cleanup() {
    rm -f "$draft"
    if [[ -n "$pending" ]]; then sudo rm -f "$pending"; fi
}
trap cleanup EXIT
cp "$baseline" "$draft"
plutil -replace Misc.Security.SecureBootModel -string x86legacy "$draft"
plutil -lint "$draft"
cmp -s "$cfg" "$baseline" || cmp -s "$cfg" "$draft" || fail "USB config differs from both known states."
if [[ ! -e "$backup" ]]; then
    pending=$(sudo mktemp "$oc/.sequoia-backup.XXXXXX")
    sudo cp "$cfg" "$pending"
    sudo cmp "$cfg" "$pending"
    sudo mv -n "$pending" "$backup"
    sudo cmp "$cfg" "$backup"
    sudo rm -f "$pending"
    pending=''
fi
source_cfg="$draft"
if [[ "$action" == restore ]]; then source_cfg="$backup"; fi
if ! cmp -s "$cfg" "$source_cfg"; then
    pending=$(sudo mktemp "$oc/.sequoia-config.XXXXXX")
    sudo cp "$source_cfg" "$pending"
    sudo cmp "$source_cfg" "$pending"
    sudo mv -f "$pending" "$cfg"
    pending=''
fi
cmp "$source_cfg" "$cfg"
printf 'USB SecureBootModel = %s\n' "$(field Misc.Security.SecureBootModel "$cfg")"
printf 'Rollback copy: %s\n' "$backup"
