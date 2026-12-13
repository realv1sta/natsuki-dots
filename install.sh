#!/usr/bin/env bash
# ============================================================================
#  natsuki-dots — pink/plum Wayland rice installer
#
#  Installs the dependencies (with non-interactive flags), the Nerd Fonts the
#  theme needs, drops the configs in place (with backups) and sets the
#  wallpaper up. Works on the mainstream package managers; anything that is
#  not in a distro repo gets built from source or downloaded from upstream.
#
#  Usage:  ./install.sh [options]
#    -y, --yes          Assume yes (no prompts, non-interactive)
#        --deps-only    Only install dependencies
#        --configs-only Only install configs / assets
#        --copy         Copy files instead of symlinking them
#        --dry-run      Print what would happen, change nothing
#    -h, --help         This help
# ============================================================================

set -Eeuo pipefail

# ---------------------------------------------------------------- constants
REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd)"
CONFIG_SRC="$REPO_DIR/config"
BIN_SRC="$REPO_DIR/local/bin"
WALLPAPER_SRC="$REPO_DIR/wallpapers/pink-plum.jpg"
LOGO_SRC="$REPO_DIR/assets/natsuki.jpg"

BACKUP_ROOT="${XDG_STATE_HOME:-$HOME/.local/state}/natsuki-dots/backups"
BACKUP_DIR="$BACKUP_ROOT/$(date +%Y%m%d-%H%M%S)"

ASSUME_YES=0
DO_DEPS=1
DO_CONFIGS=1
COPY_MODE=0
DRY_RUN=0

BOLD=$'\033[1m'; DIM=$'\033[2m'; RESET=$'\033[0m'
PINK=$'\033[38;5;212m'; GREEN=$'\033[38;5;114m'
YELLOW=$'\033[38;5;222m'; RED=$'\033[38;5;203m'

# ------------------------------------------------------------------- output
log()  { printf '%s==>%s %s\n' "$PINK" "$RESET" "$*"; }
ok()   { printf '%s  ✓%s %s\n' "$GREEN" "$RESET" "$*"; }
warn() { printf '%s  !%s %s\n' "$YELLOW" "$RESET" "$*" >&2; }
die()  { printf '%s  ✗%s %s\n' "$RED" "$RESET" "$*" >&2; exit 1; }
note() { printf '%s    %s%s\n' "$DIM" "$*" "$RESET"; }

on_error() {
    local rc=$? line=${BASH_LINENO[0]}
    printf '\n%s  ✗ installer failed (exit %s, line %s)%s\n' "$RED" "$rc" "$line" "$RESET" >&2
    exit "$rc"
}
trap on_error ERR

# -------------------------------------------------------------------- flags
usage() { sed -n '2,19p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; }

parse_args() {
    while (( $# )); do
        case "$1" in
            -y|--yes)        ASSUME_YES=1 ;;
            --deps-only)     DO_CONFIGS=0 ;;
            --configs-only)  DO_DEPS=0 ;;
            --copy)          COPY_MODE=1 ;;
            --dry-run)       DRY_RUN=1 ;;
            -h|--help)       usage; exit 0 ;;
            *)               die "unknown option: $1 (try --help)" ;;
        esac
        shift
    done
}

confirm() {
    (( ASSUME_YES )) && return 0
    local reply=""
    if ! read -r -p "$1 [Y/n] " reply; then
        return 1
    fi
    [[ -z "$reply" || "$reply" =~ ^[Yy] ]]
}

run() {
    if (( DRY_RUN )); then
        printf '%s    [dry-run] %s%s\n' "$DIM" "$*" "$RESET"
        return 0
    fi
    "$@"
}

# --------------------------------------------------------------------- sudo
SUDO=""
if (( EUID != 0 )); then
    command -v sudo >/dev/null 2>&1 && SUDO="sudo"
fi

as_root() {
    if (( DRY_RUN )); then
        run "${SUDO:-sudo}" "$@"
    elif [[ -n "$SUDO" ]]; then
        run "$SUDO" "$@"
    elif (( EUID == 0 )); then
        run "$@"
    else
        die "root privileges are required for: $*"
    fi
}

