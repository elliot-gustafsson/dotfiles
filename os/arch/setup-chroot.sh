#!/bin/bash
set -euo pipefail

# Chroot / system configuration stage (run inside `arch-chroot /mnt`).
# Configures everything except Secure Boot so the system is ready on first boot.

if [ "$EUID" -ne 0 ]; then
    echo "Please run as root inside chroot."
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Ignore any USERNAME/HOSTNAME from env; use /root/.install_config or prompt interactively
unset USERNAME HOSTNAME
if [ -f /root/.install_config ]; then
    # shellcheck disable=SC1091
    source /root/.install_config
fi

if [ -z "${USERNAME:-}" ]; then
    read -r -p "Enter the USERNAME to create/configure [elliot]: " USERNAME
    USERNAME="${USERNAME:-elliot}"
    if ! [[ "$USERNAME" =~ ^[a-z_][a-z0-9_-]*$ ]]; then
        echo "Error: Invalid username '$USERNAME' (use lowercase letters, digits, '_' or '-')."
        exit 1
    fi
fi

if [ -z "${HOSTNAME:-}" ]; then
    read -r -p "Enter the HOSTNAME [elliot]: " HOSTNAME
    HOSTNAME="${HOSTNAME:-elliot}"
    if ! [[ "$HOSTNAME" =~ ^[a-zA-Z0-9]([a-zA-Z0-9-]*[a-zA-Z0-9])?$ ]]; then
        echo "Error: Invalid hostname '$HOSTNAME'."
        exit 1
    fi
fi

TIMEZONE="${TIMEZONE:-Europe/Stockholm}"
KEYMAP="${KEYMAP:-sv-latin1}"
LOCALE="${LOCALE:-en_US.UTF-8}"
REGION_LOCALE="${REGION_LOCALE:-sv_SE.UTF-8}"
SETUP_NVIDIA_GRUB="${SETUP_NVIDIA_GRUB:-false}"
ENABLE_SSH="${ENABLE_SSH:-false}"
ENCRYPT="${ENCRYPT:-false}"
LUKS_UUID="${LUKS_UUID:-}"
LUKS_MAPPER="${LUKS_MAPPER:-cryptroot}"

# Fallback for manual runs without .install_config: detect a LUKS-backed root.
if [ "$ENCRYPT" != "true" ]; then
    ROOT_SRC="$(findmnt -n -o SOURCE / | sed 's/\[.*\]$//')"
    if [ -n "$ROOT_SRC" ] && [ "$(lsblk -n -d -o TYPE "$ROOT_SRC" 2>/dev/null)" = "crypt" ]; then
        ENCRYPT="true"
        LUKS_MAPPER="$(basename "$ROOT_SRC")"
        LUKS_UUID="$(lsblk -n -s -o UUID,FSTYPE "$ROOT_SRC" | awk '$2 == "crypto_LUKS" {print $1; exit}')"
    fi
fi

if [ "$ENCRYPT" = "true" ] && [ -z "$LUKS_UUID" ]; then
    echo "Error: ENCRYPT=true but the LUKS UUID could not be determined."
    exit 1
fi

echo "==================================================="
echo "   ARCH LINUX SYSTEM SETUP (CHROOT STAGE)          "
echo "==================================================="

# 1. Time & Locale
echo "--> Configuring timezone, locale, keymap, hostname..."
ln -sf "/usr/share/zoneinfo/${TIMEZONE}" /etc/localtime
hwclock --systohc
sed -i "s/^#${LOCALE}/${LOCALE}/" /etc/locale.gen
sed -i "s/^#${REGION_LOCALE}/${REGION_LOCALE}/" /etc/locale.gen
locale-gen
cat <<EOF > /etc/locale.conf
LANG=${LOCALE}
LC_NUMERIC=${REGION_LOCALE}
LC_TIME=${REGION_LOCALE}
LC_MONETARY=${REGION_LOCALE}
LC_PAPER=${REGION_LOCALE}
LC_NAME=${REGION_LOCALE}
LC_ADDRESS=${REGION_LOCALE}
LC_TELEPHONE=${REGION_LOCALE}
LC_MEASUREMENT=${REGION_LOCALE}
EOF
echo "KEYMAP=${KEYMAP}" > /etc/vconsole.conf
echo "${HOSTNAME}" > /etc/hostname

# 2. Services & zram swap
echo "--> Enabling services & configuring zram swap..."
systemctl enable NetworkManager
systemctl enable systemd-timesyncd
systemctl enable gdm
if [ "$ENABLE_SSH" = "true" ]; then
    systemctl enable sshd
fi

cat <<'EOF' > /etc/systemd/zram-generator.conf
[zram0]
zram-size = min(ram / 2, 8192)
compression-algorithm = zstd
EOF

cat <<'EOF' > /etc/sysctl.d/99-vm-zram-parameters.conf
vm.swappiness = 180
vm.watermark_boost_factor = 0
vm.watermark_scale_factor = 125
vm.page-cluster = 0
EOF

