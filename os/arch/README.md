# Arch Linux Setup

Automated Arch Linux + Btrfs (Snapper) + GRUB + GNOME installation scripts and local QEMU test runner.

## Files

- `setup.sh` — **Stage 1 (Live ISO):** Interactive disk partitioning (`512M` EFI + Btrfs flat layout: `@`, `@home`, `@snapshots`, `@log`, `@cache`), NVIDIA open driver prompt (`nvidia-open`, default No), minimal `pacstrap`, `genfstab`, and copies dotfiles into `/mnt/root/dotfiles`.
- `setup-chroot.sh` — **Stage 2 (Chroot):** Locale/timezone/keymap (`en_US.UTF-8` UI + `sv_SE.UTF-8` formats, `sv-latin1` / `se`), `NetworkManager`, `systemd-timesyncd` & `gdm`, passwords, GRUB (`--modules="tpm" --disable-shim-lock`), `snapper-rollback` from AUR, `configure-gnome.sh`, Snapper root configuration (`@snapshots`), and moves the repo to `~/.dotfiles`.
- `configure-gnome.sh` — Installs `dash-to-dock`, `hidetopbar`, and `tiling-assistant` from `extensions.gnome.org`, applies `dconf` settings & wallpapers, configures Swedish X11/GNOME layout, and seeds user dotfiles.
- `setup-secure-boot.sh` — Post-boot Secure Boot setup using `sbctl` and GRUB.
- `Makefile` & `Containerfile.runner` — Post-boot package target (`install-things`) and QEMU/KVM test targets (`localrun-iso`, `localrun`, `localrun-view`).

---

## Real Hardware Install

1. **Boot the Arch live ISO** and configure keyboard/networking if needed:
   ```bash
   loadkeys sv-latin1
   ```

2. **Get the repository** (clone or mount from USB):
   ```bash
   pacman -Sy --noconfirm git
   git clone https://github.com/elliot-gustafsson/dotfiles.git /root/dotfiles
   ```

3. **Stage 1 — Disk & base install:**
   ```bash
   /root/dotfiles/os/arch/setup.sh
   ```
   Prompts:
   - Username (default: `elliot`)
   - Hostname (default: `elliot`)
   - Target disk (e.g. `/dev/nvme0n1`) and `YES` confirmation
   - NVIDIA open drivers (`nvidia-open`, `[y/N]`, default: `N`)

4. **Stage 2 — Chroot setup:**
   ```bash
   arch-chroot /mnt /root/dotfiles/os/arch/setup-chroot.sh
   ```
   Prompts:
   - `root` password
   - User password

5. **Unmount and reboot:**
   ```bash
   umount -R /mnt && reboot
   ```

6. **Post-boot packages & tools:**
   Once logged into GNOME (or TTY):
   ```bash
   make -C ~/.dotfiles/os/arch install-things
   ```
   *(You can also install Zed, Go, etc. from `~/.dotfiles/Makefile`, e.g. `make -C ~/.dotfiles install-zed`.)*

7. **Optional — Switch `~/.dotfiles` remote from HTTPS to SSH:**
   ```bash
   make -C ~/.dotfiles generate-ssh-key
   # Add the printed ~/.ssh/id_ed25519.pub to GitHub, then:
   git -C ~/.dotfiles remote set-url origin git@github.com:elliot-gustafsson/dotfiles.git
   ```

8. **Optional — Secure Boot:**
   1. Check the current Secure Boot state in Arch:
      ```bash
      sudo sbctl status
      ```
      - Look for **`Setup Mode: Enabled`**.
      - *(Note: `Installed: ✗ sbctl is not installed` before running the script simply means `sbctl` keys haven't been created yet via `sbctl create-keys`, not that the `sbctl` package is missing.)*
   2. If **`Setup Mode: Disabled`** (e.g. `builtin-PK` / vendor keys are still loaded), reboot into BIOS → **Boot → Secure Boot**: switch Secure Boot Mode from `Standard`/`Default` to **`Custom`**, then open **Key Management → Clear Secure Boot Keys**. Boot back into Arch and confirm `sudo sbctl status` now shows **`Setup Mode: Enabled`**.
   3. Run:
      ```bash
      make -C ~/.dotfiles/os/arch setup-secure-boot
      ```
   4. Reboot into BIOS, set **OS Type** to **`Windows UEFI mode`** (to enable Secure Boot), boot Arch, and verify `sudo sbctl status` shows **`Installed: ✓`**, **`Setup Mode: ✓ Disabled`**, and **`Secure Boot: ✓ Enabled`**.

---

## Testing in QEMU (`Makefile`)

1. **Boot the Arch live ISO (first terminal):**
   ```bash
   cd os/arch
   make localrun-iso
   ```

2. **Open the VM display (second terminal):**
   ```bash
   cd os/arch
   make localrun-view
   ```

3. **Mount the local repo inside the live ISO and run the install:**
   ```bash
   loadkeys sv-latin1
   mkdir -p /root/dotfiles && mount -t 9p -o trans=virtio dotfiles /root/dotfiles
   /root/dotfiles/os/arch/setup.sh
   ```
   *(Target disk in QEMU is `/dev/vda`.)*
   ```bash
   arch-chroot /mnt /root/dotfiles/os/arch/setup-chroot.sh
   umount -R /mnt && poweroff
   ```

4. **Boot the installed VM (non-destructive `-snapshot`):**
   ```bash
   # Terminal 1
   make localrun

   # Terminal 2
   make localrun-view
   ```
   To wipe `disk.qcow2` and NVRAM for a fresh install test (keeps the downloaded ISO):
   ```bash
   make reset-disk
   ```

---

## Snapper Rollback Reference

- **Standard rollback (bootable system):**
  ```bash
  sudo snapper -c root list
  sudo snapper-rollback <ID>
  sudo reboot
  ```
- **Emergency rollback (system won't boot):**
  1. In GRUB, select **Btrfs Snapshots** and boot a working snapshot (Read-Only).
  2. Verify the system works, then run:
     ```bash
     sudo snapper-rollback <ID>
     sudo reboot
     ```
- `/home` is on its own `@home` subvolume and is excluded from root rollbacks.