require_root() {
    (( DRY_RUN )) && return 0
    (( EUID == 0 )) && return 0
    [[ -n "$SUDO" ]] && return 0
    die "this action needs root (install sudo or run as root)"
}

# --------------------------------------------------------- package managers
PM=""
PM_NAME=""

detect_pm() {
    local c
    for c in pacman apt-get dnf zypper xbps-install apk emerge eopkg; do
        if command -v "$c" >/dev/null 2>&1; then
            PM="$c"
            break
        fi
    done

    case "$PM" in
        pacman)       PM_NAME="Arch / Artix (pacman)" ;;
        apt-get)      PM_NAME="Debian / Ubuntu / Mint / Pop!_OS (apt)" ;;
        dnf)          PM_NAME="Fedora / RHEL / Nobara (dnf)" ;;
        zypper)       PM_NAME="openSUSE / SLES (zypper)" ;;
        xbps-install) PM_NAME="Void Linux (xbps)" ;;
        apk)          PM_NAME="Alpine Linux (apk)" ;;
        emerge)       PM_NAME="Gentoo / Funtoo (emerge)" ;;
        eopkg)        PM_NAME="Solus (eopkg)" ;;
        *)            PM="" ;;
    esac

    if [[ -z "$PM" ]]; then
        die "unsupported distro: no known package manager found.
       Supported: pacman, apt, dnf, zypper, xbps, apk, emerge, eopkg.
       On NixOS use the mango flake/module, then run with --configs-only."
    fi
}

pm_update() {
    case "$PM" in
        apt-get)      as_root apt-get update ;;
        zypper)       as_root zypper --non-interactive refresh ;;
        apk)          as_root apk update ;;
        *)            : ;;  # pacman/dnf/xbps/emerge refresh on demand
    esac
}

pm_has() {
    local p="$1"
    case "$PM" in
        pacman)       pacman -Si -- "$p" >/dev/null 2>&1 ;;
        apt-get)      apt-cache show -- "$p" >/dev/null 2>&1 ;;
        dnf)          dnf -q info -- "$p" >/dev/null 2>&1 ;;
        zypper)       zypper --quiet info "$p" >/dev/null 2>&1 ;;
        xbps-install) xbps-query -R "$p" >/dev/null 2>&1 ;;
        apk)          [[ -n "$(apk search -x -q "$p" 2>/dev/null)" ]] ;;
        emerge)       portageq best_version / "$p" >/dev/null 2>&1 ;;
        eopkg)        eopkg info "$p" >/dev/null 2>&1 ;;
        *)            return 1 ;;
    esac
}

pm_install_batch() {
    local pkgs=("$@")
    (( ${#pkgs[@]} == 0 )) && return 0

    case "$PM" in
        pacman)       as_root pacman -S --needed --noconfirm -- "${pkgs[@]}" ;;
        apt-get)      as_root apt-get install -y -- "${pkgs[@]}" ;;
        dnf)          as_root dnf install -y -- "${pkgs[@]}" ;;
        zypper)       as_root zypper --non-interactive install "${pkgs[@]}" ;;
        xbps-install) as_root xbps-install -y "${pkgs[@]}" ;;
        apk)          as_root apk add --no-cache "${pkgs[@]}" ;;
        emerge)       as_root emerge --ask=n --noreplace "${pkgs[@]}" ;;
        eopkg)        as_root eopkg install -y "${pkgs[@]}" ;;
    esac
}

