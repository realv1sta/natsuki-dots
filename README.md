# 🩷 natsuki-dots

A pink / plum Wayland rice for [mango](https://github.com/mangowm/mango) —
Doki Doki Natsuki edition.

Everything is tuned around one palette: deep plum backgrounds, hot pink
accents, soft blush text. Kitty, Waybar, Rofi, Fastfetch, Starship and the
compositor itself all share it, and the Natsuki logo sits flush with the
fastfetch module block.

```
  .bashrc  kitty  fastfetch  rofi  waybar  mango  starship  opencode
```

## Preview

| | |
| --- | --- |
| Terminal | kitty (Iosevka Nerd Font Mono, 0.80 opacity, blur) |
| Bar | Waybar, floating pink capsules |
| Launcher | Rofi 460 px, 1 column, plum glass |
| Fetch | Fastfetch + square Natsuki logo |
| Compositor | mango (dwl-based, blurred plum windows) |

## Install

```sh
git clone https://github.com/realv1sta/natsuki-dots.git
cd natsuki-dots
./install.sh
```

The installer asks before doing anything destructive, backs up every file it
touches, then installs the packages, the Nerd Fonts and the configs.

```sh
./install.sh --yes            # fully non-interactive
./install.sh --deps-only      # packages + fonts only
./install.sh --configs-only   # dotfiles only (no package manager needed)
./install.sh --copy           # copy configs instead of symlinking
./install.sh --dry-run        # show what would happen
```

Configs are **symlinked** into place by default, so `git pull` updates the
rice. Every replaced file is saved to:

```
~/.local/state/natsuki-dots/backups/<timestamp>/
```

## Supported distros

The script detects the package manager and installs everything with the
non-interactive flags (`--noconfirm`, `-y`, `--non-interactive`, …).

| Distro | Manager | mango source |
| --- | --- | --- |
| Arch / Artix / EndeavourOS | `pacman` | repo `mangowm`, AUR `mangowm-git` fallback |
| Debian / Ubuntu / Mint / Pop!\_OS | `apt` | built from source |
| Fedora / RHEL / Nobara | `dnf` | official `mangowm`/`mango`, Terra repo fallback |
| openSUSE Tumbleweed / SLES | `zypper` | repo if present, else source |
| Void Linux | `xbps` | `mangowc` |
| Alpine Linux | `apk` | built from source |
| Gentoo / Funtoo | `emerge` | GURU `gui-wm/mangowm` |
| Solus | `eopkg` | built from source |

Missing pieces are not a dead end:

- **fastfetch** — falls back to the official static release binary in
  `~/.local/bin`.
- **starship** — falls back to the official installer (`-y`).
- **rofi** — distros that still ship rofi 1.x (no Wayland) get rofi 2.1.2
  built from source into `/usr/local`.
- **Nerd Fonts** — Iosevka and JetBrainsMono Nerd Font are downloaded from
  `ryanoasis/nerd-fonts` to `~/.local/share/fonts` whenever they are missing.
- **mango** — repo/AUR/GURU first; otherwise the script builds
  **wlroots 0.20.2 → scenefx 0.5 → mango** with meson (as documented
  upstream), asking for confirmation first.

> The installer uses `sudo` for system packages. It never runs the whole
> script as root.

### NixOS

NixOS is declarative — enable the mango flake module from
[mangowm/mango](https://github.com/mangowm/mango), then:

```sh
./install.sh --configs-only
```

## Keybinds

| Keys | Action |
| --- | --- |
| `Super + Enter` | kitty |
| `Alt + Space` | rofi launcher |
| `Super + Shift + S` | region screenshot → clipboard |
| `Alt + Shift + P` | power menu (lock / logout / suspend / reboot / shut down) |
| `Super + R` | reload mango config |
| `Super + Tab` | workspace overview |
| `Ctrl + 1…9` | switch tag |
| `Alt + 1…9` | move window to tag |
| `Alt + F` | fullscreen |
| `Alt + Z` | scratchpad |
| `Super + N` | cycle layout |
| `Super + Q` | close window |
| `Super + M` | quit mango |

## What's inside

```
config/
├── bashrc                    # starship + fastfetch on a clean screen
├── bash_profile
├── gtkrc-2.0
├── fastfetch/config.jsonc    # trimmed modules, all-pink icons, Natsuki logo
├── kitty/                    # pink-plum palette, blur, powerline tabs
├── mango/                    # config.conf, pipewire + polkit launchers
├── opencode/cli.json
├── rofi/                     # launcher + power menu themes
├── starship.toml
└── waybar/                   # capsules, USB checker, lock + power buttons
local/bin/
├── lock                      # swaylock → hyprlock → gtklock
└── powermenu                 # rofi dmenu power menu
wallpapers/pink-plum.jpg
assets/natsuki.jpg
```

Fastfetch's logo is `~/Pictures/natsuki.jpg` and the wallpaper is installed
to `~/Pictures/wallpapers/pink-plum.jpg`; the mango config points at that
path.

## Notes

- **swaylock config is intentionally not shipped.** The package is still
  installed so the lock button works with the default look; drop your own
  `~/.config/swaylock/config` in if you want a styled lock screen.
- `opencode`'s `service.json` is a local secret and is git-ignored — only
  `cli.json` is shared.
- Re-login (or restart the compositor) after the first install so the new
  session, fonts and shell config are picked up.
- The lock wrapper tries swaylock, then hyprlock, then gtklock.

## License

MIT — configs and assets are shared as-is. Natsuki artwork belongs to its
original creators; wallpaper/logo are included for personal rice use.
