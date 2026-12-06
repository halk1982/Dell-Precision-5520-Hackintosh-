# Dell Precision 5520 Hackintosh

This project aims to upgrade a Dell Precision 5520 from macOS Monterey 12.2 to the newest stable macOS this hardware can run. The current target is **macOS Sequoia 15**, which meets the owner's app-compatibility needs. Earlier experiments targeted **macOS Tahoe 26.7.3 (25G342)**. The owner wants to test one step at a time, first booting the installer from USB, then testing macOS on an external SSD before deciding whether to upgrade the internal Monterey installation in place and preserve its files and apps.

## Latest checkpoint: Sequoia

**6 December 2026.** The Dell reached the Sequoia desktop from the sealed `SequoiaLegacy` installation on the docked SSD. The successful boot used the 64 GB USB’s OpenCore 1.0.8 DEBUG EFI with `SecureBootModel=x86legacy`, `AppleDebug=true`, and `ApplePanic=true`.

The earlier `SequoiaTest` attempt stopped at system sealing with an IMG4 board-ID mismatch and error 1130. The first staged run on `SequoiaLegacy` left only a preparation snapshot. The recorded resume produced a final `com.apple.os.update-<hash>` snapshot and Monterey reported `Sealed: Yes`. The first boot of the sealed system restarted before Setup Assistant. The next boot reached Setup Assistant after boot and panic logging were enabled. The cause of the earlier restart remains undetermined.