# Install only the packages the repos actually know about.
install_available() {
    local want=("$@") have=() p
    (( ${#want[@]} == 0 )) && return 0

    for p in "${want[@]}"; do
        if pm_has "$p"; then
            have+=("$p")
        else
            warn "not in repos, skipping: $p"
        fi
    done

    (( ${#have[@]} == 0 )) && return 0
    pm_install_batch "${have[@]}"
}

# --------------------------------------------------------------- core deps
core_packages() {
    case "$PM" in
        pacman)
            CORE_PKGS=(
                bash git curl unzip tar fontconfig xdg-utils
                kitty waybar rofi fastfetch starship
                swaybg swaylock grim slurp wl-clipboard wl-clip-persist
                playerctl pipewire wireplumber pipewire-pulse
                polkit-kde-agent
            )
            MANGO_BUILD_DEPS=(
                meson ninja gcc pkgconf
                wayland wayland-protocols libinput libdrm libxkbcommon
                pixman libdisplay-info libliftoff hwdata seatd pcre2
                xorg-xwayland libxcb libxcb-util xcb-util-wm xcb-util-errors
                cjson pango mesa libglvnd
            )
            ROFI_BUILD_DEPS=(
                meson ninja gcc pkgconf git
                cairo pango glib2 gdk-pixbuf2 startup-notification
                libxkbcommon wayland wayland-protocols libxcb
                xcb-util-wm xcb-util-cursor xcb-util-keysyms xcb-util
            )
            ;;
        apt-get)
            CORE_PKGS=(
                bash git curl unzip tar fontconfig xdg-utils
                kitty waybar rofi fastfetch starship
                swaybg swaylock grim slurp wl-clipboard wl-clip-persist
                playerctl pipewire wireplumber pipewire-pulse
                polkit-kde-agent-1
            )
            MANGO_BUILD_DEPS=(
                build-essential meson ninja-build pkg-config git
                libwayland-dev libwayland-bin wayland-protocols
                libinput-dev libdrm-dev libxkbcommon-dev libpixman-1-dev
                libdisplay-info-dev libliftoff-dev hwdata libseat-dev
                libpcre2-dev xwayland libxcb1-dev libxcb-icccm4-dev
                libxcb-randr0-dev libxcb-xfixes0-dev libxcb-render-util0-dev
                libxcb-shm0-dev libxcb-image0-dev libxcb-util-dev
                libxcb-keysyms1-dev libxcb-ewmh-dev libcjson-dev
                libpango1.0-dev libgl1-mesa-dev libgles2-mesa-dev
                libgbm-dev libudev-dev
            )
            ROFI_BUILD_DEPS=(
                build-essential meson ninja-build pkg-config git
                libcairo2-dev libpango1.0-dev libglib2.0-dev
                libgdk-pixbuf-2.0-dev libstartup-notification0-dev
                libxkbcommon-dev libxkbcommon-x11-dev libwayland-dev
                wayland-protocols libxcb1-dev libxcb-ewmh-dev
                libxcb-icccm4-dev libxcb-cursor-dev libxcb-randr0-dev
                libxcb-xinerama0-dev libxcb-util-dev libxcb-keysyms1-dev
            )
            ;;
        dnf)
            CORE_PKGS=(
                bash git curl unzip tar fontconfig xdg-utils
                kitty waybar rofi fastfetch starship
                swaybg swaylock grim slurp wl-clipboard wl-clip-persist
                playerctl pipewire wireplumber pipewire-pulseaudio
                polkit-kde-agent-1
            )
            MANGO_BUILD_DEPS=(
                gcc gcc-c++ meson ninja-build pkgconf-pkg-config git
                wayland-devel wayland-protocols-devel libinput-devel
                libdrm-devel libxkbcommon-devel pixman-devel
                libdisplay-info-devel libliftoff-devel hwdata libseat-devel
                pcre2-devel xorg-x11-server-Xwayland libxcb-devel
                xcb-util-wm-devel xcb-util-errors-devel cjson-devel
                pango-devel mesa-libGL-devel mesa-libGLES-devel
                mesa-libgbm-devel libudev-devel
            )
            ROFI_BUILD_DEPS=(
                gcc gcc-c++ meson ninja-build pkgconf-pkg-config git
                cairo-devel pango-devel glib2-devel gdk-pixbuf2-devel
                startup-notification-devel libxkbcommon-devel
                libxkbcommon-x11-devel wayland-devel
                wayland-protocols-devel libxcb-devel xcb-util-wm-devel
                xcb-util-cursor-devel xcb-util-keysyms-devel xcb-util-devel
            )
            ;;
        zypper)
            CORE_PKGS=(
                bash git curl unzip tar fontconfig xdg-utils
                kitty waybar rofi fastfetch starship
                swaybg swaylock grim slurp wl-clipboard wl-clip-persist
                playerctl pipewire wireplumber pipewire-pulseaudio
                polkit-kde-agent-1
            )
            MANGO_BUILD_DEPS=(
                gcc gcc-c++ meson ninja pkg-config git
                wayland-devel wayland-protocols-devel libinput-devel
                libdrm-devel libxkbcommon-devel libpixman-1-0-devel
                libdisplay-info-devel libliftoff-devel hwdata libseat-devel
                pcre2-devel xwayland libxcb-devel xcb-util-wm-devel
                xcb-util-errors-devel cjson-devel pango-devel
                Mesa-libGL-devel Mesa-libGLESv2-devel libgbm-devel
                libudev-devel
            )
            ROFI_BUILD_DEPS=(
                gcc gcc-c++ meson ninja pkg-config git
                cairo-devel pango-devel glib2-devel gdk-pixbuf-devel
                startup-notification-devel libxkbcommon-devel
                libxkbcommon-x11-devel wayland-devel
                wayland-protocols-devel libxcb-devel xcb-util-wm-devel
                xcb-util-cursor-devel xcb-util-keysyms-devel xcb-util-devel
            )
            ;;
        xbps-install)
            CORE_PKGS=(
                bash git curl unzip tar fontconfig xdg-utils
                kitty waybar rofi fastfetch starship
                swaybg swaylock grim slurp wl-clipboard wl-clip-persist
                playerctl pipewire wireplumber
                polkit-kde-agent
            )
            MANGO_BUILD_DEPS=(
                base-devel meson ninja pkg-config git
                wayland-devel wayland-protocols libinput-devel libdrm-devel
                libxkbcommon-devel pixman-devel libdisplay-info-devel
                libliftoff-devel hwdata seatd-devel pcre2-devel
                xorg-server-xwayland libxcb-devel xcb-util-wm-devel
                xcb-util-errors-devel cjson-devel pango-devel MesaLib-devel
                libgbm
            )
            ROFI_BUILD_DEPS=(
                base-devel meson ninja pkg-config git
                cairo-devel pango-devel glib-devel gdk-pixbuf-devel
                startup-notification-devel libxkbcommon-devel wayland-devel
                wayland-protocols libxcb-devel xcb-util-wm-devel
                xcb-util-cursor-devel xcb-util-keysyms-devel xcb-util-devel
            )
            ;;
        apk)
            CORE_PKGS=(
                bash git curl unzip tar fontconfig xdg-utils
                kitty waybar rofi fastfetch starship
                swaybg swaylock grim slurp wl-clipboard wl-clip-persist
                playerctl pipewire wireplumber pipewire-pulse
                polkit-kde-agent
            )
            MANGO_BUILD_DEPS=(
                build-base meson ninja pkgconf git
                wayland-dev wayland-protocols libinput-dev libdrm-dev
                libxkbcommon-dev pixman-dev libdisplay-info-dev
                libliftoff-dev hwdata seatd-dev pcre2-dev xwayland
                libxcb-dev xcb-util-wm-dev xcb-util-errors-dev cjson-dev
                pango-dev mesa-dev mesa-gbm-dev eudev-dev
            )
            ROFI_BUILD_DEPS=(
                build-base meson ninja pkgconf git
                cairo-dev pango-dev glib-dev gdk-pixbuf-dev
                startup-notification-dev libxkbcommon-dev wayland-dev
                wayland-protocols libxcb-dev xcb-util-wm-dev
                xcb-util-cursor-dev xcb-util-keysyms-dev xcb-util-dev
            )
            ;;
        emerge)
            CORE_PKGS=(
                app-shells/bash dev-vcs/git net-misc/curl app-arch/unzip
                app-arch/tar media-libs/fontconfig x11-misc/xdg-utils
                x11-terms/kitty gui-apps/waybar x11-misc/rofi
                app-misc/fastfetch app-shells/starship
                gui-apps/swaybg gui-apps/swaylock gui-apps/grim
                gui-apps/slurp gui-apps/wl-clipboard gui-apps/wl-clip-persist
                media-sound/playerctl media-video/pipewire
                media-video/wireplumber kde-plasma/polkit-kde-agent
            )
            MANGO_BUILD_DEPS=(
                sys-devel/gcc dev-build/meson dev-build/ninja dev-util/pkgconf
                dev-vcs/git dev-libs/wayland dev-libs/wayland-protocols
                dev-libs/libinput x11-libs/libdrm x11-libs/libxkbcommon
                x11-libs/pixman media-libs/libdisplay-info
                media-libs/libliftoff sys-apps/hwdata sys-auth/seatd
                dev-libs/libpcre2 x11-base/xwayland x11-libs/libxcb
                x11-libs/xcb-util x11-libs/xcb-util-wm x11-libs/xcb-util-errors
                dev-libs/cjson x11-libs/pango media-libs/mesa
            )
            ROFI_BUILD_DEPS=()
            ;;
        eopkg)
            CORE_PKGS=(
                bash git curl unzip tar fontconfig xdg-utils
                kitty waybar rofi fastfetch starship
                swaybg swaylock grim slurp wl-clipboard wl-clip-persist
                playerctl pipewire wireplumber
                polkit-kde-agent
            )
            MANGO_BUILD_DEPS=(
                -c system.devel meson ninja pkg-config git
                wayland-devel wayland-protocols-devel libinput-devel
                libdrm-devel libxkbcommon-devel libpixman-devel
                libdisplay-info-devel libliftoff-devel hwdata libseat-devel
                pcre2-devel xorg-x11-server-Xwayland libxcb-devel
                xcb-util-wm-devel cjson-devel pango-devel mesa-devel
            )
            ROFI_BUILD_DEPS=(
                -c system.devel meson ninja pkg-config git
                cairo-devel pango-devel glib2-devel gdk-pixbuf-devel
                startup-notification-devel libxkbcommon-devel wayland-devel
                wayland-protocols-devel libxcb-devel xcb-util-wm-devel
                xcb-util-cursor-devel xcb-util-keysyms-devel xcb-util-devel
            )
            ;;
    esac
}

