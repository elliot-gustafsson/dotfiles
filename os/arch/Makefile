RUNNER_IMAGE ?= arch-localrun
ARCH_ISO_URL ?= https://geo.mirror.pkgbuild.com/iso/latest/archlinux-x86_64.iso
DISK_SIZE ?= 32G
VM_RAM ?= 4G
VM_CPUS ?= 2

BUILD_DIR := build-output
ISO_FILE := $(BUILD_DIR)/archlinux-x86_64.iso
DISK_FILE := $(BUILD_DIR)/disk.qcow2
OVMF_VARS_FILE := $(BUILD_DIR)/OVMF_VARS.fd
REPO_ROOT := $(abspath $(CURDIR)/../..)

.PHONY: build-runner fetch-iso init-disk localrun-iso localrun localrun-view reset-disk install-things install-steam install-discord configure-gnome setup-secure-boot

install-things:
	sudo pacman -Syu --needed --noconfirm \
		gnome-calculator \
		gnome-calendar \
		loupe \
		gnome-disk-utility \
		baobab \
		gnome-system-monitor \
		extension-manager \
		virt-viewer \
		firefox \
		ffmpeg \
		ttf-hack-nerd \
		flatpak \
		base-devel \
		clang \
		lld \
		llvm \
		vim \
		neovim \
		git \
		ripgrep \
		fzf \
		jq \
		wget \
		curl \
		nmap \
		htop \
		ncdu \
		bind \
		whois \
		nvtop \
		less \
		man-db \
		man-pages \
		texinfo \
		bash-completion \
		podman \
		podman-docker \
		unzip \
		wl-clipboard \
		xclip \
		pciutils \
		usbutils \
		lsof \
		rsync \
		fastfetch \
		fd \
		7zip \
		zstd \
		ghostty
	fc-cache -fv
	flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo

install-steam:
	sudo pacman -S --needed --noconfirm flatpak
	flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
	flatpak install -y flathub com.valvesoftware.Steam

install-discord:
	sudo pacman -S --needed --noconfirm flatpak jq
	flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
	flatpak install -y flathub com.discordapp.Discord
	mkdir -p $(HOME)/.var/app/com.discordapp.Discord/config/discord
	@CFG="$(HOME)/.var/app/com.discordapp.Discord/config/discord/settings.json"; \
	if [ -f "$$CFG" ]; then \
		jq '. + {"SKIP_HOST_UPDATE": true}' "$$CFG" > "$$CFG.tmp" && mv "$$CFG.tmp" "$$CFG"; \
	else \
		printf '{\n  "SKIP_HOST_UPDATE": true\n}\n' > "$$CFG"; \
	fi

configure-gnome:
	sudo TARGET_USER="$(USER)" bash ./configure-gnome.sh

setup-secure-boot:
	sudo bash ./setup-secure-boot.sh

build-runner:
	podman build -t $(RUNNER_IMAGE) -f Containerfile.runner .

fetch-iso:
	mkdir -p $(BUILD_DIR)
	@if [ ! -f "$(ISO_FILE)" ]; then \
		echo "Downloading Arch Linux ISO from $(ARCH_ISO_URL)..."; \
		curl -fL -C - -o "$(ISO_FILE).part" "$(ARCH_ISO_URL)" && \
		mv "$(ISO_FILE).part" "$(ISO_FILE)"; \
	else \
		echo "Using existing ISO at $(ISO_FILE)"; \
	fi

init-disk: build-runner
	mkdir -p $(BUILD_DIR)
	@if [ ! -f "$(DISK_FILE)" ]; then \
		podman run --rm -v "$(CURDIR)/$(BUILD_DIR):/data" $(RUNNER_IMAGE) \
			qemu-img create -f qcow2 /data/disk.qcow2 $(DISK_SIZE); \
	fi
	@if [ ! -f "$(OVMF_VARS_FILE)" ]; then \
		podman run --rm -v "$(CURDIR)/$(BUILD_DIR):/data" $(RUNNER_IMAGE) \
			cp /usr/share/ovmf/OVMF_VARS.fd /data/OVMF_VARS.fd; \
	fi

localrun-iso: build-runner fetch-iso init-disk
	@echo "=================================================================="
	@echo "Booting Arch live ISO (UEFI)."
	@echo "Open display: make localrun-view"
	@echo ""
	@echo "Once at the root prompt, mount the local repo and run setup.sh:"
	@echo "  mkdir -p /root/dotfiles && mount -t 9p -o trans=virtio dotfiles /root/dotfiles"
	@echo "  /root/dotfiles/os/arch/setup.sh"
	@echo "Then chroot and finish setup before rebooting:"
	@echo "  arch-chroot /mnt /root/dotfiles/os/arch/setup-chroot.sh"
	@echo "  umount -R /mnt && reboot"
	@echo "=================================================================="
	podman run --rm -it \
		--device /dev/kvm \
		--network host \
		--privileged \
		--security-opt label=disable \
		--name arch-localrun-iso \
		-v "$(CURDIR)/$(BUILD_DIR):/data" \
		-v "$(REPO_ROOT):/repo:ro" \
		$(RUNNER_IMAGE) \
		qemu-system-x86_64 \
			-m $(VM_RAM) \
			-smp $(VM_CPUS) \
			-cpu host \
			-enable-kvm \
			-drive if=pflash,format=raw,readonly=on,file=/usr/share/ovmf/OVMF_CODE.fd \
			-drive if=pflash,format=raw,file=/data/OVMF_VARS.fd \
			-drive if=none,id=hd0,file=/data/disk.qcow2,format=qcow2 \
			-device virtio-blk-pci,drive=hd0,bootindex=2 \
			-drive if=none,id=cd0,file=/data/archlinux-x86_64.iso,format=raw,readonly=on \
			-device ide-cd,drive=cd0,bootindex=1 \
			-virtfs local,path=/repo,mount_tag=dotfiles,security_model=none,readonly=on \
			-netdev user,id=net0,hostfwd=tcp::2222-:22 \
			-device virtio-net-pci,netdev=net0 \
			-device virtio-vga \
			-spice port=5900,addr=0.0.0.0,disable-ticketing=on \
			-serial mon:stdio

localrun: build-runner init-disk
	podman run --rm -it \
		--device /dev/kvm \
		--network host \
		--privileged \
		--security-opt label=disable \
		--name arch-localrun \
		-v "$(CURDIR)/$(BUILD_DIR):/data" \
		-v "$(REPO_ROOT):/repo:ro" \
		$(RUNNER_IMAGE) \
		qemu-system-x86_64 \
			-m $(VM_RAM) \
			-smp $(VM_CPUS) \
			-cpu host \
			-enable-kvm \
			-snapshot \
			-drive if=pflash,format=raw,readonly=on,file=/usr/share/ovmf/OVMF_CODE.fd \
			-drive if=pflash,format=raw,file=/data/OVMF_VARS.fd \
			-drive file=/data/disk.qcow2,format=qcow2,if=virtio \
			-virtfs local,path=/repo,mount_tag=dotfiles,security_model=none,readonly=on \
			-netdev user,id=net0,hostfwd=tcp::2222-:22 \
			-device virtio-net-pci,netdev=net0 \
			-device virtio-vga \
			-spice port=5900,addr=0.0.0.0,disable-ticketing=on \
			-serial mon:stdio

localrun-view:
	remote-viewer spice://127.0.0.1:5900

reset-disk:
	rm -f $(DISK_FILE) $(OVMF_VARS_FILE)
	@echo "Removed $(DISK_FILE) and $(OVMF_VARS_FILE). ISO kept at $(ISO_FILE)."
