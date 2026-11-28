#!/bin/bash
set -euo pipefail

if [ "$EUID" -ne 0 ]; then
  echo "Please run as root (e.g. sudo $0)"
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
RESOURCES_DIR="${SCRIPT_DIR}/resources"
BG_SRC="${REPO_ROOT}/pictures"

pacman -S --needed --noconfirm \
  curl \
  jq \
  unzip \
  dconf \
  desktop-file-utils \
  gtk-update-icon-cache \
  xdg-user-dirs

fetch_url() {
  local url="$1"
  local out="${2:-}"
  local args=(-fsSL --connect-timeout 10 --max-time 60 --retry 2 --retry-delay 2)

  if [ -n "$out" ]; then
    curl -4 "${args[@]}" -o "$out" "$url" || curl "${args[@]}" -o "$out" "$url"
  else
    curl -4 "${args[@]}" "$url" || curl "${args[@]}" "$url"
  fi
}

# 1. Install GNOME extensions system-wide from extensions.gnome.org
GNOME_VER="$(gnome-shell --version | awk '{print $3}' | cut -d. -f1)"
EXTENSIONS=(
  "dash-to-dock@micxgx.gmail.com"
  "hidetopbar@mathieu.bidon.ca"
  "tiling-assistant@leleat-on-github"
)

for UUID in "${EXTENSIONS[@]}"; do
  echo "==> Installing GNOME extension: ${UUID} (GNOME ${GNOME_VER})"
  if ! META_JSON="$(fetch_url "https://extensions.gnome.org/extension-info/?uuid=${UUID}")"; then
    echo "Warning: Failed to fetch metadata for ${UUID}, skipping."
    continue
  fi

  PK="$(printf '%s' "$META_JSON" | jq -r --arg v "$GNOME_VER" '
    .shell_version_map[$v].pk
    // (.shell_version_map | to_entries | max_by(.key | tonumber) | .value.pk)
  ')"

  if [ -z "$PK" ] || [ "$PK" = "null" ]; then
    echo "Warning: Could not resolve extension version for ${UUID}, skipping."
    continue
  fi

  EXT_DIR="/usr/share/gnome-shell/extensions/${UUID}"
  TMP_ZIP="$(mktemp /tmp/gnome-ext-XXXXXX.zip)"
  if ! fetch_url "https://extensions.gnome.org/download-extension/${UUID}.shell-extension.zip?version_tag=${PK}" "$TMP_ZIP"; then
    echo "Warning: Failed to download ${UUID}, skipping."
    rm -f "$TMP_ZIP"
    continue
  fi

  rm -rf "$EXT_DIR"
  mkdir -p "$EXT_DIR"
  unzip -qo "$TMP_ZIP" -d "$EXT_DIR/"
  rm -f "$TMP_ZIP"

  if [ -d "${EXT_DIR}/schemas" ]; then
    glib-compile-schemas "${EXT_DIR}/schemas"
    cp "${EXT_DIR}/schemas/"*.gschema.xml /usr/share/glib-2.0/schemas/ 2>/dev/null || true
  fi
done

chmod -R 755 /usr/share/gnome-shell/extensions/
glib-compile-schemas /usr/share/glib-2.0/schemas/

# 2. Install dconf profile, local.d configs, and mimeapps.list
install -d -m 0755 /etc/dconf/profile /etc/dconf/db/local.d /etc/xdg

if [ ! -f /etc/dconf/profile/user ]; then
  install -m 0644 "${RESOURCES_DIR}/etc/dconf/profile/user" /etc/dconf/profile/user
elif ! grep -q '^system-db:local$' /etc/dconf/profile/user; then
  echo "system-db:local" >> /etc/dconf/profile/user
fi

install -m 0644 "${RESOURCES_DIR}/etc/dconf/db/local.d/00-extensions" /etc/dconf/db/local.d/00-extensions
install -m 0644 "${RESOURCES_DIR}/etc/dconf/db/local.d/01-terminal" /etc/dconf/db/local.d/01-terminal
install -m 0644 "${RESOURCES_DIR}/etc/dconf/db/local.d/02-desktop" /etc/dconf/db/local.d/02-desktop
install -m 0644 "${RESOURCES_DIR}/etc/xdg/mimeapps.list" /etc/xdg/mimeapps.list

# 3. Wallpapers
if [ -d "$BG_SRC" ]; then
  install -d -m 0755 /usr/share/backgrounds
  install -m 0644 "${BG_SRC}/"*.jpg /usr/share/backgrounds/
fi

# 4. X11/GDM Swedish keymap + default editor
install -d -m 0755 /etc/X11/xorg.conf.d
cat <<'EOF' > /etc/X11/xorg.conf.d/00-keyboard.conf
Section "InputClass"
        Identifier "system-keyboard"
        MatchIsKeyboard "on"
        Option "XkbLayout" "se"
EndSection
EOF

cat <<'EOF' > /etc/profile.d/editor.sh
export EDITOR=vim
export VISUAL=vim
EOF

# 5. Seed /etc/skel + apply dotfiles to target user if specified
# Pre-create ~/.local/share/applications so GNOME Shell watches it from first login
install -d -m 0755 \
  /etc/skel/.local/bin \
  /etc/skel/.local/share/applications \
  /etc/skel/.local/share/icons/hicolor/512x512/apps

if [ -d "${REPO_ROOT}/home" ]; then
  cp -a "${REPO_ROOT}/home/." /etc/skel/
fi

if [ -n "${TARGET_USER:-}" ] && id "$TARGET_USER" &>/dev/null; then
  USER_HOME="$(getent passwd "$TARGET_USER" | cut -d: -f6)"
  install -d -m 0755 \
    "${USER_HOME}/.local/bin" \
    "${USER_HOME}/.local/share/applications" \
    "${USER_HOME}/.local/share/icons/hicolor/512x512/apps"
  if [ -d "${REPO_ROOT}/home" ]; then
    cp -a "${REPO_ROOT}/home/." "${USER_HOME}/"
  fi
  chown -R "${TARGET_USER}:${TARGET_USER}" "${USER_HOME}"
fi

# 6. Rebuild caches & dconf database
update-desktop-database /usr/share/applications
gtk4-update-icon-cache -q -t -f /usr/share/icons/hicolor 2>/dev/null || true
touch /etc/dconf/db/local.d
dconf update

echo "==> GNOME configuration complete."