# ------------------------------------------------------------- fallbacks
download() {  # url dest
    run curl -fL --retry 3 --connect-timeout 20 -o "$2" "$1"
}

ensure_fastfetch() {
    command -v fastfetch >/dev/null 2>&1 && return 0
    if (( DRY_RUN )); then
        note "[dry-run] download the fastfetch static binary to ~/.local/bin"
        return 0
    fi
    local arch asset tmp
    case "$(uname -m)" in
        x86_64)  arch=amd64 ;;
        aarch64) arch=aarch64 ;;
        armv7l)  arch=armv7l ;;
        i686)    arch=i686 ;;
        ppc64le) arch=ppc64le ;;
        riscv64) arch=riscv64 ;;
        *)       warn "no fastfetch binary for $(uname -m); skipping"; return 0 ;;
    esac

    log "fastfetch: downloading the static release binary"
    tmp="$(mktemp -d)"
    asset="fastfetch-linux-$arch.tar.gz"
    download "https://github.com/fastfetch-cli/fastfetch/releases/latest/download/$asset" "$tmp/$asset" \
        || { warn "fastfetch download failed"; return 0; }
    run tar -xzf "$tmp/$asset" -C "$tmp"
    run mkdir -p "$HOME/.local/bin"
    local bin
    bin="$(find "$tmp" -type f -name fastfetch -perm -u+x -print -quit)"
    [[ -n "$bin" ]] || { warn "fastfetch fallback failed"; return 0; }
    run install -Dm755 "$bin" "$HOME/.local/bin/fastfetch"
    ok "fastfetch installed to ~/.local/bin"
}

