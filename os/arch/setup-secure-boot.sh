#!/bin/bash
set -euo pipefail

# Secure Boot Setup for Arch Linux (UEFI + GRUB + sbctl)
#
# Prerequisites (BIOS):
#   1. Boot -> Secure Boot -> Key Management: switch from "Default" to "Custom".
#   2. Clear Secure Boot keys so firmware enters Setup Mode ("Setup Mode: Enabled").
#
# Usage:
#   sudo ./setup-secure-boot.sh
#   sudo MICROSOFT_KEYS=false ./setup-secure-boot.sh   # skip Microsoft keys if not dual-booting Windows
#
# Notes:
#   - `sbctl status` reporting "Installed: ✗ sbctl is not installed" just means `sbctl create-keys`
#     hasn't created keys yet (not that the `sbctl` package is missing).
#   - `sbctl enroll-keys -m` includes Microsoft vendor keys (needed for Windows dual-boot / Option ROMs).
#   - `--modules="tpm" --disable-shim-lock` disables shim and tells GRUB to use TPM to verify boot files.
#   - After running, enable Secure Boot in BIOS ("Windows UEFI Mode"), reboot, and verify `sbctl status`
#     shows: Setup Mode: Disabled, Secure Boot: Enabled.
#   - If duplicate EFI entries exist (e.g. "UEFI OS" alongside "arch"), remove old ones with:
#       efibootmgr
#       sudo efibootmgr -b XXXX -B

MICROSOFT_KEYS="${MICROSOFT_KEYS:-true}"
EFI_DIR="${EFI_DIR:-/boot}"
BOOTLOADER_ID="${BOOTLOADER_ID:-arch}"

if [ "$EUID" -ne 0 ]; then
  echo "Please run as root (e.g. sudo $0)"
  exit 1
fi

if [ ! -d /sys/firmware/efi ]; then
  echo "Error: System did not boot in UEFI mode (/sys/firmware/efi missing)."
  exit 1
fi

echo "==> Ensuring sbctl and efibootmgr are installed..."
pacman -S --needed --noconfirm sbctl efibootmgr

STATUS_OUT="$(sbctl status || true)"
echo "$STATUS_OUT"
echo ""

SETUP_MODE="$(printf '%s\n' "$STATUS_OUT" | awk -F: '/Setup Mode/ {print $2}')"
SECURE_BOOT="$(printf '%s\n' "$STATUS_OUT" | awk -F: '/Secure Boot/ {print $2}')"
INSTALLED="$(printf '%s\n' "$STATUS_OUT" | awk -F: '/Installed/ {print $2}')"

# 1. Create keys if not present
if echo "$INSTALLED" | grep -qi "not installed"; then
  if ! echo "$SETUP_MODE" | grep -qi "enabled"; then
    echo "Error: Firmware is NOT in Setup Mode."
    echo "Reboot into BIOS -> Boot -> Secure Boot -> Key Management and clear Secure Boot keys first."
    exit 1
  fi
  echo "==> Creating Secure Boot keys..."
  sbctl create-keys
fi

# 2. Enroll keys if still in Setup Mode
if echo "$SETUP_MODE" | grep -qi "enabled"; then
  echo "==> Enrolling keys..."
  if [ "$MICROSOFT_KEYS" = "true" ]; then
    sbctl enroll-keys -m
  else
    sbctl enroll-keys
  fi
elif echo "$SECURE_BOOT" | grep -qi "enabled"; then
  echo "==> Secure Boot already enabled; skipping key enrollment and re-verifying binaries."
fi

# 3. Reinstall GRUB with TPM support & --disable-shim-lock
echo "==> Reinstalling GRUB (${BOOTLOADER_ID}) with TPM module and --disable-shim-lock..."
grub-install \
  --target=x86_64-efi \
  --efi-directory="$EFI_DIR" \
  --bootloader-id="$BOOTLOADER_ID" \
  --modules="tpm" \
  --disable-shim-lock

grub-install \
  --target=x86_64-efi \
  --efi-directory="$EFI_DIR" \
  --removable \
  --modules="tpm" \
  --disable-shim-lock

grub-mkconfig -o "${EFI_DIR}/grub/grub.cfg"

# 4. Sign GRUB, kernels, and any remaining unsigned EFI binaries
echo "==> Signing boot files..."
for f in \
  "${EFI_DIR}/EFI/${BOOTLOADER_ID}/grubx64.efi" \
  "${EFI_DIR}/EFI/BOOT/BOOTX64.EFI" \
  "${EFI_DIR}"/vmlinuz-*; do
  if [ -f "$f" ]; then
    sbctl sign -s "$f"
  fi
done

while IFS= read -r file; do
  [ -f "$file" ] && sbctl sign -s "$file"
done < <(sbctl verify 2>/dev/null | awk '/is not signed/ {for (i=1; i<=NF; i++) if ($i ~ /^\//) print $i}')

echo ""
echo "==> Verification:"
sbctl verify || true
echo ""
sbctl status
echo ""
echo "==> Current EFI boot entries:"
efibootmgr
echo ""
echo "Done. Reboot, enable Secure Boot in BIOS (if not already on), and verify with 'sbctl status'."
echo "If an old 'GRUB' or 'UEFI OS' entry appears alongside '${BOOTLOADER_ID}', remove it with: sudo efibootmgr -b XXXX -B"