# 3. Root & User Passwords
if [ -n "${ROOT_PASSWORD:-}" ]; then
    echo "root:${ROOT_PASSWORD}" | chpasswd
else
    echo "--> Set ROOT password:"
    passwd
fi

if ! id "$USERNAME" &>/dev/null; then
    echo "--> Creating user: $USERNAME"
    useradd -m -G wheel -s /bin/bash "$USERNAME"
fi

if [ -n "${USER_PASSWORD:-}" ]; then
    echo "${USERNAME}:${USER_PASSWORD}" | chpasswd
else
    echo "--> Set USER password for $USERNAME:"
    passwd "$USERNAME"
fi

# Passwordless wheel temporarily for AUR builds
echo "%wheel ALL=(ALL:ALL) NOPASSWD: ALL" > /etc/sudoers.d/wheel

# 4. GRUB Setup (TPM + --disable-shim-lock ready for Secure Boot later)
echo "--> Installing GRUB..."
grub-install \
    --target=x86_64-efi \
    --efi-directory=/boot \
    --bootloader-id=arch \
    --modules="tpm" \
    --disable-shim-lock

grub-install \
    --target=x86_64-efi \
    --efi-directory=/boot \
    --removable \
    --modules="tpm" \
    --disable-shim-lock

# Disable kernel zswap so it doesn't intercept pages in front of zram
if ! grep -q "zswap.enabled=0" /etc/default/grub; then
    sed -i 's/GRUB_CMDLINE_LINUX_DEFAULT="/GRUB_CMDLINE_LINUX_DEFAULT="zswap.enabled=0 /' /etc/default/grub
fi

if [ "$SETUP_NVIDIA_GRUB" = "true" ]; then
    if ! grep -q "nvidia_drm.modeset=1" /etc/default/grub; then
        echo "--> Configuring GRUB for NVIDIA (DRM Modeset + fbdev)..."
        sed -i 's/GRUB_CMDLINE_LINUX_DEFAULT="/GRUB_CMDLINE_LINUX_DEFAULT="nvidia_drm.modeset=1 nvidia_drm.fbdev=1 /' /etc/default/grub
    fi
    systemctl enable nvidia-suspend.service nvidia-resume.service nvidia-hibernate.service
fi

# 4b. LUKS: unlock root in the initramfs
#
# /boot is the (unencrypted) ESP, so GRUB never touches the LUKS volume and
# GRUB_ENABLE_CRYPTODISK is not needed; the initramfs prompts for the passphrase.
# Both files below are declarative and idempotent; no kernel cmdline changes are needed
# (grub-mkconfig already adds root=UUID=<btrfs uuid>, which appears once unlocked).
if [ "$ENCRYPT" = "true" ]; then
    echo "--> Configuring initramfs to unlock the LUKS root..."

    # Drop-in that overrides HOOKS from /etc/mkinitcpio.conf (which stays untouched, so
    # package updates never need a .pacnew merge). Arch's default systemd HOOKS, plus:
    #   - keyboard moved before autodetect: include *all* keyboard drivers, so a USB/dock
    #     keyboard that wasn't plugged in when the image was built still works at the prompt
    #   - sd-encrypt after block: unlock LUKS (sd-vconsole before it applies the keymap)
    mkdir -p /etc/mkinitcpio.conf.d
    cat <<'CONF' > /etc/mkinitcpio.conf.d/10-luks.conf
HOOKS=(base systemd keyboard autodetect microcode modconf kms sd-vconsole block sd-encrypt filesystems fsck)
CONF

    # x-initrd.attach: sd-encrypt copies this entry into the initramfs' /etc/crypttab, so it
    # is unlocked in early boot. Password "none" = prompt. TRIM/perf flags live in the LUKS2 header.
    cat <<CRYPTTAB > /etc/crypttab
# <name> <device> <password> <options>
${LUKS_MAPPER} UUID=${LUKS_UUID} none x-initrd.attach
CRYPTTAB

    # Regenerate now that the hooks, crypttab and /etc/vconsole.conf (prompt keymap) exist.
    mkinitcpio -P
fi

# 5. AUR (snapper-rollback)
if ! command -v snapper-rollback &>/dev/null; then
    echo "--> Installing snapper-rollback from AUR..."
    rm -rf "/home/${USERNAME}/snapper-rollback"
    sudo -u "$USERNAME" git clone https://aur.archlinux.org/snapper-rollback.git "/home/${USERNAME}/snapper-rollback"
    (
        cd "/home/${USERNAME}/snapper-rollback"
        sudo -u "$USERNAME" makepkg -sfi --noconfirm
    )
    rm -rf "/home/${USERNAME}/snapper-rollback"
fi

# 6. GNOME, Extensions, dconf, Keymap & User Dotfiles
echo "--> Configuring GNOME and user dotfiles..."
TARGET_USER="$USERNAME" bash "${SCRIPT_DIR}/configure-gnome.sh"

