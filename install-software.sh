#!/usr/bin/env bash
# =============================================================================
# install-software.sh
#
# Reinstall this machine's software on a fresh CachyOS (Arch-based) install.
#
# What it covers:
#   1. pacman explicit packages (248)
#   2. Flatpak applications from Flathub (20)
#   3. Handy AppImage (pinned version + SHA-256)
#   4. Optional local helpers: remove-nvidia, ricoh-reconnect (+ systemd timer)
#
# It is idempotent: re-running it skips already-installed packages/apps and
# re-verifies the AppImage instead of downloading it again.
#
# Usage:
#   ./install-software.sh [options]
#
# Options:
#   -n, --dry-run            Print commands, change nothing
#   -y, --yes                Do not ask for confirmation
#       --skip-pacman        Do not install pacman packages
#       --skip-flatpak       Do not install Flatpak apps
#       --skip-appimage      Do not install the Handy AppImage
#       --with-remove-nvidia Install /usr/local/bin/remove-nvidia
#       --with-ricoh         Install ricoh-reconnect + systemd user timer
#       --force              Allow running on non-CachyOS systems
#   -h, --help               Show this help
#
# Notes:
#   * CachyOS-specific packages (cachyos-*, brave-origin-bin, linux-cachyos*)
#     need the CachyOS repositories. On plain Arch the script aborts unless
#     --force is given.
#   * The pacman list installs whatever versions the configured repos provide.
#   * The Handy AppImage is pinned to 0.10.1 and verified by SHA-256.
# =============================================================================
set -euo pipefail

readonly HANDY_VERSION="0.10.1"
readonly HANDY_FILE="Handy_${HANDY_VERSION}_amd64.AppImage"
readonly HANDY_URL="https://github.com/cjpais/Handy/releases/download/v${HANDY_VERSION}/${HANDY_FILE}"
readonly HANDY_SHA256="f89e267b89983d069a9cbfa74b5e93aa3fa04455702b84fb55a5e6792048395f"
readonly FLATHUB_REPO="https://flathub.org/repo/flathub.flatpakrepo"

# -----------------------------------------------------------------------------
# Package lists (snapshot: 2026-12-02)
# -----------------------------------------------------------------------------
readonly PACMAN_PACKAGES=(
  accountsservice alacritty alsa-firmware alsa-plugins alsa-utils ark awesome-terminal-fonts base
  base-devel bash-completion bind bluedevil bluez bluez-hid2hci bluez-libs bluez-obex bluez-utils
  brave-origin-bin breeze-gtk btop btrfs-assistant btrfs-progs cachy-update
  cachyos-emerald-kde-theme-git cachyos-fish-config cachyos-grub-theme cachyos-hello cachyos-hooks
  cachyos-iridescent-kde cachyos-kde-settings cachyos-kernel-manager cachyos-keyring
  cachyos-micro-settings cachyos-mirrorlist cachyos-nord-kde-theme-git cachyos-packageinstaller
  cachyos-plymouth-bootanimation cachyos-plymouth-theme cachyos-rate-mirrors cachyos-settings
  cachyos-v3-mirrorlist cachyos-v4-mirrorlist cachyos-wallpapers cachyos-zsh-config cantarell-fonts
  char-white chromium chwd cpupower cryptsetup cups cups-filters cups-pdf device-mapper diffutils
  dmidecode dmraid dnsmasq docker dolphin dosfstools duf e2fsprogs edk2-ovmf efibootmgr efitools ethtool
  exfatprogs f2fs-tools fastfetch ffmpegthumbnailer ffmpegthumbs filelight firefox flatpak foomatic-db
  foomatic-db-engine foomatic-db-gutenprint-ppds foomatic-db-nonfree foomatic-db-nonfree-ppds
  foomatic-db-ppds fsarchiver fuse2 fwupd ghostscript git glances grub grub-btrfs-support grub-hook
  gsfonts gst-libav gst-plugin-pipewire gst-plugin-va gst-plugins-bad gst-plugins-ugly gutenprint
  gwenview haruna hdparm hwdetect hwinfo inetutils intel-lpmd intel-media-driver intel-ucode iwd
  jfsutils kate kcalc kde-gtk-config kdeconnect kdegraphics-thumbnailers kdeplasma-addons kdialog
  kinfocenter kio-admin konsole kscreen kwallet-pam kwalletmanager less lib32-mesa lib32-opencl-mesa
  lib32-vulkan-intel libdvdcss libgsf libopenraw libvirt libvirt-dbus linux-cachyos
  linux-cachyos-headers linux-cachyos-lts linux-cachyos-lts-headers linux-firmware localsend logrotate
  lsb-release lsscsi lvm2 ly man-db man-pages mdadm meld mesa-utils micro mkinitcpio modemmanager mtools
  nano nano-syntax-highlighting ncdu neovim netctl networkmanager networkmanager-openvpn nfs-utils
  nilfs-utils noto-fonts noto-fonts-cjk noto-fonts-emoji nss-mdns opencl-mesa opencode openssh os-prober
  pacman-contrib partitionmanager pavucontrol perl phonon-qt6-vlc pipewire-alsa pipewire-pulse pkgfile
  plasma-browser-integration plasma-desktop plasma-firewall plasma-login-manager plasma-nm plasma-pa
  plasma-systemmonitor plasma-thunderbolt plocate plymouth plymouth-kcm poppler-glib postgresql
  power-profiles-daemon powerdevil pv python python-defusedxml python-packaging python313 qemu-desktop
  realtime-privileges rebuild-detector reflector ripgrep rofi rsync rtorrent s-nail sg3_utils shelly
  shelly-flatpak-backend smartmontools snapper sof-firmware spectacle sqlite-analyzer sudo swtpm
  syncthing sysfsutils system-config-printer tesseract-data-eng texinfo tmux tree ttf-bitstream-vera
  ttf-dejavu ttf-liberation ttf-meslo-nerd ttf-opensans ufw ufw-extras unrar unzip usb_modeswitch
  usbutils vim virt-install virt-manager vlc-plugins-all vpl-gpu-rt vulkan-intel wget which wireplumber
  wpa_supplicant wtype xdg-user-dirs xfsprogs xl2tpd xsettingsd zoxide
)

