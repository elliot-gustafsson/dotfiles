set-settings: set-bashrc set-inputrc set-git-config set-ghostty-settings set-codium-settings set-zed-settings set-phpantom-settings

sync-settings: sync-bashrc sync-inputrc sync-git-config sync-ghostty-settings sync-zed-settings sync-phpantom-settings

set-bashrc:
	cp home/.bashrc $(HOME)/.bashrc

sync-bashrc:
	cp $(HOME)/.bashrc home/.bashrc

set-inputrc:
	cp home/.inputrc $(HOME)/.inputrc

sync-inputrc:
	cp $(HOME)/.inputrc home/.inputrc

set-git-config:
	cp home/.gitconfig $(HOME)/.gitconfig
	cp home/.gitignore $(HOME)/.gitignore

sync-git-config:
	cp $(HOME)/.gitconfig home/.gitconfig
	cp $(HOME)/.gitignore home/.gitignore

set-ghostty-settings:
	cp home/.config/ghostty/config $(HOME)/.config/ghostty/config

sync-ghostty-settings:
	cp $(HOME)/.config/ghostty/config home/.config/ghostty/config

set-codium-settings:
	cp home/.config/VSCodium/User/keybindings.json $(HOME)/.config/VSCodium/User/keybindings.json
	cp home/.config/VSCodium/User/settings.json $(HOME)/.config/VSCodium/User/settings.json

sync-codium-settings:
	cp $(HOME)/.config/VSCodium/User/keybindings.json home/.config/VSCodium/User/keybindings.json
	cp $(HOME)/.config/VSCodium/User/settings.json home/.config/VSCodium/User/settings.json

save-codium-extensions:
	codium --list-extensions > extra/codium/extensions.txt

install-codium-extensions:
	cat extra/codium/extensions.txt | xargs -n 1 codium --install-extension

