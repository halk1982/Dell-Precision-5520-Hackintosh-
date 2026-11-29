#!/bin/bash
# Run from Monterey. Apply, read, or roll back Recovery boot logging on the Tahoe stick.
set -euo pipefail

fail() {
    printf '%s\n' "$*" >&2
    exit 1
}

plist_field() {
    plutil -extract "$1" raw -o - "$2"
}

hash_file() {
    shasum -a 256 "$1" | awk '{print $1}'
}

action=apply
if [[ $# -gt 0 ]]; then action=$1; fi
case "$action" in
    apply|log|restore) ;;
    *) fail "Usage: bash tahoe-recovery-debug.sh [apply|log|restore]" ;;
esac

installer="/Volumes/Install macOS Tahoe"
volume_info=$(diskutil info -plist "$installer")
uuid=$(printf '%s' "$volume_info" | plist_field VolumeUUID -)
[[ "$uuid" == '742232D5-8A84-3A2A-8331-DB9CB8ACDCDB' ]] || fail "Connect the original 64 GB Tahoe stick."
disk=$(printf '%s' "$volume_info" | plist_field ParentWholeDisk -)
[[ "$disk" =~ ^disk[0-9]+$ ]] || fail "Could not identify the installer disk."
esp="$disk"s1
sudo diskutil mount "$esp"
efi=$(diskutil info -plist "$esp" | plist_field MountPoint -)
oc="$efi/EFI/OC"
cfg="$oc/config.plist"
[[ $(plist_field Misc.Tools.0.Name "$cfg") == 'Shut down (Tahoe test EFI)' ]] || fail "Unexpected USB EFI."

if [[ "$action" == log ]]; then
    log=$(find "$efi" -maxdepth 1 -type f -name 'opencore-*.txt' | sort | tail -n 1)
    [[ -n "$log" ]] || fail "OpenCore has not written a boot log to this USB."
    printf 'Log: %s\n' "$(basename "$log")"
    awk '
        /OCB: Should boot from.*Tahoe Recovery Test/ { selected=1 }
        selected && /OCB: Restored mode/ { exit }
        selected && /OCB:|OCJS:|OCDI:|OCRAM:/ { print }
        END { if (!selected) exit 1 }
    ' "$log" |
        tail -n 100 || fail "This log does not contain a Tahoe Recovery Test selection."
    exit 0
fi

release_hash=9ef21f9d846a992c030fa5858736a6d9efa70a3b4ad88b8d747338bb457b14d4
debug_hash=11ba0b763d765fb82187214d1fa2ee5a9330f851461c12e34d532b7b91097875
zip_hash=3f5f42b85703cf2c08e8dcd9245a52fb4326c9f4ef335c75b49f516cbbe131c6
backup="$efi/Precision5520-before-recovery-debug"
active_hash=$(hash_file "$oc/OpenCore.efi")

local_stage=$(mktemp -d "${TMPDIR:-/tmp}/Precision5520-recovery-debug.XXXXXX")
efi_stage=''
cleanup() {
    rm -rf "$local_stage"
    if [[ -n "$efi_stage" ]]; then
        sudo rm -f "$efi_stage/config.plist" "$efi_stage/OpenCore.efi"
        sudo rmdir "$efi_stage"
    fi
}
trap cleanup EXIT

if [[ "$action" == apply ]]; then
    [[ "$active_hash" == "$release_hash" ]] || fail "Expected OpenCore 1.0.8 RELEASE on the stick."
    [[ $(plist_field Misc.BlessOverride.0 "$cfg") == '\com.apple.recovery.boot\' ]] || fail "Expected the Tahoe Recovery override."
    [[ $(plist_field Misc.Security.DmgLoading "$cfg") == 'Signed' ]] || fail "Expected signed disk image loading."
    if [[ -e "$backup" ]]; then
        cmp -s "$cfg" "$backup/config.plist" &&
            cmp -s "$oc/OpenCore.efi" "$backup/OpenCore.efi" ||
            fail "The existing backup differs from the active EFI."
    fi
    download="$local_stage/OpenCore-1.0.8-DEBUG.zip"
    curl -fL --proto '=https' \
        'https://github.com/acidanthera/OpenCorePkg/releases/download/1.0.8/OpenCore-1.0.8-DEBUG.zip' -o "$download"
    [[ $(hash_file "$download") == "$zip_hash" ]] || fail "The OpenCore download hash differs."
    unzip -p "$download" X64/EFI/OC/OpenCore.efi > "$local_stage/OpenCore.efi"
    [[ $(hash_file "$local_stage/OpenCore.efi") == "$debug_hash" ]] || fail "The DEBUG EFI hash differs."
    cp "$cfg" "$local_stage/config.plist"
    plutil -replace Misc.Debug.Target -integer 67 "$local_stage/config.plist"
    plutil -lint "$local_stage/config.plist"
    if [[ ! -e "$backup" ]]; then
        efi_stage=$(sudo mktemp -d "$efi/.recovery-debug.XXXXXX")
        sudo cp "$cfg" "$oc/OpenCore.efi" "$efi_stage/"
        sudo cmp "$cfg" "$efi_stage/config.plist"
        sudo cmp "$oc/OpenCore.efi" "$efi_stage/OpenCore.efi"
        sudo mv "$efi_stage" "$backup"
        efi_stage=''
    fi
    message='Tahoe Recovery debug test ready.'
else
    [[ "$active_hash" == "$release_hash" || "$active_hash" == "$debug_hash" ]] || fail "The active OpenCore binary has other changes."
    [[ $(hash_file "$backup/OpenCore.efi") == "$release_hash" ]] || fail "The original EFI backup could not be verified."
    cp "$backup/config.plist" "$backup/OpenCore.efi" "$local_stage/"
    plutil -lint "$local_stage/config.plist"
    cp "$local_stage/config.plist" "$local_stage/debug-config.plist"
    plutil -replace Misc.Debug.Target -integer 67 "$local_stage/debug-config.plist"
    cmp -s "$cfg" "$local_stage/config.plist" ||
        cmp -s "$cfg" "$local_stage/debug-config.plist" ||
        fail "The active config has other edits."
    message='Pre-debug Tahoe EFI restored.'
fi

efi_stage=$(sudo mktemp -d "$oc/.recovery-debug.XXXXXX")
sudo cp "$local_stage/config.plist" "$local_stage/OpenCore.efi" "$efi_stage/"
sudo cmp "$local_stage/config.plist" "$efi_stage/config.plist"
sudo cmp "$local_stage/OpenCore.efi" "$efi_stage/OpenCore.efi"
sudo mv -f "$efi_stage/OpenCore.efi" "$oc/OpenCore.efi"
sudo mv -f "$efi_stage/config.plist" "$cfg"
sudo cmp "$local_stage/config.plist" "$cfg"
sudo cmp "$local_stage/OpenCore.efi" "$oc/OpenCore.efi"
printf '%s\n' "$message"
