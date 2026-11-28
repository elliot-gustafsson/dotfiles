#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"

# --- CONFIGURATION VARIABLES ---
TIMEZONE="${TIMEZONE:-Europe/Stockholm}"
KEYMAP="${KEYMAP:-sv-latin1}"
LOCALE="${LOCALE:-en_US.UTF-8}"
ENABLE_SSH="${ENABLE_SSH:-false}"
AUTO_CHROOT="${AUTO_CHROOT:-false}"

unset DISK CONFIRM USERNAME HOSTNAME NVID_CHOICE

echo "==================================================="
echo "   ARCH LINUX BASE INSTALLER (LIVE ISO STAGE)      "
echo "==================================================="

# 1. USER, HOSTNAME & DISK SELECTION (always interactive)
read -r -p "Enter the USERNAME to create [elliot]: " USERNAME
USERNAME="${USERNAME:-elliot}"
if ! [[ "$USERNAME" =~ ^[a-z_][a-z0-9_-]*$ ]]; then
    echo "Error: Invalid username '$USERNAME' (use lowercase letters, digits, '_' or '-')."
    exit 1
fi

read -r -p "Enter the HOSTNAME [elliot]: " HOSTNAME
HOSTNAME="${HOSTNAME:-elliot}"
if ! [[ "$HOSTNAME" =~ ^[a-zA-Z0-9]([a-zA-Z0-9-]*[a-zA-Z0-9])?$ ]]; then
    echo "Error: Invalid hostname '$HOSTNAME'."
    exit 1
fi

echo ""
lsblk
echo ""
read -r -p "Enter the TARGET DISK (e.g., /dev/nvme0n1, /dev/sda, or /dev/vda): " DISK

if [ -z "$DISK" ]; then echo "Error: No disk specified."; exit 1; fi

echo "!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!"
echo "WARNING: ALL DATA ON $DISK WILL BE DESTROYED."
echo "!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!"
read -r -p "Are you absolutely sure? (Type 'YES' to proceed): " CONFIRM
if [ "$CONFIRM" != "YES" ]; then echo "Aborting."; exit 1; fi

# 2. PARTITIONING
echo "--> Partitioning $DISK..."
sgdisk -Z "$DISK"
sgdisk -a 2048 -o "$DISK"

# Part 1: EFI (512M)
# Part 2: Root (Remaining)
sgdisk -n 1::+512M -t 1:ef00 -c 1:"EFI System" "$DISK"
sgdisk -n 2::-0    -t 2:8300 -c 2:"Arch Linux" "$DISK"
partprobe "$DISK" 2>/dev/null || true
udevadm settle 2>/dev/null || sleep 1

if [[ "$DISK" =~ (nvme|mmcblk|loop) ]]; then
    PART1="${DISK}p1"
    PART2="${DISK}p2"
else
    PART1="${DISK}1"
    PART2="${DISK}2"
fi

# 3. FORMATTING & SUBVOLUMES
echo "--> Formatting partitions..."
mkfs.vfat -F32 -n "EFI" "$PART1"
mkfs.btrfs -L "Arch" -f "$PART2"

echo "--> Creating Btrfs Subvolumes (Flat Layout)..."
mount "$PART2" /mnt
btrfs subvolume create /mnt/@
btrfs subvolume create /mnt/@home
btrfs subvolume create /mnt/@snapshots
btrfs subvolume create /mnt/@log
btrfs subvolume create /mnt/@cache
umount /mnt

# 4. MOUNTING
echo "--> Mounting subvolumes..."
MOUNT_OPT="compress=zstd:1,noatime"
mount -o "$MOUNT_OPT,subvol=@" "$PART2" /mnt
mkdir -p /mnt/{home,boot,var/log,var/cache,.snapshots}

mount -o "$MOUNT_OPT,subvol=@home" "$PART2" /mnt/home
mount -o "$MOUNT_OPT,subvol=@log" "$PART2" /mnt/var/log
mount -o "$MOUNT_OPT,subvol=@cache" "$PART2" /mnt/var/cache
mount -o "$MOUNT_OPT,subvol=@snapshots" "$PART2" /mnt/.snapshots
mount "$PART1" /mnt/boot