set-zed-settings:
	cp home/.config/zed/settings.json $(HOME)/.config/zed/settings.json
	cp home/.config/zed/keymap.json $(HOME)/.config/zed/keymap.json
	cp home/.config/zed/debug.json $(HOME)/.config/zed/debug.json
	cp -r home/.config/zed/snippets/* $(HOME)/.config/zed/snippets

sync-zed-settings:
	cp $(HOME)/.config/zed/settings.json home/.config/zed/settings.json
	cp $(HOME)/.config/zed/keymap.json home/.config/zed/keymap.json
	cp $(HOME)/.config/zed/debug.json home/.config/zed/debug.json
	cp -r $(HOME)/.config/zed/snippets/* home/.config/zed/snippets

set-phpantom-settings:
	mkdir -p $(HOME)/.config/mago
	mkdir -p $(HOME)/.config/phpantom_lsp
	cp home/.config/mago/mago.toml $(HOME)/.config/mago/mago.toml
	cp home/.config/phpantom_lsp/.phpantom.toml $(HOME)/.config/phpantom_lsp/.phpantom.toml

sync-phpantom-settings:
	cp $(HOME)/.config/mago/mago.toml home/.config/mago/mago.toml
	cp $(HOME)/.config/phpantom_lsp/.phpantom.toml home/.config/phpantom_lsp/.phpantom.toml

### install things ###

generate-ssh-key:
	@if [ -f "$(HOME)/.ssh/id_ed25519" ]; then \
		echo "SSH key already exists at $(HOME)/.ssh/id_ed25519"; \
	else \
		mkdir -p $(HOME)/.ssh && \
		ssh-keygen -t ed25519 -N "" -C "elliot@$$(cat /etc/hostname 2>/dev/null || echo elliot)" -f $(HOME)/.ssh/id_ed25519 && \
		chmod 700 $(HOME)/.ssh && \
		chmod 600 $(HOME)/.ssh/id_ed25519 && \
		chmod 644 $(HOME)/.ssh/id_ed25519.pub && \
		echo "Generated SSH key at $(HOME)/.ssh/id_ed25519:"; \
		cat $(HOME)/.ssh/id_ed25519.pub; \
	fi

NERD_FONTS_VERSION=v3.5.1
install-hack-nerd-font:
	rm -rf /tmp/Hack.tar.xz $(HOME)/.local/share/fonts/hack-nerd-font
	wget -O /tmp/Hack.tar.xz https://github.com/ryanoasis/nerd-fonts/releases/download/$(NERD_FONTS_VERSION)/Hack.tar.xz
	mkdir -p $(HOME)/.local/share/fonts/hack-nerd-font
	tar -C $(HOME)/.local/share/fonts/hack-nerd-font -xf /tmp/Hack.tar.xz
	fc-cache -f $(HOME)/.local/share/fonts
	rm -f /tmp/Hack.tar.xz

KUBECTL_VERSION=v1.36.5
install-kubectl:
	mkdir -p $(HOME)/.local/bin
	wget -O $(HOME)/.local/bin/kubectl https://dl.k8s.io/release/$(KUBECTL_VERSION)/bin/linux/amd64/kubectl
	chmod 755 $(HOME)/.local/bin/kubectl

K9S_VERSION=v0.60.0
install-k9s:
	rm -rf /tmp/k9s.tar.gz /tmp/k9s
	wget -O /tmp/k9s.tar.gz https://github.com/derailed/k9s/releases/download/$(K9S_VERSION)/k9s_Linux_amd64.tar.gz
	mkdir -p $(HOME)/.local/bin /tmp/k9s
	tar -C /tmp/k9s -xzf /tmp/k9s.tar.gz
	mv /tmp/k9s/k9s $(HOME)/.local/bin/k9s
	chmod 755 $(HOME)/.local/bin/k9s
	rm -rf /tmp/k9s /tmp/k9s.tar.gz

VIRTCTL_VERSION=v1.6.6
install-virtctl:
	mkdir -p $(HOME)/.local/bin
	wget -O $(HOME)/.local/bin/virtctl https://github.com/kubevirt/kubevirt/releases/download/$(VIRTCTL_VERSION)/virtctl-$(VIRTCTL_VERSION)-linux-amd64
	chmod 755 $(HOME)/.local/bin/virtctl

GO_VERSION=go1.27.4
install-go:
	rm -rf /tmp/go.tar.gz $(HOME)/.local/go
	wget -O /tmp/go.tar.gz https://go.dev/dl/$(GO_VERSION).linux-amd64.tar.gz
	mkdir -p $(HOME)/.local/bin
	tar -C $(HOME)/.local -xzf /tmp/go.tar.gz
	ln -sf $(HOME)/.local/go/bin/go $(HOME)/.local/bin/go
	ln -sf $(HOME)/.local/go/bin/gofmt $(HOME)/.local/bin/gofmt
	rm -f /tmp/go.tar.gz

JSONNET_VERSION=0.22.0
install-jsonnet:
	rm -rf /tmp/go-jsonnet /tmp/go-jsonnet.tar.gz
	wget -O /tmp/go-jsonnet.tar.gz https://github.com/google/go-jsonnet/releases/download/v$(JSONNET_VERSION)/go-jsonnet_$(JSONNET_VERSION)_linux_amd64.tar.gz
	mkdir /tmp/go-jsonnet
	tar -C /tmp/go-jsonnet -xzf /tmp/go-jsonnet.tar.gz
	chmod 755 /tmp/go-jsonnet/jsonnet*
	mv /tmp/go-jsonnet/jsonnet* ~/.local/bin/
	rm -rf /tmp/go-jsonnet /tmp/go-jsonnet.tar.gz

install-jsonnet-language-server:
	go install github.com/grafana/jsonnet-language-server@latest

NVIM_VERSION=v0.12.6
install-nvim:
	rm -rf /tmp/nvim.tar.gz $(HOME)/.local/nvim
	wget -O /tmp/nvim.tar.gz https://github.com/neovim/neovim/releases/download/$(NVIM_VERSION)/nvim-linux-x86_64.tar.gz
	mkdir -p $(HOME)/.local/bin $(HOME)/.local/nvim
	tar -C $(HOME)/.local/nvim --strip-components=1 -xzf /tmp/nvim.tar.gz
	ln -sf $(HOME)/.local/nvim/bin/nvim $(HOME)/.local/bin/nvim
	rm -f /tmp/nvim.tar.gz

ZIG_VERSION=0.17.0
install-zig:
	rm -rf /tmp/zig.tar.xz $(HOME)/.local/zig
	wget -O /tmp/zig.tar.xz https://ziglang.org/download/$(ZIG_VERSION)/zig-x86_64-linux-$(ZIG_VERSION).tar.xz
	mkdir -p $(HOME)/.local/bin
	tar -C $(HOME)/.local -xf /tmp/zig.tar.xz
	mv $(HOME)/.local/zig-x86_64-linux-$(ZIG_VERSION) $(HOME)/.local/zig
	ln -sf $(HOME)/.local/zig/zig $(HOME)/.local/bin/zig
	rm -f /tmp/zig.tar.xz

RUST_VERSION=1.100.0
install-rust:
	curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --no-modify-path --default-toolchain $(RUST_VERSION)

SOPS_VERSION=v3.13.3
install-sops:
	mkdir -p $(HOME)/.local/bin
	wget -O $(HOME)/.local/bin/sops https://github.com/getsops/sops/releases/download/$(SOPS_VERSION)/sops-$(SOPS_VERSION).linux.amd64
	chmod 755 $(HOME)/.local/bin/sops

YQ_VERSION=v4.54.1
install-yq:
	mkdir -p $(HOME)/.local/bin
	wget -O $(HOME)/.local/bin/yq https://github.com/mikefarah/yq/releases/download/$(YQ_VERSION)/yq_linux_amd64
	chmod 755 $(HOME)/.local/bin/yq

PHPANTOM_VERSION=0.10.0
install-phpantom:
	mkdir -p $(HOME)/.local/bin
	wget -O /tmp/phpantom.tar.gz https://github.com/PHPantom-dev/phpantom_lsp/releases/download/$(PHPANTOM_VERSION)/phpantom_lsp-x86_64-unknown-linux-gnu.tar.gz
	tar -C $(HOME)/.local/bin -xzf /tmp/phpantom.tar.gz
	chmod 755 $(HOME)/.local/bin/phpantom_lsp
	rm /tmp/phpantom.tar.gz

FLUX_VERSION=v2.9.6
install-flux:
	rm -rf /tmp/flux.tar.gz /tmp/flux
	wget -O /tmp/flux.tar.gz https://github.com/fluxcd/flux2/releases/download/$(FLUX_VERSION)/flux_$(patsubst v%,%,$(FLUX_VERSION))_linux_amd64.tar.gz
	mkdir -p $(HOME)/.local/bin /tmp/flux
	tar -C /tmp/flux -xzf /tmp/flux.tar.gz
	mv /tmp/flux/flux $(HOME)/.local/bin/flux
	chmod 755 $(HOME)/.local/bin/flux
	rm -rf /tmp/flux /tmp/flux.tar.gz

define CODIUM_DESKTOP
[Desktop Entry]
Name=VSCodium
Comment=Code Editing. Redefined.
GenericName=Text Editor
Exec=$(HOME)/.local/bin/codium %F
Icon=codium
Type=Application
StartupNotify=true
StartupWMClass=codium
Categories=TextEditor;Development;IDE;
MimeType=text/plain;inode/directory;
endef
export CODIUM_DESKTOP

CODIUM_VERSION=1.126.04524
install-codium:
	rm -rf /tmp/codium.tar.gz $(HOME)/.local/share/vscodium
	wget -O /tmp/codium.tar.gz https://github.com/VSCodium/vscodium/releases/download/$(CODIUM_VERSION)/VSCodium-linux-x64-$(CODIUM_VERSION).tar.gz
	mkdir -p $(HOME)/.local/bin $(HOME)/.local/share/vscodium $(HOME)/.local/share/applications $(HOME)/.local/share/icons/hicolor/512x512/apps
	tar -C $(HOME)/.local/share/vscodium -xzf /tmp/codium.tar.gz
	@if command -v aa-enabled >/dev/null 2>&1 && aa-enabled -q; then \
		echo "AppArmor active: Setting SUID permissions on chrome-sandbox..."; \
		sudo chown root:root $(HOME)/.local/share/vscodium/chrome-sandbox && \
		sudo chmod 4755 $(HOME)/.local/share/vscodium/chrome-sandbox; \
	fi
	ln -sf $(HOME)/.local/share/vscodium/bin/codium $(HOME)/.local/bin/codium
	ln -sf $(HOME)/.local/share/vscodium/bin/codium $(HOME)/.local/bin/code
	ln -sf $(HOME)/.local/share/vscodium/resources/app/resources/linux/code.png $(HOME)/.local/share/icons/hicolor/512x512/apps/codium.png
	echo "$$CODIUM_DESKTOP" > $(HOME)/.local/share/applications/codium.desktop
	update-desktop-database $(HOME)/.local/share/applications 2>/dev/null || true
	gtk4-update-icon-cache -f -t -q $(HOME)/.local/share/icons/hicolor 2>/dev/null || true
	rm -f /tmp/codium.tar.gz
	@echo "VSCodium $(CODIUM_VERSION) installed successfully."

install-mc:
	mkdir -p $(HOME)/.local/bin
	wget -O $(HOME)/.local/bin/mc https://dl.min.io/aistor/mc/release/linux-amd64/mc
	chmod 755 $(HOME)/.local/bin/mc

ZED_VERSION=v1.30.2
install-zed:
	rm -rf /tmp/zed.tar.gz $(HOME)/.local/zed.app
	wget -O /tmp/zed.tar.gz https://github.com/zed-industries/zed/releases/download/$(ZED_VERSION)/zed-linux-x86_64.tar.gz
	mkdir -p $(HOME)/.local/bin $(HOME)/.local/share/applications $(HOME)/.local/share/icons/hicolor/512x512/apps
	tar -C $(HOME)/.local -xzf /tmp/zed.tar.gz
	ln -sf $(HOME)/.local/zed.app/bin/zed $(HOME)/.local/bin/zed
	ln -sf $(HOME)/.local/zed.app/share/icons/hicolor/512x512/apps/zed.png $(HOME)/.local/share/icons/hicolor/512x512/apps/zed.png
	sed -e 's|^Exec=[^ ]*|Exec=$(HOME)/.local/bin/zed|' \
	    -e 's|^TryExec=.*|TryExec=$(HOME)/.local/bin/zed|' \
	    $(HOME)/.local/zed.app/share/applications/dev.zed.Zed.desktop > $(HOME)/.local/share/applications/dev.zed.Zed.desktop
	update-desktop-database $(HOME)/.local/share/applications 2>/dev/null || true
	gtk4-update-icon-cache -f -t -q $(HOME)/.local/share/icons/hicolor 2>/dev/null || true
	rm -f /tmp/zed.tar.gz
	@echo "Zed $(ZED_VERSION) installed successfully."

ETCDCTL_VERSION=v3.7.3
install-etcdctl:
	rm -rf /tmp/etcd.tar.gz /tmp/etcd
	wget -O /tmp/etcd.tar.gz https://github.com/etcd-io/etcd/releases/download/$(ETCDCTL_VERSION)/etcd-$(ETCDCTL_VERSION)-linux-amd64.tar.gz
	mkdir -p $(HOME)/.local/bin /tmp/etcd
	tar -C /tmp/etcd --strip-components=1 -xzf /tmp/etcd.tar.gz
	mv /tmp/etcd/etcdctl $(HOME)/.local/bin/etcdctl
	chmod 755 $(HOME)/.local/bin/etcdctl
	rm -rf /tmp/etcd /tmp/etcd.tar.gz

GH_VERSION=2.106.1
install-gh:
	rm -rf /tmp/gh.tar.gz /tmp/gh
	wget -O /tmp/gh.tar.gz https://github.com/cli/cli/releases/download/v$(GH_VERSION)/gh_$(GH_VERSION)_linux_amd64.tar.gz
	mkdir -p $(HOME)/.local/bin /tmp/gh
	tar -C /tmp/gh --strip-components=1 -xzf /tmp/gh.tar.gz
	mv /tmp/gh/bin/gh $(HOME)/.local/bin/gh
	chmod 755 $(HOME)/.local/bin/gh
	rm -rf /tmp/gh /tmp/gh.tar.gz
