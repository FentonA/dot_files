#!/usr/bin/env bash
# bootstrap.sh - Master installer
# Usage: bash bootstrap.sh
# Works on: Ubuntu/Pop OS (apt), Arch (pacman), macOS (brew)
#
# Every step is idempotent — re-running on a configured machine should be a
# no-op, not a second install. Anything that only makes sense on a Linux desktop
# (systemd, fprintd, swapfile, sway/waybar/dunst, flatpak) is behind an $OS
# guard so the macOS path doesn't half-run and die.
#
# Check the whole file parses before trusting it:  bash -n bootstrap.sh

set -e

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo ""
echo "╔══════════════════════════════════════╗"
echo "║        dotfiles bootstrap            ║"
echo "╚══════════════════════════════════════╝"
echo ""

# ── Detect OS and package manager ─────────────────────────────────────────────
case "$(uname)" in
Darwin)
  OS=mac
  PKG_MANAGER=brew
  ;;
Linux)
  OS=linux
  # pacman first: an Arch box with an `apt` binary lying around shouldn't be
  # mistaken for Debian.
  if command -v pacman &>/dev/null; then
    PKG_MANAGER=pacman
  elif command -v apt &>/dev/null; then
    PKG_MANAGER=apt
  else
    echo "Unsupported Linux distro (need apt or pacman). Exiting."
    exit 1
  fi
  ;;
*)
  echo "Unsupported OS: $(uname). Exiting."
  exit 1
  ;;
esac
echo "===> OS: $OS / package manager: $PKG_MANAGER"

# ── Homebrew (macOS) ──────────────────────────────────────────────────────────
if [ "$OS" = mac ] && ! command -v brew &>/dev/null; then
  echo "===> Installing Homebrew..."
  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
  # The installer doesn't touch the *current* shell's PATH.
  for prefix in /opt/homebrew /usr/local; do
    [ -x "$prefix/bin/brew" ] && eval "$($prefix/bin/brew shellenv)" && break
  done
fi

# ── Core CLI packages ─────────────────────────────────────────────────────────
echo "===> Installing core packages..."
case "$PKG_MANAGER" in
apt)
  sudo apt update -qq
  sudo apt install -y \
    git curl unzip fish tmux neovim ripgrep fd-find gnupg \
    postgresql-client libpq-dev redis-tools \
    nginx docker.io lm-sensors ruby jq \
    dunst rofi wl-clipboard xclip \
    fprintd libpam-fprintd \
    awscli
  ;;
pacman)
  sudo pacman -Syu --noconfirm
  # rustup comes from the repos here rather than via rustup.rs — that was the
  # intent of the block that used to sit, unreachable, after the Rust section.
  # valkey is Arch's replacement for redis, which left the repos. ruby is for
  # tmuxinator and cronie for the gh-notify crontab, both further down.
  sudo pacman -S --noconfirm --needed \
    base-devel git curl unzip fish tmux neovim ripgrep fd gnupg \
    postgresql-libs valkey \
    nginx docker jq python \
    dunst rofi wl-clipboard xclip \
    fprintd \
    aws-cli \
    rustup ruby cronie

  # The desktop: everything config/hypr, config/waybar and their scripts run.
  # Sway and wofi are here because symlinks.sh links their configs too.
  echo "===> Installing the Hyprland desktop..."
  sudo pacman -S --noconfirm --needed \
    hyprland hyprlock hypridle xorg-xwayland \
    xdg-desktop-portal-hyprland xdg-desktop-portal-gtk \
    waybar swaybg swaync libnotify \
    ghostty kitty starship \
    aerc w3m \
    grim slurp cliphist wl-clip-persist \
    pipewire-pulse wireplumber libpulse pavucontrol \
    bluez bluez-utils blueman nm-connection-editor \
    brightnessctl ddcutil power-profiles-daemon \
    polkit-kde-agent gnome-keyring \
    ttf-jetbrains-mono-nerd otf-montserrat noto-fonts noto-fonts-emoji \
    sway wofi
  ;;