The desktop confirms macOS 15.8.3 (24H241) running from the sealed external root. The owner reports possible typing-related display flicker, a nonfunctional touchscreen, and greyed-out native Wi-Fi. The running system shows the touchscreen and an HID interface on USB HS09, and itlwm 2.3.0 and WhateverGreen 1.7.1 are loaded. The running display report shows Metal 3 and the internal 4K panel at 48 Hz. Before the pixel clock override, Displays offered only 48 Hz at the selected scale. The published test EFI’s EDID override contains native 4K timings for both 60 Hz and 48 Hz. Sequoia’s live EDID matches the published override, including the 60 Hz descriptor. All three live framebuffers report a 450 MHz cap, below the 60 Hz timing’s pixel clock. The USB touchscreen appears as an Apple HID digitizer service, although touch input is unavailable in Sequoia. Compare the HID service with Monterey. The owner confirmed a repeat cold boot with the same USB configuration. The panel still flickers severely and the USB-C Ethernet adapter remains unverified in Sequoia. Monterey staged a checksum-verified HeliPort 1.5.0 image on SequoiaLegacy Data. The owner confirmed internet access from Sequoia after the HeliPort setup steps. Monterey reports 4K at 60 Hz, VoodooI2CHID touchscreen and precision touchpad services, and the USB-C Ethernet adapter as a network port. The trackpad worked after switching the USB EFI from PS/2 pointing drivers to I2C HID. Sequoia now shows the precision touchpad driver attached under TPXX. The EDID’s 48 Hz timing needs 426.62 MHz and its 60 Hz timing needs 533.28 MHz. WhateverGreen’s pixel clock override restored the 60 Hz option, and the owner reports that flicker persists. The owner confirmed 60 Hz selected and saw the panel flicker during window navigation while recording. A review of the capture showed normal window transitions without the whole-panel flash. The USB-C external monitor and internal panel both flicker with either the mouse or trackpad. The Monterey EFI dump confirms Skylake-specific connector overrides. The running Sequoia system confirms its Kaby Lake framebuffer, force-online, and pixel clock override. The reversible `AAPL,GfxYTile` test was verified in IORegistry and flicker persisted. The filtered graphics log had no matching events, and the owner restored the prior display configuration on the USB. The `0x591B0000` laptop framebuffer was verified live. Flicker persisted and USB-C video stopped while the monitor’s USB hub remained functional. The owner restored `0x59160000` and confirmed USB-C video returned. They recall that a Dell XPS 15 EFI component resolved similar flicker in Monterey while preserving 4K and touch. The loaded Monterey graphics and touch driver build UUIDs match official releases. Compare the working EFI’s bundle hashes, enabled extensions, and boot arguments before adapting a specific change. [Evidence, test procedure, and rollback](docs/sequoia-handoff-2026-12-05.md#x86legacy-install-test)


## Current checkpoint

*Historical Tahoe checkpoint (November 2026).*

**29 November 2026. The full Tahoe 26.7.3 installer boots to its utilities window.** The owner booted **Install macOS Tahoe (external)** with the working HFS+ driver and USBToolBox map, then reported Restore, Install Tahoe, the web browser and Disk Utility. Earlier Tahoe Recovery checks listed both external drives. Installation on the external SSD later failed staged content verification.

The owner authorized erasing the 500.1 GB external SSD. The erase completed and created the GUID partition map and APFS volume `TahoeTest`. In that installer session, the SSD was `disk5`, its APFS physical store was `disk5s2` and the mounted volume was `disk6s1`. `diskutil info` reported External, USB, writable and `OS Can Be Installed: Yes`. The 64.2 GB installer stick was `disk2`. The 1 TB internal NVMe remains the Monterey system and is outside the external installation test.

During the first install attempt, the installer began unmounting volumes and stopping HID services. The log shows APFS I/O error 5 on `disk4` during teardown and then a page-fault panic in `IOHIDFamily::didTerminate`. Disk numbering in that log is specific to that boot. The log does not establish which device caused the panic or whether the external install stage was fully staged.

The staged **macOS Installer (external)** boot reached the progress screen. It remained at **Less than a minute remaining** for a prolonged period. After a power cycle, the same stage restarted at an estimated 26 minutes and stalled again at the final time estimate.

**30 November 2026. The owner returned to Monterey after the second stall.** The external SSD's APFS container held 37.7 GB, including a 12.7 GB `TahoeTest` System volume, 20.7 GB on `TahoeTest - Data`, and populated Preboot and Recovery volumes. Monterey reported the System volume as `Sealed: No`. The Data volume contains `/Volumes/TahoeTest - Data/macOS Install Data/ia.log`.

The `ia.log` tail shows OSInstaller waking the update brain, starting personalization and FDR preflight, and logging `MSU: Starting prepare` at 22:09:02. The visible countdown continued until 22:36:53 while the tail showed no later OSInstaller milestone. `diskutil apfs listSnapshots` reported no snapshots on the TahoeTest System volume. The log tail establishes the last reported stage. The cause still needs the earlier installer context or a more specific update or crash log.

The filtered log confirms both attempts ended their OSInstaller milestone messages at `MSU: Starting prepare`, at 20:47:02 and 22:09:02. The search found no matching separate update or crash logs on the mounted Tahoe Data volume. The exact prepare failure is still undetermined.

Tahoe installer Terminal wrote and read a temporary `Precision5520TahoeProbe` variable. Monterey, booted through the internal EFI, read the same value after restart and removed the probe. This confirms basic NVRAM persistence across that restart. [Dortania NVRAM persistence test](https://dortania.github.io/OpenCore-Post-Install/misc/nvram.html#verifying-if-you-have-working-nvram)

The latest test changed the USB EFI from `SecureBootModel=Disabled` to `Default`, which OpenCore 1.0.8 resolves to `j152f` for the `MacBookPro16,1` SMBIOS. The full installer reached its utilities screen. A fresh installer pass on the existing `TahoeTest` volume ran overnight and **macOS Update Assistant** reported **Failed to update**. The owner returned to the internal macOS 12.2 system. [Secure Boot model test helper](tahoe-secure-boot-test.sh) · [OpenCore model table](https://github.com/acidanthera/OpenCorePkg/blob/1.0.8/Library/OcMacInfoLib/AutoGenerated.c)

The November 30 overnight `ia.log` records `MSU: Starting prepare` at 00:09:21 and then the explicit failure at 01:44:39. OSInstaller reports `com.apple.osinstall` code `-81` from `MobileSoftwareUpdateBOMErrorDomain` code `1`. A staged VoiceTrigger asset, `megatron_hsjs_v1_8bit.mlmodelc/model.espresso.weights`, differs from Apple's expected content checksum (`fb0ea78a` versus `2201c0cc`). The installer recommended a full replacement, flushed a more detailed log to `/Volumes/Update/install-log-latest.log`, and removed the incomplete System volume. Monterey consequently could not find `/Volumes/TahoeTest` for the snapshot check. This establishes a content verification failure. Its origin could be the source payload, reads from the installer media, writes to the external SSD, or the staged update process.

Monterey read both `SharedSupport.dmg` copies and `cmp` confirmed they match byte for byte. `hdiutil verify` validated the local image's checksums, including the overall CRC32 `EC276523`. The source and USB copy agree when read in Monterey. The Tahoe runtime reads, target SSD writes and staged file verification remain open. The previous Secure Boot config is saved at `EFI/OC/config.before-secure-boot-test.plist`.

The latest Monterey disk listing confirms that the 500.1 GB SSD holds only `TahoeTest - Data` (20.7 GB, currently no specific role), Preboot, Recovery and VM. The installer removed the incomplete Tahoe System volume. This also explains why Monterey could offer the remaining writable volume to Time Machine.

The owner ran `/bin/bash "/Volumes/Image Volume/tahoe-storage-check.sh"` from the Tahoe installer. The USB image copied to the SSD, `TahoeTest - Data` unmounted and remounted, and the stored image verified with the expected overall CRC32 `EC276523`. Verification took more than two and a half hours overall. The test confirms this large USB-to-SSD copy passed with Tahoe's USB drivers. Installer staging and extraction exercise additional operations. [Tahoe storage check](tahoe-storage-check.sh)

`TahoeFresh` was created on the same external SSD as a separate APFS volume. The installer reported `disk4s4` in container `disk4`, `Device Location: External`, and `OS Can Be Installed: Yes`. The owner reported another panic during the first-stage restart, then booted the staged **macOS Installer (external)** entry. Update Assistant again displayed **An error occurred preparing the software update** and offered only macOS 12.2 as a startup disk. The exact failure on the fresh target is still pending log confirmation.

The `TahoeFresh` log repeats `com.apple.osinstall` code `-81` and `MobileSoftwareUpdateBOMErrorDomain` code `1` for the same `megatron_hsjs_v1_8bit.mlmodelc/model.espresso.weights` asset in build 25G342. The reported pair is `fb0ea78a vs adf76f22`, compared with `fb0ea78a vs 2201c0cc` on `TahoeTest`. A clean per-volume install still failed verification, with one checksum changing between attempts. The installer removed the incomplete System volume. The verified bulk copy establishes a successful USB transfer, while inconsistent staged file verification can still involve RAM, the external storage path, or the installer process.

The owner reports roughly two to three years of normal use with Monterey and Windows, with occasional Monterey freezes, and identified the portable SSD as a roughly ten-year-old FaznSlim. The storage comparison takes priority over the proposed F12 memory test. A different target can test whether the external SSD or its connection contributed to the staged verification failures. The successful full-image copy is one verified transfer.

**Next checkpoint.** Inspect the second internal SSD as a possible installation target that preserves Windows. Disconnect the external drives with the Dell off, re-enable only the previously disabled Windows SSD in BIOS, and boot the regular Monterey EFI. Run `diskutil list internal physical` to identify the Windows drive and partition scheme. Check for suitable unallocated space before considering a separate APFS partition. Resizing or adding a partition on the Windows disk requires the owner's explicit approval before disk changes. A known-good external SSD or another connection remains an independent comparison.

To return to the working installer configuration from Monterey, run `bash tahoe-boot-mode.sh installer` with the 64 GB stick attached. The helper saves the verified Recovery config as `EFI/OC/config.recovery-verified.plist` and clears the temporary `Misc.BlessOverride` entry. Use F12 and choose **Install macOS Tahoe (external)**. The helper's `recovery` mode restores the verified RAM-backed Recovery option. [Boot mode helper](tahoe-boot-mode.sh)

## Recovery boot investigation

The full installer previously reached the Tahoe kernel and timed out waiting for its installer volume UUID, including after Monterey confirmed the USB map change to `AppleUSBHostMergeProperties`. The RAM-backed Recovery image booted after replacing `OpenHfsPlus.efi` with `HfsPlus.efi`. With the old USB map, both controllers bound in Recovery without child devices. USBToolBox 1.2.0 applies the existing map with Tahoe's `usb-port-number` and `usb-port-type` keys. The Dell map matches the two PCI controllers directly and retains the seven XHC and two TBTU port definitions. After conversion, Recovery's USB tree showed the flash drive, touchscreen and webcam under `XHC` and the SSD under `TBTU`. The full installer then booted with the same port map. [USBToolBox Tahoe map conversion](https://github.com/USBToolBox/kext/blob/1.2.0/USBToolBox/USBToolBox.cpp) · [USBToolBox test helper](tahoe-usbtoolbox-test.sh) · [Dell port map](UTBMap.kext/Contents/Info.plist)

The 64 GB stick has `BaseSystem/BaseSystem.dmg` and `BaseSystem/BaseSystem.chunklist` on its HFS+ installer volume. The first test aimed to expose a copy of that pair in `com.apple.recovery.boot` with `Tahoe Recovery Test` as the label. Pressing Space revealed only `Recovery 12.2 (dmg)`, the Monterey Recovery entry, at that stage.

The Monterey readback confirmed the label and both Recovery files, including the 1,462,025,716-byte DMG. The HFS+ volume has the same folder ID (160) in `finderinfo[0]` and `finderinfo[5]`, both pointing to the installer’s `System/Library/CoreServices`. OpenCore 1.0.8 skips the duplicate path before reaching conventional Recovery folder discovery. [OpenCore duplicate-path handling](https://github.com/acidanthera/OpenCorePkg/blob/1.0.8/Library/OcBootManagementLib/BootEntryInfo.c)

The temporary `Misc.BlessOverride` entry `\com.apple.recovery.boot\` exposed Tahoe Recovery in the picker. Selecting it returned `OCB: LoadImage failed - Unsupported`. OpenCore can report that status when loading the DMG or its EFI boot image fails, before starting Tahoe. The original USB installer reached the kernel and then timed out, so the two boots stopped at different stages. The current USB config uses `DmgLoading=Signed` and has a pre-override backup at `EFI/OC/config.before-recovery-override.plist`. [OpenCore custom path and failure reporting](https://github.com/acidanthera/OpenCorePkg/blob/1.0.8/Library/OcBootManagementLib/BootEntryManagement.c) · [OpenCore DMG load status](https://github.com/acidanthera/OpenCorePkg/blob/1.0.8/Library/OcBootManagementLib/DefaultEntryChoice.c)

Monterey identified the Recovery image as uncompressed, read-only UDIF (`UDRO`) with a GUID partition table and an `Apple_APFS` partition. The 36-byte chunklist header reports the `CNKL` magic, signature method 1 and 140 chunks. That identifies the format. OpenCore verifies the signature and image bytes as part of loading. The test EFI has `UEFI.APFS.EnableJumpstart=true`, and OpenCore explicitly connects the APFS partition of a mounted disk image. [OpenCore signed DMG loader](https://github.com/acidanthera/OpenCorePkg/blob/1.0.8/Library/OcBootManagementLib/DmgBootSupport.c) · [OpenCore disk image block I/O](https://github.com/acidanthera/OpenCorePkg/blob/1.0.8/Library/OcAppleDiskImageLib/OcAppleDiskImageBlockIo.c)

The read-only attachment verified all UDIF CRC32 checksums and confirmed an APFS EFI JumpStart record at block `4012`. [OpenCore JumpStart reader](https://github.com/acidanthera/OpenCorePkg/blob/1.0.8/Library/OcApfsLib/OcApfsIo.c)

The OpenCore 1.0.8 debug run confirmed the selection was **Tahoe Recovery Test** and printed `OCDI: Failed to load DMG file` about 101 seconds later. OpenCore had allocated memory for the image. Loading the DMG bytes from the HFS+ volume failed before signature verification, APFS mounting or kernel startup. The log does not report the exact read status or offset. [OpenCore DMG read step](https://github.com/acidanthera/OpenCorePkg/blob/1.0.8/Library/OcAppleDiskImageLib/OcAppleDiskImageLib.c) · [OpenCore RAM disk file loader](https://github.com/acidanthera/OpenCorePkg/blob/1.0.8/Library/OcAppleRamDiskLib/OcAppleRamDiskLib.c)

The HFS+ test helper verified the 64 GB stick and downloaded the pinned x86-64 `HfsPlus.efi` from Acidanthera's OcBinaryData. It saved `EFI/OC/config.before-hfs-test.plist` and switched the single HFS+ driver entry. The same Recovery image then booted to the utilities window. The helper's `restore` command restores the previous HFS+ driver configuration if needed. [HFS+ test helper](tahoe-recovery-hfs-test.sh)

The debug helper installs OpenCore 1.0.8 DEBUG and sets `Misc.Debug.Target=67` for the USB EFI log. The pre-debug backup is at `Precision5520-before-recovery-debug` on the USB EFI partition. With the HFS test rolled back, `bash tahoe-recovery-debug.sh restore` restores the pre-debug EFI. [Recovery debug helper](tahoe-recovery-debug.sh)

## USB port map test already attempted

The test used the 64 GB stick directly in the left USB-A port beside USB-C, with the external SSD disconnected. The picker entry **Shut down (Tahoe test EFI)** identifies the intended EFI. Choose **Install macOS Tahoe (external)** for the full installer on the stick.

To apply the test from Monterey, run the published script below. It identifies the mounted Tahoe installer and its EFI partition, checks the picker marker and original map, and backs up the map before replacement.

```bash
script="$HOME/Downloads/tahoe-usb-map-test.sh"
curl -fL 'https://raw.githubusercontent.com/halk1982/Dell-Precision-5520-Hackintosh-/8f105259fc241295ce2c8d836e3b27c1134d0549/tahoe-usb-map-test.sh' -o "$script" &&
/bin/bash "$script"
```

The test switches the built-in XHC controller’s port map from `AppleUSBMergeNub` to `AppleUSBHostMergeProperties` using the same seven ports. The backup is `USBPorts-before-XHC-test.plist` at the root of the USB EFI partition. To roll back that map from Monterey, run `/bin/bash "$HOME/Downloads/tahoe-usb-map-test.sh" restore`. Apply and restore were checked on copies of the packaged EFI with simulated macOS disk utilities.

## Machine and drives

| Item | Verified setup |
| --- | --- |
| Dell Precision 5520 | Intel Core i7-6820HQ (Skylake), 16 GB RAM, Intel HD Graphics 530, NVIDIA dGPU disabled |
| Internal display and input | 3840 × 2160 touchscreen. Touch and brightness work in Monterey. The touchscreen appears on USB `HS09`. VoodooI2C and VoodooI2CHID are part of the existing input setup. |
| Internal system | Monterey 12.2 (21D49), OpenCore 0.7.9, `MacBookPro13,3`, approximately 1 TB NVMe. Use this EFI to return to the working Monterey setup. |
| Second internal SSD | Windows 10, disabled in BIOS during previous Tahoe testing. Pending read-only inventory. |
| Wi-Fi | Intel PCI ID `8086:24fd`. Monterey runs AirportItlwm but switching networks or toggling Wi-Fi can require a reboot. The Tahoe test EFI includes itlwm, which uses HeliPort in the installed OS. |
| USB-A | On the left port, Monterey sees the 64 GB USB 3 stick on `SS02` and saw an older USB stick on `HS02`. The right port did not enumerate that older stick in Monterey. Both USB-A ports worked in Windows. |
| USB-C | Monterey detected the 500.1 GB external SSD on USB-C while the installer stick was in the left USB-A port. The owner previously reported that USB peripherals on a USB-C monitor stopped after sleep. |
| External SSD | Roughly ten-year-old 500.1 GB FaznSlim portable SSD. The owner authorized erasing its original `New Volume` partition. It now holds the APFS volumes and logs from the incomplete Tahoe installs. |
| Installer stick | 64.2 GB GPT drive with a 209.7 MB EFI partition and a Journaled HFS+ volume named `Install macOS Tahoe`. It appeared as `disk2` in Monterey. Check the current identifier before any disk command. |

## Published artifacts

- The 8 GB stick was used for the first OpenCore picker test. The custom shutdown entry confirmed the Dell booted from the test EFI through F12. [OpenCore picker test ZIP](Precision5520-OpenCore-picker-test.zip)
- The Tahoe installer EFI uses OpenCore 1.0.8 and `MacBookPro16,1`. It supplies a Kaby Lake iGPU spoof for HD 530 through WhateverGreen and preserves the 4K panel EDID with a corrected checksum. The byte values are `16590000` for `device-id` and `00001659` for `AAPL,ig-platform-id`. The config passed OpenCore 1.0.8’s `ocvalidate`. Graphics, sleep, Wi-Fi, touch and brightness still require Tahoe hardware validation. Audio and Bluetooth are deferred. The ZIP includes upstream version references and `Prepare-Identity.command` for a fresh test EFI. Generate identity values locally and keep the resulting config private. [Tahoe 26.7.3 test EFI ZIP](Precision5520-Tahoe-26.7.3-test-EFI.zip)
- The USB port map test goes on top of the EFI already on the 64 GB installer stick. [USB map test script](tahoe-usb-map-test.sh)

## Boot investigation

1. The downloaded `InstallAssistant.pkg` was verified as signed Apple Software. Apple’s `createinstallmedia` completed, and `diskutil verifyVolume` passed on the resulting HFS+ installer volume. Its volume UUID is `742232D5-8A84-3A2A-8331-DB9CB8ACDCDB`.
2. F12 loaded the Tahoe test EFI. After selecting the external installer, Apple’s booter loaded the normal kernel collection and handed off to the kernel. The kernel logged the same installer volume UUID and later printed `Still waiting for root device` before the prohibitory sign. It could see the internal NVMe. The early `Err(0xE)` messages appeared before successful kernel handoff.
3. Earlier boots reproduced the failure with the external SSD disconnected, through a USB-C hub, with the USB ACPI edits below, and with `-igfxvesa`.
4. The `io=0x1000` diagnostic captured the service tree at the timeout. The internal XHC branch showed `AppleUSBXHCISPT`. No USB port children or installer stick were visible beneath it. Monterey’s corresponding branch has `SS02` with the stick attached. This points to USB port enumeration after the firmware-to-kernel handoff. [Apple XNU root-device wait code](https://github.com/apple-oss-distributions/xnu/blob/main/iokit/bsddev/IOKitBSDInit.cpp)
5. The boot after switching the XHC map to `AppleUSBHostMergeProperties` still stopped before Recovery. Its log shows the same wait for the installer volume. The later Monterey readback confirmed the new matching class was on the stick.

### Settings on the test stick

These troubleshooting changes were applied to the copy on the 64 GB stick after extracting the Tahoe EFI ZIP. The ZIP is the baseline for comparison.

| Setting | Published EFI | Diagnostic boot on the stick |
| --- | --- | --- |
| `ACPI.Add.8.Enabled` for `SSDT-USBP.aml` | `true` | `false` |
| `ACPI.Delete.0.Enabled` for `xh_rvp11` | `true` | `false` |
| `boot-args` | `-v keepsyms=1 debug=0x100 agdpmod=vit9696` | `-v keepsyms=1 debug=0x100 agdpmod=vit9696 -igfxvesa io=0x1000` |

The USB port map script changes `EFI/OC/Kexts/USBPorts.kext/Contents/Info.plist`. Its two replacements apply to the `MacBookPro16,1-XHC` personality. The XHC map contains `HS01`, `HS02`, `HS04`, `HS09`, `HS12`, `SS01` and `SS02`. The Thunderbolt USB controller uses the separate `TBTU` personality.

## Resume in a new discussion

Select this GitHub repository on `main` and say, “Read the README and continue the Dell Precision 5520 Tahoe project.” Include any new output from the current checkpoint. Use the Dell for physical boot tests and keep the internal Monterey EFI available as the recovery path.