# 5. NVIDIA PROMPT & BASE INSTALL
echo "--> Preparing for System Installation..."

NVIDIA_PACKAGES=""
SETUP_NVIDIA_GRUB="false"

echo ""
if grep -qi '^0x10de$' /sys/bus/pci/devices/*/vendor 2>/dev/null || (command -v lspci &>/dev/null && lspci | grep -qi "nvidia"); then
    echo "---------------------------------------------------"
    echo "  [!] NVIDIA GPU DETECTED"
    echo "---------------------------------------------------"
else
    echo "--> No NVIDIA GPU detected."
fi

read -r -p "Install NVIDIA open drivers (nvidia-open)? [y/N]: " NVID_CHOICE
if [[ "${NVID_CHOICE:-n}" =~ ^[Yy]$ ]]; then
    echo "--> Open-kernel NVIDIA drivers (nvidia-open) will be installed."
    NVIDIA_PACKAGES="nvidia-open nvidia-utils nvidia-settings"
    SETUP_NVIDIA_GRUB="true"
else
    echo "--> Skipping NVIDIA drivers."
fi
echo ""

echo "--> Installing Minimal Base System Packages..."
pacstrap /mnt \
    base \
    linux \
    linux-firmware \
    btrfs-progs \
    zram-generator \
    grub \
    efibootmgr \
    sbctl \
    networkmanager \
    openssh \
    sudo \
    gnome-shell \
    mutter \
    gdm \
    gnome-control-center \
    gnome-keyring \
    gvfs \
    nautilus \
    xdg-desktop-portal-gnome \
    xdg-user-dirs \
    dconf \
    desktop-file-utils \
    gtk-update-icon-cache \
    pipewire \
    pipewire-pulse \
    pipewire-alsa \
    pipewire-jack \
    wireplumber \
    ghostty \
    vim \
    git \
    base-devel \
    curl \
    jq \
    unzip \
    snapper \
    snap-pac \
    grub-btrfs \
    inotify-tools \
    $NVIDIA_PACKAGES

# Generate Fstab
genfstab -U /mnt >> /mnt/etc/fstab

# Copy dotfiles into /mnt (excluding VM build outputs, keeping .git if cloned)
mkdir -p /mnt/root/dotfiles
tar -C "$REPO_ROOT" \
    --exclude='build-output' \
    --exclude='.osbuild-store' \
    -cf - . | tar -C /mnt/root/dotfiles -xf -

# Save choices for setup-chroot.sh
cat <<EOF > /mnt/root/.install_config
HOSTNAME=$(printf '%q' "$HOSTNAME")
USERNAME=$(printf '%q' "$USERNAME")
TIMEZONE=$(printf '%q' "$TIMEZONE")
KEYMAP=$(printf '%q' "$KEYMAP")
LOCALE=$(printf '%q' "$LOCALE")
SETUP_NVIDIA_GRUB=$(printf '%q' "$SETUP_NVIDIA_GRUB")
ENABLE_SSH=$(printf '%q' "$ENABLE_SSH")
ROOT_PASSWORD=$(printf '%q' "${ROOT_PASSWORD:-}")
USER_PASSWORD=$(printf '%q' "${USER_PASSWORD:-}")
EOF
chmod 600 /mnt/root/.install_config

if [ "$AUTO_CHROOT" = "true" ]; then
    echo "--> Entering chroot to run setup-chroot.sh..."
    arch-chroot /mnt /root/dotfiles/os/arch/setup-chroot.sh
    rm -rf /mnt/root/dotfiles
    echo "==================================================="
    echo "   INSTALLATION COMPLETE!"
    echo "   Run 'umount -R /mnt && reboot' to start GNOME."
    echo "==================================================="
else
    echo "==================================================="
    echo "   BASE INSTALLATION COMPLETE!"
    echo ""
    echo "   Next steps:"
    echo "     1. Enter chroot and run the rest of the setup:"
    echo "        arch-chroot /mnt"
    echo "        /root/dotfiles/os/arch/setup-chroot.sh"
    echo "        exit"
    echo "     2. Unmount and reboot:"
    echo "        umount -R /mnt && reboot"
    echo "==================================================="
fi