ensure_starship() {
    command -v starship >/dev/null 2>&1 && return 0
    log "starship: running the official installer into ~/.local/bin"
    if (( DRY_RUN )); then
        note "[dry-run] curl -fsSL https://starship.rs/install.sh | sh -s -- -y -b ~/.local/bin"
        return 0
    fi
    run mkdir -p "$HOME/.local/bin"
    curl -fsSL https://starship.rs/install.sh | sh -s -- -y -b "$HOME/.local/bin" \
        || warn "starship install failed"
}

ensure_fonts() {
    local families
    families="$(fc-list : family 2>/dev/null || true)"
    if [[ "$families" != *"Iosevka Nerd Font"* ]]; then
        install_nerd_font "Iosevka"
    fi
    if [[ "$families" != *"JetBrainsMono Nerd Font"* ]]; then
        install_nerd_font "JetBrainsMono"
    fi
}

install_nerd_font() {
    local name="$1" tmp
    log "fonts: installing $name Nerd Font"
    if (( DRY_RUN )); then
        note "[dry-run] download $name.zip → ~/.local/share/fonts/natsuki-dots/$name"
        return 0
    fi
    tmp="$(mktemp -d)"
    download "https://github.com/ryanoasis/nerd-fonts/releases/latest/download/$name.zip" "$tmp/$name.zip" \
        || { warn "font download failed: $name"; return 0; }
    run mkdir -p "$HOME/.local/share/fonts/natsuki-dots/$name"
    run unzip -qo "$tmp/$name.zip" -d "$HOME/.local/share/fonts/natsuki-dots/$name"
    run fc-cache -f >/dev/null 2>&1 || true
}

