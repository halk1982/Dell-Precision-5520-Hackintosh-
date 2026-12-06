#!/bin/bash
# Apply or roll back the Sequoia USB boot model, boot logging, or display test.
set -euo pipefail

fail() { printf '%s\n' "$*" >&2; exit 1; }
field() { plutil -extract "$1" raw -o - "$2"; }

action=${1:-apply}
case "$action" in
    apply|restore|capture|restore-capture|pixel-clock|restore-pixel-clock|y-tiling|restore-y-tiling|mobile-framebuffer|restore-mobile-framebuffer) ;;
    *)
        fail "Usage: bash sequoia-x86legacy-test.sh
  [apply|restore|capture|restore-capture|pixel-clock|restore-pixel-clock|
   y-tiling|restore-y-tiling|mobile-framebuffer|restore-mobile-framebuffer]"
        ;;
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
[[ $(field Misc.Tools.0.Name "$cfg") == 'Shut down (Tahoe test EFI)' ]] || fail "Unexpected picker marker."
[[ $(field PlatformInfo.Generic.SystemProductName "$cfg") == 'MacBookPro16,1' ]] || fail "Unexpected SMBIOS."
[[ $(field Misc.Security.ApECID "$cfg") == 0 ]] || fail "Unexpected ApECID."

case "$action" in
    apply|restore)
        backup="$oc/config.before-sequoia-x86legacy.plist"
        baseline_model=Default
        ;;
    capture|restore-capture)
        backup="$oc/config.before-sequoia-boot-capture.plist"
        baseline_model=x86legacy
        ;;
    pixel-clock|restore-pixel-clock)
        backup="$oc/config.before-sequoia-pixel-clock.plist"
        baseline_model=x86legacy
        ;;
    y-tiling|restore-y-tiling)
        backup="$oc/config.before-sequoia-y-tiling.plist"
        baseline_model=x86legacy
        ;;
    mobile-framebuffer|restore-mobile-framebuffer)
        backup="$oc/config.before-sequoia-mobile-framebuffer.plist"
        baseline_model=x86legacy
        ;;
esac
baseline="$backup"
if [[ ! -e "$backup" ]]; then
    [[ "$action" != restore* ]] || fail "Missing rollback copy."
    baseline="$cfg"
fi
[[ $(field Misc.Security.SecureBootModel "$baseline") == "$baseline_model" ]] || fail "Expected the $baseline_model baseline."
draft=$(mktemp "${TMPDIR:-/tmp}/sequoia-x86legacy.XXXXXX")
pending=''
cleanup() {
    rm -f "$draft"
    if [[ -n "$pending" ]]; then sudo rm -f "$pending"; fi
}
trap cleanup EXIT
cp "$baseline" "$draft"
igpu='DeviceProperties.Add.PciRoot(0x0)/Pci(0x2,0x0)'
case "$action" in
    apply|restore)
        plutil -replace Misc.Security.SecureBootModel -string x86legacy "$draft"
        ;;
    capture|restore-capture)
        target=$(field Misc.Debug.Target "$baseline")
        (( (target & 65) == 65 )) || fail "Expected OpenCore file logging to be enabled."
        debug=$(field Misc.Debug.AppleDebug "$baseline")
        panic=$(field Misc.Debug.ApplePanic "$baseline")
        [[ "$debug" != true || "$panic" != true ]] || fail "Apple boot and panic logging were already enabled. Send this result before rebooting."
        plutil -replace Misc.Debug.AppleDebug -bool true "$draft"
        plutil -replace Misc.Debug.ApplePanic -bool true "$draft"
        ;;
    pixel-clock|restore-pixel-clock|y-tiling|restore-y-tiling)
        plutil -extract "$igpu.AAPL,ig-platform-id" xml1 -o - "$baseline" >/dev/null ||
            fail "Missing Intel graphics device properties."
        case "$action" in
            pixel-clock|restore-pixel-clock)
                property="$igpu.enable-max-pixel-clock-override"
                incompatible=("$property" "$igpu.max-pixel-clock-frequency")
                ;;
            y-tiling|restore-y-tiling)
                property="$igpu.AAPL,GfxYTile"
                incompatible=("$property")
                ;;
        esac
        for key in "${incompatible[@]}"; do
            if plutil -extract "$key" xml1 -o - "$baseline" >/dev/null 2>&1; then
                fail "The USB baseline already has ${key##*.}."
            fi
        done
        plutil -insert "$property" -xml '<data>AQAAAA==</data>' "$draft"
        ;;
    mobile-framebuffer|restore-mobile-framebuffer)
        if plutil -extract "$igpu.AAPL,GfxYTile" xml1 -o - "$baseline" >/dev/null 2>&1; then
            fail "Restore the Y-tiling test baseline before starting the mobile framebuffer test."
        fi
        platform=$(plutil -extract "$igpu.AAPL,ig-platform-id" xml1 -o - "$baseline" | tr -d '[:space:]')
        device=$(plutil -extract "$igpu.device-id" xml1 -o - "$baseline" | tr -d '[:space:]')
        [[ "$platform" == *'<data>AAAWWQ==</data>'* && "$device" == *'<data>FlkAAA==</data>'* ]] ||
            fail "Expected the 0x59160000 framebuffer and 0x5916 device ID."
        plutil -replace "$igpu.AAPL,ig-platform-id" -xml '<data>AAAbWQ==</data>' "$draft"
        plutil -replace "$igpu.device-id" -xml '<data>G1kAAA==</data>' "$draft"
        ;;
esac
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
if [[ "$action" == restore* ]]; then source_cfg="$backup"; fi
if ! cmp -s "$cfg" "$source_cfg"; then
    pending=$(sudo mktemp "$oc/.sequoia-config.XXXXXX")
    sudo cp "$source_cfg" "$pending"
    sudo cmp "$source_cfg" "$pending"
    sudo mv -f "$pending" "$cfg"
    pending=''
fi
cmp "$source_cfg" "$cfg"
printf 'USB SecureBootModel = %s\n' "$(field Misc.Security.SecureBootModel "$cfg")"
if [[ "$action" == capture || "$action" == restore-capture ]]; then
    printf 'AppleDebug = %s\n' "$(field Misc.Debug.AppleDebug "$cfg")"
    printf 'ApplePanic = %s\n' "$(field Misc.Debug.ApplePanic "$cfg")"
fi
case "$action" in
    pixel-clock) printf '%s\n' 'Sequoia pixel clock override ready on the installer USB.' ;;
    restore-pixel-clock) printf '%s\n' 'Previous display configuration restored on the installer USB.' ;;
    y-tiling) printf '%s\n' 'Sequoia Y-tiling test ready on the installer USB.' ;;
    restore-y-tiling) printf '%s\n' 'Previous display configuration restored on the installer USB.' ;;
    mobile-framebuffer) printf '%s\n' 'Sequoia 0x591B mobile framebuffer test ready on the installer USB.' ;;
    restore-mobile-framebuffer) printf '%s\n' 'Previous display configuration restored on the installer USB.' ;;
esac
printf 'Rollback copy: %s\n' "$backup"
