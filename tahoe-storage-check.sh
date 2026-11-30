#!/bin/bash
# Run in the Tahoe installer Terminal with both external drives connected.
set -euo pipefail

fail() {
    printf '%s\n' "$*" >&2
    exit 1
}

field() {
    plutil -extract "$1" raw -o - "$2"
}

[[ $(sw_vers -buildVersion) == 25G342 ]] || fail "Run this in the macOS Tahoe 26.7.3 installer."
command -v hdiutil >/dev/null || fail "The installer Terminal cannot run hdiutil."

source_dir=$(cd "$(dirname "$0")" && pwd -P)
source_img="$source_dir/Install macOS Tahoe.app/Contents/SharedSupport/SharedSupport.dmg"
target="/Volumes/TahoeTest - Data"
[[ -f "$source_img" ]] || fail "The original installer volume is not mounted."
info=$(diskutil info -plist "$target")
[[ $(printf '%s' "$info" | field Internal -) == false ]] || fail "Expected an external TahoeTest - Data volume."
target_disk=$(printf '%s' "$info" | field DeviceIdentifier -)
target_uuid=$(printf '%s' "$info" | field VolumeUUID -)
[[ -n "$target_disk" && -n "$target_uuid" ]] || fail "Could not identify the test volume."

probe=$(mktemp -d "$target/.tahoe-storage-check.XXXXXX")
probe_name=$(basename "$probe")
cleanup() {
    if [[ -d "$probe" ]]; then
        rm -f "$probe/SharedSupport.dmg"
        rmdir "$probe"
    fi
}
trap cleanup EXIT

printf '%s\n' "Copying the installer image from the USB stick to a temporary directory on the SSD."
cp "$source_img" "$probe/SharedSupport.dmg"
sync

printf '%s\n' "Remounting the SSD volume to verify the stored copy."
diskutil unmount "$target_disk"
diskutil mount "$target_disk"
info=$(diskutil info -plist "$target_disk")
[[ $(printf '%s' "$info" | field VolumeUUID -) == "$target_uuid" ]] || fail "The remounted volume differs from the test SSD."
target=$(printf '%s' "$info" | field MountPoint -)
[[ -n "$target" ]] || fail "The test volume is not mounted."
probe="$target/$probe_name"

if hdiutil verify "$probe/SharedSupport.dmg"; then
    printf '%s\n' "Tahoe USB-to-SSD copy verified."
else
    printf '%s\n' "The SSD copy failed verification. Checking the installer image on the USB stick."
    hdiutil verify "$source_img"
    exit 1
fi