brew)
  brew install \
    git curl unzip fish tmux neovim ripgrep fd gnupg \
    libpq redis \
    nginx jq \
    awscli
  # Docker Desktop is a cask, not the `docker` formula (that's just the CLI).
  # Homebrew renamed that cask `docker` -> `docker-desktop`; try the new name
  # first. Don't blanket-swallow the error — a silent skip here reads as
  # "docker installed" and you only find out when a compose file won't run.
  if ! command -v docker &>/dev/null && [ ! -d /Applications/Docker.app ]; then
    brew install --cask docker-desktop ||
      brew install --cask docker ||
      echo "  WARN: Docker Desktop cask failed; install it by hand"
  fi
  ;;
esac

# ── tmuxinator ────────────────────────────────────────────────────────────────
# Not in any package list above: brew has a formula, apt/pacman don't, so this
# has to fork. Without it symlinks.sh links ~/.config/tmuxinator into the repo
# and `tmuxinator start clickk` is a command-not-found.
echo "===> Installing tmuxinator..."
if ! command -v tmuxinator &>/dev/null; then
  if [ "$PKG_MANAGER" = brew ]; then
    brew install tmuxinator
  elif [ "$PKG_MANAGER" = pacman ]; then
    # Arch's per-user gem folder is not on PATH; ~/.local/bin is (config.fish).
    gem install --user-install --bindir "$HOME/.local/bin" tmuxinator ||
      echo "  WARN: gem install tmuxinator failed; install it by hand"
  elif command -v gem &>/dev/null; then
    gem install --user-install tmuxinator ||
      echo "  WARN: gem install tmuxinator failed; install it by hand"
  else
    echo "  WARN: no gem on PATH; install tmuxinator by hand"
  fi
fi

# ── GUI apps ──────────────────────────────────────────────────────────────────
echo "===> Installing GUI apps..."
case "$PKG_MANAGER" in
apt)
  if ! command -v flatpak &>/dev/null; then
    sudo apt install -y flatpak
    flatpak remote-add --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo
  fi
  flatpak install -y flathub com.slack.Slack 2>/dev/null || true
  flatpak install -y flathub com.discordapp.Discord 2>/dev/null || true
  flatpak install -y flathub app.zen_browser.zen 2>/dev/null || true
  if ! command -v ghostty &>/dev/null; then
    sudo snap install ghostty 2>/dev/null || true
  fi
  ;;
pacman)
  if ! command -v yay &>/dev/null; then
    git clone https://aur.archlinux.org/yay.git /tmp/yay
    (cd /tmp/yay && makepkg -si --noconfirm)
  fi
  # One at a time, so that one broken AUR package does not take the rest with
  # it, and never silently: these fail more often than repo packages do.
  install_app() {
    # $1 = name, $2 = package
    echo "===> Installing $1 ($2)..."
    if ! yay -S --noconfirm --needed "$2"; then
      echo ""
      echo "  !!! WARNING: $1 did NOT install."
      echo "  !!! Try it by hand: yay -S $2"
      echo ""
      return 1
    fi
  }
  install_app Slack slack-desktop || true
  install_app Discord discord || true
  # -bin: plain zen-browser compiles the whole browser.
  install_app Zen zen-browser-bin || true
  install_app TickTick ticktick || true
  install_app Obsidian obsidian || true
  # Not spotify-launcher: its command is not `spotify`, which the layouts run.
  install_app Spotify spotify || true
  install_app Anki anki || true
  if install_app NordVPN nordvpn-bin; then
    # The client only talks to its daemon, and only for members of the group.
    { getent group nordvpn >/dev/null || sudo groupadd -r nordvpn; } &&
      sudo usermod -aG nordvpn "$USER" &&
      sudo systemctl enable --now nordvpnd ||
      echo "  WARNING: NordVPN is installed, but its service or group setup failed"
  fi
  ;;
brew)
  brew install --cask slack discord zen ghostty 2>/dev/null || true
  ;;
esac

# ── asdf ──────────────────────────────────────────────────────────────────────
# Pinned to v0.14.0 because config.fish sources ~/.asdf/asdf.fish, which 0.16+
# (a Go rewrite) no longer ships. config.fish falls back to ~/.asdf/shims if
# you ever bump this.
echo "===> Installing asdf..."
if [ ! -d "$HOME/.asdf" ]; then
  git clone https://github.com/asdf-vm/asdf.git ~/.asdf --branch v0.14.0