rofi_major_version() {
    rofi -version 2>/dev/null | sed -n 's/^Version: *//p' | awk -F. 'NR==1{print $1}'
}

ensure_rofi() {
    local v
    v="$(rofi_major_version || true)"
    if [[ -n "$v" && "$v" -ge 2 ]]; then
        ok "rofi $v supports Wayland"
        return 0
    fi

    warn "rofi ${v:-not found} has no native Wayland backend — building rofi 2.1.2"
    confirm "Build rofi 2.1.2 from source and install it to /usr/local?" || {
        warn "keeping the distro rofi; Wayland launcher may fall back to XWayland"
        return 0
    }
    install_available "${ROFI_BUILD_DEPS[@]}" || true

    if (( DRY_RUN )); then
        note "[dry-run] clone rofi 2.1.2 → meson build → sudo ninja install (/usr/local)"
        return 0
    fi

    local tmp
    tmp="$(mktemp -d -t natsuki-rofi-XXXXXX)"
    if ! run git clone --depth 1 --branch 2.1.2 https://github.com/davatorium/rofi.git "$tmp/rofi"; then
        warn "rofi source clone failed"; return 0
    fi
    if ! ( cd "$tmp/rofi" && run meson setup build -Dprefix=/usr/local && run ninja -C build && as_root ninja -C build install ); then
        warn "rofi build failed — keeping the distro version"; return 0
    fi
    hash -r
    ok "rofi $(rofi_major_version) installed to /usr/local"
}

install_mango_arch() {
    if install_available mangowm && command -v mango >/dev/null 2>&1; then
        return 0
    fi

    warn "mangowm not in the repos — trying the AUR package mangowm-git"
    if (( DRY_RUN )); then
        note "[dry-run] yay/paru/makepkg -S mangowm-git"
        return 0
    fi
    if (( EUID == 0 )); then
        warn "AUR helpers refuse to run as root; install mangowm-git manually"; return 1
    fi
    if command -v yay >/dev/null 2>&1; then
        run yay -S --needed --noconfirm mangowm-git
    elif command -v paru >/dev/null 2>&1; then
        run paru -S --needed --noconfirm mangowm-git
    else
        local tmp
        tmp="$(mktemp -d -t natsuki-mango-XXXXXX)"
        run git clone https://aur.archlinux.org/mangowm-git.git "$tmp/mangowm-git"
        ( cd "$tmp/mangowm-git" && run makepkg -si --noconfirm )
    fi
}

install_mango_fedora() {
    install_available mangowm && command -v mango >/dev/null 2>&1 && return 0
    install_available mango   && command -v mango >/dev/null 2>&1 && return 0

    if confirm "Enable the Terra third-party repo to install mangowm?"; then
        as_root dnf install -y --nogpgcheck \
            --repofrompath 'terra,https://repos.fyralabs.com/terra$releasever' terra-release
        as_root dnf install -y mangowm
        return 0
    fi
    return 1
}

