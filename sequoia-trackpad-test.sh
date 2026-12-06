#!/bin/bash
# Switch the external Sequoia USB from PS/2 pointing drivers to I2C HID.
set -euo pipefail

fail() { printf '%s\n' "$*" >&2; exit 1; }
field() { plutil -extract "$1" raw -o - "$2"; }

action=${1:-apply}
case "$action" in
    apply|restore) ;;
    *) fail "Usage: bash sequoia-trackpad-test.sh [apply|restore]" ;;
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
backup="$oc/config.before-sequoia-trackpad.plist"
[[ $(field Misc.Tools.0.Name "$cfg") == 'Shut down (Tahoe test EFI)' ]] || fail "Unexpected picker marker."
[[ $(field Misc.Security.SecureBootModel "$cfg") == x86legacy ]] || fail "Expected the working x86legacy config."
[[ $(field PlatformInfo.Generic.SystemProductName "$cfg") == MacBookPro16,1 &&
   $(field Misc.Security.ApECID "$cfg") == 0 ]] || fail "Unexpected USB boot identity."

baseline="$backup"
if [[ ! -e "$backup" ]]; then
    [[ "$action" == apply ]] || fail "Missing trackpad rollback copy."
    baseline="$cfg"
fi

original_bundle=VoodooI2CHID.kext
test_bundle=VoodooI2CHID-I2C-only.kext
ps2_plugins=VoodooPS2Controller.kext/Contents/PlugIns
hid_key=''
ps2_trackpad_key=''
ps2_mouse_key=''
index=0
while bundle=$(field "Kernel.Add.$index.BundlePath" "$baseline" 2>/dev/null); do
    case "$bundle" in
        "$original_bundle") hid_key="Kernel.Add.$index" ;;
        "$ps2_plugins/VoodooPS2Trackpad.kext") ps2_trackpad_key="Kernel.Add.$index" ;;
        "$ps2_plugins/VoodooPS2Mouse.kext") ps2_mouse_key="Kernel.Add.$index" ;;
    esac
    index=$((index + 1))
done
[[ -n "$hid_key" && -n "$ps2_trackpad_key" && -n "$ps2_mouse_key" ]] || fail "Expected I2C HID and PS/2 pointing driver entries."
[[ $(field "$hid_key.Enabled" "$baseline") == false &&
   $(field "$ps2_trackpad_key.Enabled" "$baseline") == true &&
   $(field "$ps2_mouse_key.Enabled" "$baseline") == true &&
   $(field "$ps2_trackpad_key.MinKernel" "$baseline") == 24.0.0 &&
   $(field "$ps2_mouse_key.MinKernel" "$baseline") == 24.0.0 ]] || fail "Unexpected input driver baseline."

work=$(mktemp -d "${TMPDIR:-/tmp}/sequoia-trackpad.XXXXXX")
usb_stage=''
cleanup() {
    rm -rf "$work"
    if [[ -n "$usb_stage" ]]; then sudo rm -rf "$usb_stage"; fi
}
trap cleanup EXIT

draft="$work/config.plist"
cp "$baseline" "$draft"
plutil -replace "$hid_key.BundlePath" -string "$test_bundle" "$draft"
plutil -replace "$hid_key.Enabled" -bool true "$draft"
plutil -replace "$hid_key.MinKernel" -string 24.0.0 "$draft"
plutil -replace "$hid_key.MaxKernel" -string 24.99.99 "$draft"
plutil -replace "$ps2_trackpad_key.MinKernel" -string 25.0.0 "$draft"
plutil -replace "$ps2_mouse_key.MinKernel" -string 25.0.0 "$draft"
plutil -lint "$draft"
cmp -s "$cfg" "$baseline" || cmp -s "$cfg" "$draft" || fail "USB config differs from both known trackpad states."

usb_stage=$(sudo mktemp -d "$oc/.sequoia-trackpad.XXXXXX")
source_cfg="$backup"
if [[ "$action" == apply ]]; then
    cp -R "$oc/Kexts/$original_bundle" "$work/$test_bundle"
    plist="$work/$test_bundle/Contents/Info.plist"
    [[ $(field CFBundleIdentifier "$plist") == com.alexandred.VoodooI2CHID ]] || fail "Unexpected I2C HID bundle."
    for driver in Multitouch 'Precision Touchpad' Stylus Touchscreen; do
        key="IOKitPersonalities.VoodooI2CHIDDevice $driver HID Event Driver"
        [[ $(field "$key.IOProviderClass" "$plist") == IOHIDInterface ]] || fail "Missing expected $driver personality."
        if plutil -extract "$key.IOPropertyMatch" xml1 -o - "$plist" >/dev/null 2>&1; then
            if field "$key.IOPropertyMatch.Transport" "$plist" >/dev/null 2>&1; then
                plutil -replace "$key.IOPropertyMatch.Transport" -string I2C "$plist"
            else
                plutil -insert "$key.IOPropertyMatch.Transport" -string I2C "$plist"
            fi
        else
            plutil -insert "$key.IOPropertyMatch" -xml '<dict><key>Transport</key><string>I2C</string></dict>' "$plist"
        fi
        [[ $(field "$key.IOPropertyMatch.Transport" "$plist") == I2C ]] || fail "Could not restrict $driver to I2C."
    done
    plutil -lint "$plist"

    installed="$oc/Kexts/$test_bundle"
    if [[ ! -e "$installed" ]]; then
        sudo cp -R "$work/$test_bundle" "$usb_stage/$test_bundle"
        sudo mv -n "$usb_stage/$test_bundle" "$oc/Kexts/"
    fi
    # macOS can write AppleDouble sidecars when copying bundles to the FAT EFI.
    diff -qr -x '._*' "$work/$test_bundle" "$installed" || fail "USB test bundle differs from the prepared copy."
    if [[ ! -e "$backup" ]]; then
        sudo cp "$cfg" "$usb_stage/baseline.plist"
        sudo mv -n "$usb_stage/baseline.plist" "$backup"
        cmp "$cfg" "$backup"
    fi
    source_cfg="$draft"
fi

if ! cmp -s "$cfg" "$source_cfg"; then
    sudo cp "$source_cfg" "$usb_stage/config.plist"
    sudo cmp "$source_cfg" "$usb_stage/config.plist"
    sudo mv -f "$usb_stage/config.plist" "$cfg"
fi
cmp "$source_cfg" "$cfg"
case "$action" in
    apply) printf '%s\n' 'Sequoia I2C trackpad test ready on the installer USB.' ;;
    restore) printf '%s\n' 'Previous trackpad configuration restored on the installer USB.' ;;
esac
printf 'Rollback copy: %s\n' "$backup"