fi

# ── Rust ──────────────────────────────────────────────────────────────────────
# Arch got rustup from pacman above; everywhere else use the official installer.
echo "===> Installing Rust..."
if ! command -v rustup &>/dev/null; then
  curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y
fi
[ -f "$HOME/.cargo/env" ] && . "$HOME/.cargo/env"
# ~/.cargo/bin lands on PATH via fish/config.fish — deliberately NOT appended
# here. config.fish is a symlink into this repo, so the old `echo >> config.fish`
# wrote into your git working tree on every bootstrap.
rustup default stable 2>/dev/null || true

# ── Symlinks ──────────────────────────────────────────────────────────────────
echo "===> Creating symlinks..."
bash "$DOTFILES_DIR/scripts/symlinks.sh"

# ── GitHub CLI ────────────────────────────────────────────────────────────────
echo "===> Installing GitHub CLI..."
if ! command -v gh &>/dev/null; then
  case "$PKG_MANAGER" in
  apt)
    curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg |
      sudo dd of=/usr/share/keyrings/githubcli-archive-keyring.gpg
    echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" |
      sudo tee /etc/apt/sources.list.d/github-cli.list
    sudo apt update && sudo apt install -y gh
    ;;
  pacman) sudo pacman -S --noconfirm --needed github-cli ;;
  brew) brew install gh ;;
  esac
fi

if command -v gh &>/dev/null; then
  gh extension install meiji163/gh-notify 2>/dev/null || true
fi

# ── kubectl ───────────────────────────────────────────────────────────────────
echo "===> Installing kubectl..."
if ! command -v kubectl &>/dev/null; then
  if [ "$PKG_MANAGER" = brew ]; then
    brew install kubectl
  else
    # Don't hardcode amd64 — Arch on ARM is a real thing.
    case "$(uname -m)" in
    x86_64) KARCH=amd64 ;;
    aarch64 | arm64) KARCH=arm64 ;;
    *) KARCH="" ;;
    esac
    if [ -n "$KARCH" ]; then
      curl -LO "https://dl.k8s.io/release/$(curl -L -s https://dl.k8s.io/release/stable.txt)/bin/linux/$KARCH/kubectl"
      sudo install -o root -g root -m 0755 kubectl /usr/local/bin/kubectl
      rm kubectl
    else
      echo "  skip: unrecognized arch $(uname -m)"
    fi
  fi
fi

# ── AWS profiles ──────────────────────────────────────────────────────────────
echo "===> Setting up AWS profiles..."
bash "$DOTFILES_DIR/scripts/aws.sh"