install_mango_gentoo() {
    if (( DRY_RUN )); then
        note "[dry-run] enable GURU, accept keywords, emerge gui-wm/mangowm"
        return 0
    fi
    if ! portageq best_version / gui-wm/mangowm >/dev/null 2>&1; then
        warn "gui-wm/mangowm comes from GURU; enabling it"
        as_root emerge --ask=n --noreplace eselect-repository eselect
        as_root eselect repository enable guru
        as_root emerge --sync guru
        printf 'gui-libs/scenefx ~amd64\ngui-wm/mangowm ~amd64\n' \
            | as_root tee -a /etc/portage/package.accept_keywords >/dev/null
    fi
    as_root emerge --ask=n gui-wm/mangowm
}

meson_install() {  # dir
    local dir="$1"
    if (( DRY_RUN )); then
        note "[dry-run] meson setup + ninja + sudo ninja install in $dir"
        return 0
    fi
    ( cd "$dir" && run meson setup build -Dprefix=/usr && \
        run ninja -C build && as_root ninja -C build install )
}

build_mango_source() {
    warn "mango is not packaged for this distro — building wlroots + scenefx + mango"
    confirm "Build mango from source now? (needs build tools + dev packages)" || return 1

    if (( DRY_RUN )); then
        note "[dry-run] build wlroots 0.20.2, scenefx 0.5 and mango from source"
        return 0
    fi

    install_available "${MANGO_BUILD_DEPS[@]}" || true

    local tmp
    tmp="$(mktemp -d -t natsuki-mango-XXXXXX)"

    log "building wlroots 0.20.2"
    run git clone --depth 1 --branch 0.20.2 https://gitlab.freedesktop.org/wlroots/wlroots.git "$tmp/wlroots"
    meson_install "$tmp/wlroots"

    log "building scenefx 0.5"
    run git clone --depth 1 --branch 0.5 https://github.com/wlrfx/scenefx.git "$tmp/scenefx"
    meson_install "$tmp/scenefx"

    log "building mango (latest main)"
    run git clone --depth 1 https://github.com/mangowm/mango.git "$tmp/mango"
    meson_install "$tmp/mango"

    hash -r
    command -v mango >/dev/null 2>&1
}

ensure_mango() {
    command -v mango >/dev/null 2>&1 && { ok "mango already installed"; return 0; }

    log "mango: installing the compositor"
    case "$PM" in
        pacman)       install_mango_arch ;;
        dnf)          install_mango_fedora || build_mango_source ;;
        xbps-install) install_available mangowc ;;
        emerge)       install_mango_gentoo ;;
        zypper)       install_available mangowm || build_mango_source ;;
        *)            build_mango_source ;;
    esac || warn "mango could not be installed automatically — see README"
}

# ------------------------------------------------------------------ deps
install_deps() {
    require_root
    detect_pm
    core_packages

    log "distro: $PM_NAME"
    log "installing packages (non-interactive)"
    pm_update
    install_available "${CORE_PKGS[@]}"

    ensure_fastfetch
    ensure_starship
    ensure_rofi
    ensure_fonts
    ensure_mango

    if ! command -v swaylock >/dev/null 2>&1; then
        warn "swaylock is missing: the waybar lock button will show an error"
    fi
    if ! command -v wl-clip-persist >/dev/null 2>&1; then
        warn "wl-clip-persist is missing: clipboard history won't survive app closes"
    fi
}

# ---------------------------------------------------------------- configs
backup_path() {
    local target="$1" rel dest
    [[ -e "$target" || -L "$target" ]] || return 0
    rel="${target#"$HOME"/}"
    dest="$BACKUP_DIR/$rel"
    run mkdir -p "$(dirname "$dest")"
    run cp -a "$target" "$dest"
    note "backed up ~/$rel"
}

