#!/bin/bash
# Run from Monterey to test the Dell port map with USBToolBox on the Tahoe USB.
set -euo pipefail

fail() {
    printf '%s\n' "$*" >&2
    exit 1
}

field() {
    plutil -extract "$1" raw -o - "$2"
}

hash_file() {
    shasum -a 256 "$1" | awk '{print $1}'
}

case "${1:-apply}" in
    apply|restore) action=${1:-apply} ;;
    *) fail "Usage: bash tahoe-usbtoolbox-test.sh [apply|restore]" ;;
esac

volume_info=$(diskutil info -plist "/Volumes/Install macOS Tahoe")
uuid=$(printf '%s' "$volume_info" | field VolumeUUID -)
[[ "$uuid" == '742232D5-8A84-3A2A-8331-DB9CB8ACDCDB' ]] || fail "Connect the original 64 GB Tahoe stick."
disk=$(printf '%s' "$volume_info" | field ParentWholeDisk -)
[[ "$disk" =~ ^disk[0-9]+$ ]] || fail "Could not identify the installer disk."
esp=$(printf '%ss1' "$disk")
sudo diskutil mount "$esp"
efi=$(diskutil info -plist "$esp" | field MountPoint -)
oc="$efi/EFI/OC"
cfg="$oc/config.plist"
backup="$oc/config.before-usbtoolbox-test.plist"
[[ $(field Misc.Tools.0.Name "$cfg") == 'Shut down (Tahoe test EFI)' ]] || fail "Unexpected USB EFI."
[[ $(field UEFI.Drivers.1.Path "$cfg") == HfsPlus.efi ]] || fail "Expected the working Tahoe Recovery EFI."

local_dir=$(mktemp -d "${TMPDIR:-/tmp}/Precision5520-usbtoolbox.XXXXXX")
efi_stage=''
cleanup() {
    rm -rf "$local_dir"
    if [[ -n "$efi_stage" ]]; then sudo rm -rf "$efi_stage"; fi
}
trap cleanup EXIT

baseline="$cfg"
if [[ -e "$backup" ]]; then baseline="$backup"; fi
[[ $(plutil -extract Kernel.Add raw -expect array -o - "$baseline") == 16 ]] || fail "Unexpected number of kext entries."
[[ $(field Kernel.Add.15.BundlePath "$baseline") == USBPorts.kext ]] || fail "Expected the existing USBPorts.kext entry."
[[ $(field Kernel.Add.15.Enabled "$baseline") == true ]] || fail "Expected the original USB map to be enabled."

draft="$local_dir/config.plist"
cp "$baseline" "$draft"
plutil -replace Kernel.Add.15.Enabled -bool NO "$draft"

append_kext() {
    local bundle=$1 executable=$2
    plutil -insert Kernel.Add -xml "<dict>
        <key>Arch</key><string>x86_64</string>
        <key>BundlePath</key><string>$bundle</string>
        <key>Comment</key><string>Tahoe USBToolBox test</string>
        <key>Enabled</key><true/>
        <key>ExecutablePath</key><string>$executable</string>
        <key>MaxKernel</key><string>25.99.99</string>
        <key>MinKernel</key><string>25.0.0</string>
        <key>PlistPath</key><string>Contents/Info.plist</string>
    </dict>" -append "$draft"
}

append_kext USBToolBox.kext Contents/MacOS/USBToolBox
append_kext UTBMap.kext ''
plutil -lint "$draft"

efi_stage=$(sudo mktemp -d "$oc/.usbtoolbox-test.XXXXXX")
if [[ "$action" == apply ]]; then
    cmp -s "$baseline" "$cfg" || cmp -s "$draft" "$cfg" || fail "The active config has other edits."
    release="$local_dir/USBToolBox-1.2.0-RELEASE.zip"
    curl -fL --proto '=https' 'https://github.com/USBToolBox/kext/releases/download/1.2.0/USBToolBox-1.2.0-RELEASE.zip' -o "$release"
    [[ $(hash_file "$release") == 'c315a3a5acfd496dd97d0d19b4fbd1d487103d2fd541c5651583d4c9cebcfe07' ]] || fail "USBToolBox download hash differs."
    unzip -q "$release" 'USBToolBox.kext/*' -d "$local_dir"
    map="$local_dir/UTBMap.kext/Contents/Info.plist"
    mkdir -p "$(dirname "$map")"
    curl -fL --proto '=https' 'https://raw.githubusercontent.com/halk1982/Dell-Precision-5520-Hackintosh-/main/UTBMap.kext/Contents/Info.plist' -o "$map"
    [[ $(hash_file "$map") == '23cd8c31d05fccb8512f172c33de9261a5d7a84ce24529cc4557d693d95f59f6' ]] || fail "Dell port map download hash differs."
    plutil -lint "$map"

    for kext in USBToolBox.kext UTBMap.kext; do
        target="$oc/Kexts/$kext"
        if [[ ! -e "$target" ]]; then
            sudo ditto --norsrc "$local_dir/$kext" "$efi_stage/$kext"
            sudo diff -qr "$local_dir/$kext" "$efi_stage/$kext"
            sudo mv "$efi_stage/$kext" "$target"
        fi
        sudo diff -qr "$local_dir/$kext" "$target" || fail "Verify the existing $kext on the stick."
    done
    if [[ ! -e "$backup" ]]; then sudo cp -n "$cfg" "$backup"; fi
    source_cfg="$draft"
    message="Tahoe USBToolBox test ready."
else
    [[ -f "$backup" ]] || fail "The pre-USBToolBox config backup is missing."
    cmp -s "$backup" "$cfg" || cmp -s "$draft" "$cfg" || fail "The active config has other edits."
    source_cfg="$backup"
    message="Previous Tahoe USB config restored."
fi

efi_draft="$efi_stage/config.plist"
sudo cp "$source_cfg" "$efi_draft"
sudo cmp "$source_cfg" "$efi_draft"
sudo mv -f "$efi_draft" "$cfg"
sudo cmp "$source_cfg" "$cfg"
printf '%s\n' "$message"