# ── Linux desktop only ────────────────────────────────────────────────────────
# Autostart (i3/Hyprland/GNOME), fingerprint, swap and the docker service are
# Linux concepts. The desktop *keyboard and window management* are not — macOS
# gets its own equivalents below, via Karabiner-Elements and AeroSpace.
if [ "$OS" = linux ]; then
  echo "===> Configuring keyboard..."
  bash "$DOTFILES_DIR/scripts/keyboard.sh"

  # Not on Arch: Hyprland and sway start their own apps, from
  # config/hypr/profiles and config/sway/profiles. autostart.sh would add a
  # second copy of each, plus dunst, and an old-style hyprland.conf.
  if [ "$PKG_MANAGER" != pacman ]; then
    echo "===> Configuring autostart..."
    bash "$DOTFILES_DIR/scripts/autostart.sh"
  fi

  echo "===> Starting services..."
  sudo systemctl enable --now docker 2>/dev/null || true
  sudo usermod -aG docker "$USER" 2>/dev/null || true
  if [ "$PKG_MANAGER" = pacman ]; then
    # Arch enables nothing on install. Without cronie the crontab below is
    # written but never runs.
    for svc in cronie bluetooth; do
      sudo systemctl enable --now "$svc" ||
        echo "  WARNING: could not start $svc; try: sudo systemctl enable --now $svc"
    done
  fi

  if ! swapon --show | grep -q '/swapfile'; then
    echo "===> Creating 8G swapfile..."
    if [ "$PKG_MANAGER" = pacman ] && [ "$(findmnt -no FSTYPE /)" = btrfs ]; then
      # A plain file cannot be swap on btrfs; swapon would fail and end this run.
      sudo btrfs filesystem mkswapfile --size 8g /swapfile
    else
      sudo fallocate -l 8G /swapfile
      sudo chmod 600 /swapfile
      sudo mkswap /swapfile
    fi
    sudo swapon /swapfile
    grep -q '/swapfile' /etc/fstab || echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab
  fi

  # Redis forks to snapshot; without this it fails under memory pressure.
  # Arch does not read /etc/sysctl.conf, only /etc/sysctl.d.
  SYSCTL_FILE=/etc/sysctl.conf
  if [ "$PKG_MANAGER" = pacman ]; then SYSCTL_FILE=/etc/sysctl.d/99-redis.conf; fi
  grep -q 'vm.overcommit_memory' "$SYSCTL_FILE" ||
    echo 'vm.overcommit_memory = 1' | sudo tee -a "$SYSCTL_FILE"

  # ── GitHub notification cron ───────────────────────────────────────────────
  # Linux-only, and it lives inside this guard for a reason: gh-notify.sh
  # dispatches via notify-send and defaults DBUS_SESSION_BUS_ADDRESS to
  # unix:path=/run/user/$(id -u). Neither exists on macOS, so installing this
  # there bought a job that failed every five minutes forever. (macOS also
  # needs Full Disk Access on /usr/sbin/cron before cron runs at all.)
  # $DOTFILES_DIR, not a hardcoded /home/$USER.
  CRON_JOB="*/5 * * * * $DOTFILES_DIR/scripts/gh-notify.sh"
  if [ "$PKG_MANAGER" = pacman ]; then
    # With no crontab yet, `crontab -l` fails, and `set -e` then ends the
    # subshell below before it adds the job. Start from an empty one.
    crontab -l &>/dev/null || crontab - </dev/null
  fi
  crontab -l 2>/dev/null | grep -q 'gh-notify' ||
    (
      crontab -l 2>/dev/null
      echo "$CRON_JOB"
    ) | crontab -
else
  echo "===> Skipping linux-only setup (autostart, systemd, swap, sysctl, gh-notify cron)"

  # ── macOS desktop parity ───────────────────────────────────────────────────
  # The sway desk has two halves worth reproducing here, and macOS has an
  # answer for each:
  #
  #   AeroSpace           workspaces, tiling, and binding modes — which is what
  #                       makes Caps+S then a number work the way it does under
  #                       sway. Needs no SIP changes, unlike yabai.
  #   Karabiner-Elements  CapsLock <-> Control, and Control+C/V acting as
  #                       Command+C/V outside terminals. hidutil can do the
  #                       first but not the second, and it loses the mapping
  #                       when a Bluetooth keyboard reconnects.
  #
  # Both are casks, so `|| true`: a failed cask should not take the whole
  # bootstrap down, and the check block at the end of this script reports it.
  echo "===> Installing AeroSpace and Karabiner-Elements..."
  if [ ! -d /Applications/AeroSpace.app ]; then
    brew install --cask nikitabobko/tap/aerospace ||
      echo "  WARN: aerospace cask failed; brew install --cask nikitabobko/tap/aerospace"
  fi
  if [ ! -d /Applications/Karabiner-Elements.app ]; then
    brew install --cask karabiner-elements ||
      echo "  WARN: karabiner-elements cask failed; install it by hand"
  fi

  # keyboard.sh is xkb and useless here. keyboard-macos.sh works out whether
  # Karabiner is carrying the swap and, if it is not, installs the hidutil
  # LaunchAgent as a standalone fallback.
  bash "$DOTFILES_DIR/scripts/keyboard-macos.sh"
fi

# ── Fish as default shell ─────────────────────────────────────────────────────
echo "===> Setting fish as default shell..."
FISH_PATH=$(command -v fish)
if [ -n "$FISH_PATH" ]; then
  grep -q "^$FISH_PATH\$" /etc/shells || echo "$FISH_PATH" | sudo tee -a /etc/shells
  [ "$SHELL" = "$FISH_PATH" ] || chsh -s "$FISH_PATH"