# Save a copy of dotfiles in the user's home for post-boot Secure Boot / updates
REPO_SRC="$(cd "${SCRIPT_DIR}/../.." && pwd)"
if [ "$REPO_SRC" != "/home/${USERNAME}/.dotfiles" ]; then
    rm -rf "/home/${USERNAME}/.dotfiles"
    cp -a "$REPO_SRC" "/home/${USERNAME}/.dotfiles"
    chown -R "${USERNAME}:${USERNAME}" "/home/${USERNAME}/.dotfiles"
fi

# 7. Snapper Configuration (root only, --no-dbus inside chroot)
#
# Flat Btrfs layout: `@` -> `/`, `@home` -> `/home`, `@snapshots` -> `/.snapshots` (subvolid=5).
#
# Rollback & Recovery Reference:
#   1. Standard rollback (bootable system):
#        sudo snapper -c root list
#        sudo snapper-rollback <ID>
#        sudo reboot
#   2. Emergency rollback (system won't boot):
#        - Select "Btrfs Snapshots" in the GRUB menu and boot a working snapshot (Read-Only).
#        - Verify the system works, then run:
#            sudo snapper-rollback <ID>
#            sudo reboot
#   Note: `/home` lives on `@home` and is intentionally excluded from root rollbacks.
echo "--> Configuring Snapper..."
if [ ! -f /etc/snapper/configs/root ]; then
    umount /.snapshots 2>/dev/null || true
    rm -rf /.snapshots
    snapper --no-dbus -c root create-config /
    btrfs subvolume delete /.snapshots
    mkdir -p /.snapshots
    mount /.snapshots
    chmod 750 /.snapshots
fi

sed -i 's/TIMELINE_LIMIT_HOURLY="10"/TIMELINE_LIMIT_HOURLY="5"/' /etc/snapper/configs/root
sed -i 's/TIMELINE_LIMIT_DAILY="10"/TIMELINE_LIMIT_DAILY="7"/' /etc/snapper/configs/root
sed -i 's/TIMELINE_LIMIT_WEEKLY="0"/TIMELINE_LIMIT_WEEKLY="0"/' /etc/snapper/configs/root
sed -i 's/TIMELINE_LIMIT_MONTHLY="10"/TIMELINE_LIMIT_MONTHLY="0"/' /etc/snapper/configs/root
sed -i 's/TIMELINE_LIMIT_YEARLY="10"/TIMELINE_LIMIT_YEARLY="0"/' /etc/snapper/configs/root

ROOT_UUID="$(findmnt -n -o UUID / || true)"
if [ -z "$ROOT_UUID" ]; then
    ROOT_UUID="$(awk '$2 == "/" {print $1}' /etc/fstab | sed 's/^UUID=//')"
fi

cat <<CONF > /etc/snapper-rollback.conf
[root]
mountpoint = /run/btrfsroot
subvol_main = @
subvol_snapshots = @snapshots
dev = /dev/disk/by-uuid/${ROOT_UUID}
CONF

snapper --no-dbus -c root list | grep -q "Root Initial" \
    || snapper --no-dbus -c root create --description "Root Initial"

systemctl enable grub-btrfsd
systemctl enable snapper-timeline.timer
systemctl enable snapper-boot.timer

# 8. Final GRUB Config & Security Cleanup
grub-mkconfig -o /boot/grub/grub.cfg
if ! grep -q 'grub-btrfs' /boot/grub/grub.cfg || [ ! -s /boot/grub/grub-btrfs.cfg ]; then
    echo "--> Scheduling one-time grub-mkconfig on first boot for grub-btrfs..."
    cat <<'EOF' > /etc/systemd/system/grub-btrfs-init.service
[Unit]
Description=Generate initial GRUB config with grub-btrfs snapshots menu
After=local-fs.target grub-btrfsd.service

[Service]
Type=oneshot
ExecStart=/bin/sh -c '/usr/bin/grub-mkconfig -o /boot/grub/grub.cfg && systemctl disable grub-btrfs-init.service && rm -f /etc/systemd/system/grub-btrfs-init.service'

[Install]
WantedBy=multi-user.target
EOF
    systemctl enable grub-btrfs-init.service
fi
echo "%wheel ALL=(ALL:ALL) ALL" > /etc/sudoers.d/wheel
rm -f /root/.install_config
if [ "$REPO_SRC" = "/root/dotfiles" ] && [ -d "/home/${USERNAME}/.dotfiles" ]; then
    rm -rf /root/dotfiles
fi

echo "==================================================="
echo "   CHROOT SETUP COMPLETE!"
echo "   Exit chroot, unmount, and reboot:"
echo "     exit"
echo "     umount -R /mnt && reboot"
echo ""
echo "   On first boot, install remaining desktop/dev apps:"
echo "     make -C ~/.dotfiles/os/arch install-things"
echo ""
echo "   After clearing BIOS Secure Boot keys (Setup Mode),"
echo "   run:"
echo "     make -C ~/.dotfiles/os/arch setup-secure-boot"
echo "==================================================="
