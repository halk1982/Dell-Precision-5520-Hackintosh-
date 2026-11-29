#!/bin/bash
# Dell Precision 5520, OpenCore Tahoe installer USB. Run from Monterey.
set -euo pipefail

fail() {
    echo "$*" >&2
    exit 1
}

field() {
    diskutil info -plist "$1" | plutil -extract "$2" raw -o - -
}

map_hash() {
    shasum -a 256 "$1" | awk '{print $1}'
}

action=${1:-apply}
case "$action" in
    apply|restore) ;;
    *) fail "Usage: bash tahoe-usb-map-test.sh [apply|restore]" ;;
esac

installer="/Volumes/Install macOS Tahoe"
[[ -d "$installer" ]] || fail "Mount the 64 GB Install macOS Tahoe stick first."
disk=$(field "$installer" ParentWholeDisk)
[[ "$disk" =~ ^disk[0-9]+$ ]] || fail "Could not identify the installer's physical disk."
[[ $(field "$disk" Internal) == false ]] || fail "The installer must be on an external disk."
[[ $(field "$installer" DeviceIdentifier) == "${disk}s2" ]] || fail "Unexpected installer partition."
esp="${disk}s1"
[[ $(field "$esp" Content) == EFI ]] || fail "The installer disk has no EFI partition at $esp."
sudo diskutil mount "$esp"
efi=$(field "$esp" MountPoint)
[[ -n "$efi" && -d "$efi" ]] || fail "Could not find the mounted USB EFI."

oc="$efi/EFI/OC"
picker=$(plutil -extract Misc.Tools.0.Name raw -o - "$oc/config.plist")
[[ "$picker" == 'Shut down (Tahoe test EFI)' ]] || fail "This EFI does not have the Tahoe test picker."
map="$oc/Kexts/USBPorts.kext/Contents/Info.plist"
backup="$efi/USBPorts-before-XHC-test.plist"
original_hash=e7cae258c3f1ba89771ba1437440e770bf3d81aac96f47794a5a68b218c52b79
baseline="$map"
if [[ -f "$backup" ]]; then
    baseline="$backup"
fi
[[ $(map_hash "$baseline") == "$original_hash" ]] || fail "The USB map differs from the published test EFI. Stopping."

updated=$(mktemp "${TMPDIR:-/tmp}/Precision5520-XHC.XXXXXX")
stage=''
cleanup() {
    rm -f "$updated"
    if [[ -n "$stage" ]]; then rm -f "$stage"; fi
}
trap cleanup EXIT
cp "$baseline" "$updated"
key='IOKitPersonalities.MacBookPro16,1-XHC'
plutil -replace "$key.CFBundleIdentifier" -string com.apple.driver.AppleUSBHostMergeProperties "$updated"
plutil -replace "$key.IOClass" -string AppleUSBHostMergeProperties "$updated"
plutil -lint "$updated"

if [[ "$action" == restore ]]; then
    source_map="$baseline"
    message="Original USB map restored."
else
    source_map="$updated"
    message="USB map test ready."
fi
if cmp -s "$source_map" "$map"; then
    echo "$message"
    exit 0
fi
if ! cmp -s "$baseline" "$map" && ! cmp -s "$updated" "$map"; then
    fail "The active USB map has other edits. Stopping."
fi
if [[ ! -e "$backup" ]]; then
    cp -n "$baseline" "$backup"
fi
[[ $(map_hash "$backup") == "$original_hash" ]] || fail "Could not verify the original USB map backup."

stage=$(mktemp "$(dirname "$map")/.XHC-map.XXXXXX")
cp "$source_map" "$stage"
cmp "$source_map" "$stage"
mv -f "$stage" "$map"
stage=''
cmp "$source_map" "$map"
echo "$message"