readonly FLATPAK_APPS=(
  com.github.tchx84.Flatseal
  com.github.zocker_160.SyncThingy
  com.ktechpit.whatsie
  com.obsproject.Studio
  com.pikatorrent.PikaTorrent
  com.protonvpn.www
  dev.zed.Zed
  io.github.amit9838.mousam
  io.github.cosmic_utils.camera
  io.github.ellie_commons.sequeler
  io.github.xiaoyifang.goldendict_ng
  md.obsidian.Obsidian
  me.fouquet.Stencil
  org.gimp.GIMP
  org.gnome.clocks
  org.gottcode.Kapow
  org.kde.okular
  org.mozilla.thunderbird
  org.onlyoffice.desktopeditors
  org.pgadmin.pgadmin4
)

# -----------------------------------------------------------------------------
# Options
# -----------------------------------------------------------------------------
DRY_RUN=0
ASSUME_YES=0
FORCE=0
DO_PACMAN=1
DO_FLATPAK=1
DO_APPIMAGE=1
DO_REMOVE_NVIDIA=0
DO_RICOH=0

usage() {
  awk 'NR == 1 { next } /^#/ { sub(/^# ?/, ""); print; next } { exit }' "$0"
}

log()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m!!\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31mxx\033[0m %s\n' "$*" >&2; exit 1; }

run() {
  if (( DRY_RUN )); then
    printf '[dry-run]'
    printf ' %q' "$@"
    printf '\n'
  else
    "$@"
  fi
}

write_file() { # write_file <path> [mode]  (content on stdin)
  local path="$1" mode="${2:-0644}"
  if (( DRY_RUN )); then
    printf '[dry-run] write %s (mode %s)\n' "$path" "$mode"
    cat >/dev/null
  else
    mkdir -p "$(dirname "$path")"
    cat > "$path"
    chmod "$mode" "$path"
  fi
}

while (( $# )); do
  case "$1" in
    -n|--dry-run)          DRY_RUN=1 ;;
    -y|--yes)              ASSUME_YES=1 ;;
    --skip-pacman)         DO_PACMAN=0 ;;
    --skip-flatpak)        DO_FLATPAK=0 ;;
    --skip-appimage)       DO_APPIMAGE=0 ;;
    --with-remove-nvidia)  DO_REMOVE_NVIDIA=1 ;;
    --with-ricoh)          DO_RICOH=1 ;;
    --force)               FORCE=1 ;;
    -h|--help)             usage; exit 0 ;;
    *)                     die "Unknown option: $1 (try --help)" ;;
  esac
  shift
done

# -----------------------------------------------------------------------------
# Pre-flight checks
# -----------------------------------------------------------------------------
command -v pacman >/dev/null 2>&1 || die "pacman not found: this script targets Arch-based systems."