fi

# ── Verify ────────────────────────────────────────────────────────────────────
# Several installs above can "succeed" and still leave you without a working
# command: keg-only formulae aren't linked, cask installs put an .app on disk
# but no binary on PATH, and gem/cargo bin dirs only join PATH once fish starts.
# So check for the *commands*, not the install exit codes. Runs under `set -e`,
# hence the `|| true` — a missing tool should print and continue, not abort.
echo ""
echo "===> Verifying..."
VERIFY_FAILED=0
# Where tmuxinator went; fish has it on PATH, this bash may not.
if [ "$PKG_MANAGER" = pacman ]; then PATH="$HOME/.local/bin:$PATH"; fi
check() {
  # $1 = command to look for, $2 = how to get it if missing
  if command -v "$1" &>/dev/null; then
    printf '  ok      %s\n' "$1"
  else
    printf '  MISSING %-14s -> %s\n' "$1" "$2"
    VERIFY_FAILED=1
  fi
}

check git "package manager"
check fish "package manager"
check tmux "package manager"
check nvim "package manager"
check rg "package manager"
check jq "package manager"
check gh "see GitHub CLI section above"
check kubectl "see kubectl section above"
check tmuxinator "brew install tmuxinator / gem install tmuxinator"
check aws "package manager"
check cargo "open a new shell — fish/config.fish adds ~/.cargo/bin"
if [ "$OS" = mac ]; then
  check ghostty "brew install --cask ghostty"
  check docker "brew install --cask docker-desktop"
  check aerospace "brew install --cask nikitabobko/tap/aerospace"
  # psql comes from keg-only libpq, which fish/config.fish adds to PATH. It
  # will read MISSING in *this* bash run and be fine in a new fish shell.
  check psql "open a new fish shell (keg-only libpq PATH)"
fi

if [ "$PKG_MANAGER" = pacman ]; then
  check slack "yay -S slack-desktop"
  check discord "sudo pacman -S discord"
  check zen-browser "yay -S zen-browser-bin"
  check ticktick "yay -S ticktick"
  check obsidian "sudo pacman -S obsidian"
  check spotify "yay -S spotify"
  check anki "sudo pacman -S anki"
  check nordvpn "yay -S nordvpn-bin"
  for c in Hyprland hyprlock hypridle waybar swaybg swaync rofi ghostty kitty \
    starship aerc w3m grim slurp cliphist wl-clip-persist brightnessctl \
    pavucontrol blueman-manager nm-connection-editor crontab; do
    check "$c" "see the pacman lists above"
  done
fi

# Symlinks are the actual point of the repo — a broken one is silent otherwise.
for l in ~/.config/fish/config.fish ~/.config/nvim ~/.config/ghostty/config \
  ~/.config/tmuxinator ~/.tmux.conf; do
  if [ -e "$l" ]; then
    printf '  ok      %s\n' "$l"
  else
    printf '  MISSING %s -> rerun scripts/symlinks.sh\n' "$l"
    VERIFY_FAILED=1
  fi
done

echo ""
echo "╔══════════════════════════════════════╗"
if [ "$VERIFY_FAILED" = 0 ]; then
  echo "║     Bootstrap complete!              ║"
else
  echo "║  Bootstrap done — SOME TOOLS MISSING ║"
fi
echo "╚══════════════════════════════════════╝"
echo ""
echo "  Next steps:"
echo "  1. Fill in ~/.aws/credentials"
echo "  2. Log out and back in (docker group + default shell)"
if [ "$OS" = linux ]; then
  echo "  3. Run: fprintd-enroll"
fi
if [ "$PKG_MANAGER" = pacman ]; then
  echo "  4. Get the two wallpapers (see the top of scripts/dune-theme);"
  echo "     until then the background is plain dark"
  echo "  5. After logging back in: nordvpn login"
fi
echo ""
echo "  Job-specific shell config goes in ~/.config/fish/<name>.local.fish"
echo "  (untracked, auto-sourced). See README.md."
echo ""