link_path() {  # src dst (file or dir)
    local src="$1" dst="$2"
    if [[ -L "$dst" && "$(readlink -f "$dst")" == "$(readlink -f "$src")" ]]; then
        note "already linked: ~${dst#"$HOME"}"
        return 0
    fi
    backup_path "$dst"
    run mkdir -p "$(dirname "$dst")"
    run rm -rf "$dst"
    if (( COPY_MODE )); then
        run cp -a "$src" "$dst"
    else
        run ln -s "$src" "$dst"
    fi
}

install_generated_rofi_config() {
    local src="$CONFIG_SRC/rofi/config.rasi.in"
    local dst="$HOME/.config/rofi/config.rasi"
    backup_path "$dst"
    run mkdir -p "$(dirname "$dst")"
    if (( DRY_RUN )); then
        note "[dry-run] generate $dst from config.rasi.in"
    else
        sed "s|@ROFI_DIR@|$HOME/.config/rofi|g" "$src" > "$dst"
    fi
}

install_configs() {
    log "installing configs (backups → $BACKUP_DIR)"

    # whole config directories
    link_path "$CONFIG_SRC/kitty"    "$HOME/.config/kitty"
    link_path "$CONFIG_SRC/fastfetch" "$HOME/.config/fastfetch"
    link_path "$CONFIG_SRC/waybar"   "$HOME/.config/waybar"
    link_path "$CONFIG_SRC/mango"    "$HOME/.config/mango"

    # rofi: themes are linked, config.rasi is generated so the absolute
    # theme path always points at the real home directory
    ensure_dir "$HOME/.config/rofi"
    link_path "$CONFIG_SRC/rofi/pink-plum.rasi"  "$HOME/.config/rofi/pink-plum.rasi"
    link_path "$CONFIG_SRC/rofi/powermenu.rasi"  "$HOME/.config/rofi/powermenu.rasi"
    install_generated_rofi_config

    # single files
    link_path "$CONFIG_SRC/opencode/cli.json" "$HOME/.config/opencode/cli.json"
    link_path "$CONFIG_SRC/starship.toml"     "$HOME/.config/starship.toml"
    link_path "$CONFIG_SRC/bashrc"            "$HOME/.bashrc"
    link_path "$CONFIG_SRC/bash_profile"      "$HOME/.bash_profile"
    link_path "$CONFIG_SRC/gtkrc-2.0"         "$HOME/.gtkrc-2.0"

    # helper scripts
    ensure_dir "$HOME/.local/bin"
    link_path "$BIN_SRC/powermenu" "$HOME/.local/bin/powermenu"
    link_path "$BIN_SRC/lock"      "$HOME/.local/bin/lock"
    run chmod +x "$BIN_SRC/powermenu" "$BIN_SRC/lock"

    # assets
    log "installing wallpaper + fastfetch logo"
    run mkdir -p "$HOME/Pictures/wallpapers"
    run cp -f "$WALLPAPER_SRC" "$HOME/Pictures/wallpapers/pink-plum.jpg"
    run cp -f "$LOGO_SRC"      "$HOME/Pictures/natsuki.jpg"

    ok "configs installed"
}

ensure_dir() { run mkdir -p "$1"; }

# -------------------------------------------------------------------- main
main() {
    parse_args "$@"

    [[ -f "$WALLPAPER_SRC" ]] || die "missing wallpaper: $WALLPAPER_SRC"
    [[ -f "$LOGO_SRC" ]]      || die "missing logo: $LOGO_SRC"

    (( DRY_RUN )) && log "dry-run: nothing will be modified"

    if (( DO_DEPS )); then
        install_deps
    fi

    if (( DO_CONFIGS )); then
        install_configs
    fi

    cat <<EOF

${BOLD}Pink Plum rice installed.${RESET}

  • Log out and pick ${BOLD}mango${RESET} in your display manager (or run ${BOLD}mango${RESET} from a TTY).
  • Keybinds: ${BOLD}Super+Enter${RESET} terminal · ${BOLD}Alt+Space${RESET} launcher · ${BOLD}Alt+Shift+P${RESET} power menu.
  • Screenshots: ${BOLD}Super+Shift+S${RESET} region → clipboard.
  • Wallpaper: ~/Pictures/wallpapers/pink-plum.jpg
  • Backups:   $BACKUP_DIR

EOF
}

main "$@"