if ! grep -qi '^ID=cachyos' /etc/os-release 2>/dev/null; then
  if (( FORCE )); then
    warn "This does not look like CachyOS; continuing because --force was given."
  else
    die "This package list includes CachyOS packages. Re-run with --force on plain Arch, or trim the list."
  fi
fi

SUDO=()
if (( EUID != 0 )); then
  command -v sudo >/dev/null 2>&1 || die "sudo not found; run this script as root."
  SUDO=(sudo)
fi

if (( ! ASSUME_YES && ! DRY_RUN )); then
  cat <<EOF
About to install:
  - ${#PACMAN_PACKAGES[@]} pacman packages
  - ${#FLATPAK_APPS[@]} Flatpak apps
  - Handy ${HANDY_VERSION} AppImage
  - remove-nvidia: $([[ $DO_REMOVE_NVIDIA -eq 1 ]] && echo yes || echo no)
  - ricoh-reconnect: $([[ $DO_RICOH -eq 1 ]] && echo yes || echo no)

This needs sudo for pacman/Flatpak and will upgrade the system (-Syu).
EOF
  read -rp "Proceed? [y/N] " reply
  [[ "$reply" =~ ^[Yy]$ ]] || { echo "Aborted."; exit 1; }
fi

# -----------------------------------------------------------------------------
# 1. pacman packages
# -----------------------------------------------------------------------------
if (( DO_PACMAN )); then
  log "Installing ${#PACMAN_PACKAGES[@]} pacman packages (system upgrade + --needed)..."
  run "${SUDO[@]}" pacman -Syu --needed --noconfirm "${PACMAN_PACKAGES[@]}"
else
  log "Skipping pacman packages (--skip-pacman)."
fi

# -----------------------------------------------------------------------------
# 2. Flatpak applications
# -----------------------------------------------------------------------------
if (( DO_FLATPAK )); then
  if ! command -v flatpak >/dev/null 2>&1; then
    (( DRY_RUN )) || die "flatpak is not installed. Install it (pacman -S flatpak) or drop --skip-pacman."
    warn "flatpak not found; dry-run continues anyway."
  fi
  log "Adding Flathub (if needed) and installing ${#FLATPAK_APPS[@]} Flatpak apps..."
  run "${SUDO[@]}" flatpak remote-add --system --if-not-exists flathub "$FLATHUB_REPO"
  run "${SUDO[@]}" flatpak install --system --noninteractive -y flathub "${FLATPAK_APPS[@]}"
else
  log "Skipping Flatpak apps (--skip-flatpak)."
fi

# -----------------------------------------------------------------------------
# 3. Handy AppImage
# -----------------------------------------------------------------------------
if (( DO_APPIMAGE )); then
  log "Installing Handy ${HANDY_VERSION} AppImage..."
  bin_dir="$HOME/.local/bin"
  app_dir="$HOME/.local/share/applications"
  icon_dir="$HOME/.local/share/icons/hicolor/256x256/apps"
  dest="$bin_dir/$HANDY_FILE"

  if (( DRY_RUN )); then
    printf '[dry-run] mkdir -p %q %q %q\n' "$bin_dir" "$app_dir" "$icon_dir"
    printf '[dry-run] download %s -> %s\n' "$HANDY_URL" "$dest"
    printf '[dry-run] verify sha256 %s\n' "$HANDY_SHA256"
    printf '[dry-run] chmod +x %s\n' "$dest"
    printf '[dry-run] write %s/handy.desktop\n' "$app_dir"
  else
    mkdir -p "$bin_dir" "$app_dir" "$icon_dir"

    if [[ -x "$dest" ]] && printf '%s  %s\n' "$HANDY_SHA256" "$dest" | sha256sum -c --status 2>/dev/null; then
      log "AppImage already present and checksum matches; skipping download."
    else
      tmp="$(mktemp)"
      if command -v curl >/dev/null 2>&1; then
        curl -fL --retry 3 --progress-bar -o "$tmp" "$HANDY_URL"
      elif command -v wget >/dev/null 2>&1; then
        wget -O "$tmp" "$HANDY_URL"
      else
        rm -f "$tmp"
        die "Need curl or wget to download the AppImage."
      fi
      printf '%s  %s\n' "$HANDY_SHA256" "$tmp" | sha256sum -c - \
        || { rm -f "$tmp"; die "Checksum mismatch for $HANDY_FILE"; }
      install -m 0755 "$tmp" "$dest"
      rm -f "$tmp"
    fi

    cat > "$app_dir/handy.desktop" <<EOF
[Desktop Entry]
Categories=
Comment=Handy
Exec="$dest"
StartupWMClass=handy
Icon=handy_${HANDY_VERSION}_amd64
Name=Handy
Terminal=false
Type=Application
X-AppImage-Version=${HANDY_VERSION}
TryExec=$dest
EOF

    # Best-effort icon extraction; not fatal if it fails.
    tmpd="$(mktemp -d)"
    if (cd "$tmpd" && "$dest" --appimage-extract '*.png' >/dev/null 2>&1); then
      png="$(find "$tmpd/squashfs-root" -path '*256x256*' -name '*.png' -print -quit 2>/dev/null || true)"
      [[ -n "${png:-}" ]] && cp "$png" "$icon_dir/handy_${HANDY_VERSION}_amd64.png" || true
    fi
    rm -rf "$tmpd"

    command -v update-desktop-database >/dev/null 2>&1 \
      && update-desktop-database "$app_dir" >/dev/null 2>&1 || true
  fi
else
  log "Skipping Handy AppImage (--skip-appimage)."
fi

# -----------------------------------------------------------------------------
# 4a. Optional: remove-nvidia helper
# -----------------------------------------------------------------------------
if (( DO_REMOVE_NVIDIA )); then
  log "Installing /usr/local/bin/remove-nvidia..."
  tmp="$(mktemp)"
  cat > "$tmp" <<'REMOVE_NVIDIA'
#!/bin/bash

_remove_pacman_package() {
  local _pkgname="$1"
  pacman -Rsnc "$_pkgname" --noconfirm || true
}

# remove pkgs installed for VMs
_clean_vm_packages() {

  #remove virtualbox
  if pacman -Qi virtualbox-guest-utils &> /dev/null; then
    systemctl disable vboxservice.service
    _remove_pacman_package virtualbox-guest-utils
  fi

  if pacman -Qi virtualbox-guest-utils-nox &> /dev/null; then
    systemctl disable vboxservice.service
    _remove_pacman_package virtualbox-guest-utils-nox
  fi

  #remove vmware
  if [ -f /etc/xdg/autostart/vmware-user.desktop ]; then
    rm /etc/xdg/autostart/vmware-user.desktop
  fi

  if pacman -Qi open-vm-tools &> /dev/null; then
    systemctl disable vmtoolsd.service
    _remove_pacman_package open-vm-tools
  fi

  if [ -f /etc/systemd/system/multi-user.target.wants/vmtoolsd.service ]; then
    rm /etc/systemd/system/multi-user.target.wants/vmtoolsd.service
  fi

  #remove qemu
  if pacman -Qi qemu-guest-agent &> /dev/null; then
    systemctl disable qemu-guest-agent.service
    _remove_pacman_package qemu-guest-agent
  fi
}

_check_not_running_vm="$(systemd-detect-virt | grep -q 'none'; echo $?)"
if [[ "${_check_not_running_vm}" -eq 0 ]]; then
  _clean_vm_packages
fi

# vim:set ft=bash sw=2 sts=2 et:
REMOVE_NVIDIA
  run "${SUDO[@]}" install -m 0755 "$tmp" /usr/local/bin/remove-nvidia
  rm -f "$tmp"
else
  log "Skipping remove-nvidia (enable with --with-remove-nvidia)."
fi

# -----------------------------------------------------------------------------
# 4b. Optional: ricoh-reconnect + systemd user timer
# -----------------------------------------------------------------------------
if (( DO_RICOH )); then
  log "Installing ricoh-reconnect and its systemd user timer..."
  write_file "$HOME/.local/bin/ricoh-reconnect" 0755 <<'RICOH'
#!/usr/bin/env bash
#
# ricoh-reconnect - make sure the CUPS queue for the Ricoh IM C320F points at
# the printer's CURRENT IP address.
#
# WHY THIS EXISTS
#   The only device URI that actually works for this printer is the static-IP
#   form "ipps://<ip>:443/ipp/print".  Everything else fails with
#   "Unable to locate printer":
#     dnssd://....._printer._tcp.local/  -> FAILS (service type not advertised)
#     dnssd://....._ipps._tcp.local/    -> FAILS
#     ipps://<hostname>.local:443/...   -> FAILS (libcups resolves .local names
#                                           as DNS-SD *services*, and this
#                                           printer advertises itself as
#                                           "RICOH IM C320F [583879B33524]",
#                                           not as its hostname)
#   So we resolve the printer ourselves and patch the queue when its DHCP
#   lease moves.  Discovery does NOT rely on mDNS: the printer's mDNS
#   announcements are unreliable on this network, but the printer itself is
#   always reachable over plain TCP/IP.
#
# The script only ever touches the CUPS queue.  It never submits a print job.
#
# Usage:
#   ricoh-reconnect            check, and repair only if needed
#   ricoh-reconnect --rescan   ignore the currently configured IP and scan
#
set -uo pipefail

QUEUE="RICOH-IM-C320F"
PRINTER_UUID="9b876c64-1dd1-11b2-add0-9fae5a1d6df4"   # RICOH IM C320F PS3
PRINTER_HOST="RNP583879B33524.local"
NET_PREFIX="192.168.1"                                # adjust if the school LAN changes
IPP_TEST="/usr/share/cups/ipptool/get-printer-attributes.test"

FORCE_SCAN=0
[ "${1:-}" = "--rescan" ] && FORCE_SCAN=1

uuid_of() {   # $1 = ip address -> prints the printer-uuid, or nothing
    timeout 12 ipptool -tv "ipps://$1:443/ipp/print" "$IPP_TEST" 2>/dev/null \
        | grep -a 'printer-uuid' \
        | grep -oE '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}' \
        | head -1
}

current_ip() {
    lpstat -v "$QUEUE" 2>/dev/null \
        | sed -n 's|^device for .*: ||p' \
        | sed -E 's|^[a-zA-Z]+://([^:/]+).*|\1|'
}

# --- 1. is the IP we already use still the right printer? ------------------
cur=$(current_ip)
if [ "$FORCE_SCAN" -eq 0 ] && [ -n "$cur" ]; then
    if [ "$(uuid_of "$cur")" = "$PRINTER_UUID" ]; then
        echo "ricoh-reconnect: OK - $QUEUE points at $cur, which is the RICOH IM C320F"
        exit 0
    fi
    echo "ricoh-reconnect: $cur no longer answers as the RICOH IM C320F - looking for it"
fi

# --- 2. try mDNS (fast, but not trusted) -----------------------------------
for host in "$PRINTER_HOST"; do
    ip=$(timeout 8 avahi-resolve-host-name -4 "$host" 2>/dev/null | awk '{print $2}' | head -1)
    if [ -n "${ip:-}" ] && [ "$(uuid_of "$ip")" = "$PRINTER_UUID" ]; then
        found="$ip"; break
    fi
done

# --- 3. mDNS-free: scan the LAN for the printer ---------------------------
if [ -z "${found:-}" ]; then
    echo "ricoh-reconnect: scanning $NET_PREFIX.0/24 (mDNS unavailable)..."
    cands=$(seq 1 254 | xargs -P 64 -I{} bash -c \
        "timeout 1 bash -c 'cat < /dev/null > /dev/tcp/$NET_PREFIX.{}/443' 2>/dev/null && echo $NET_PREFIX.{}")
    for ip in $cands; do
        if [ "$(uuid_of "$ip")" = "$PRINTER_UUID" ]; then
            found="$ip"; break
        fi
    done
fi

if [ -z "${found:-}" ]; then
    echo "ricoh-reconnect: printer not found on $NET_PREFIX.0/24 - is it powered on and on this network?" >&2
    exit 1
fi

# --- 4. repoint the queue --------------------------------------------------
want="ipps://${found}:443/ipp/print"
now=$(lpstat -v "$QUEUE" 2>/dev/null | sed -n 's|^device for .*: ||p')
if [ "$now" = "$want" ]; then
    echo "ricoh-reconnect: OK - $QUEUE already points at $found"
    exit 0
fi

echo "ricoh-reconnect: was: $now"
echo "ricoh-reconnect: now: $want"
lpadmin -p "$QUEUE" -v "$want" && echo "ricoh-reconnect: done"
RICOH

  write_file "$HOME/.config/systemd/user/ricoh-reconnect.service" 0644 <<'EOF'
[Unit]
Description=Re-point the CUPS Ricoh IM C320F queue at the printer's current IP address

[Service]
Type=oneshot
ExecStart=%h/.local/bin/ricoh-reconnect
EOF

  write_file "$HOME/.config/systemd/user/ricoh-reconnect.timer" 0644 <<'EOF'
[Unit]
Description=Periodically check that the Ricoh IM C320F CUPS queue points at the right IP

[Timer]
OnBootSec=2min
OnUnitActiveSec=15min
AccuracySec=1min

[Install]
WantedBy=timers.target
EOF

  run systemctl --user daemon-reload
  run systemctl --user enable --now ricoh-reconnect.timer
  warn "ricoh-reconnect is tailored to the RICOH IM C320F on 192.168.1.0/24; edit it if that changes."
else
  log "Skipping ricoh-reconnect (enable with --with-ricoh)."
fi

log "Done."
