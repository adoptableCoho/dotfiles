#!/usr/bin/env bash
# Set up a new Mac or Ubuntu machine from this repo: tools, languages, the
# config links from install.sh, and your repos via clone-repos.sh.
# Run it as your normal user, not root; Homebrew refuses root.
# Safe to re-run: each step skips what is already there.
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
os="$(uname -s)"

step() { printf '\n==> %s\n' "$*"; }

case "$os" in
  Darwin)
    brew_bin=/opt/homebrew/bin/brew
    step "Xcode command line tools"
    if ! xcode-select -p >/dev/null 2>&1; then
      xcode-select --install
      echo "Finish the installer window, then run this script again."
      exit 1
    fi
    ;;
  Linux)
    brew_bin=/home/linuxbrew/.linuxbrew/bin/brew
    step "apt packages"
    # libnspr4, libnss3 and libasound2t64 are what Playwright's Chromium needs
    # to start, for headless screenshots.
    apt_packages=(build-essential procps curl file git zsh libnspr4 libnss3 libasound2t64)
    sudo apt-get update
    # Ubuntu's mirrors sometimes list a package before they serve it, which
    # fails with a 404. A second try after a fresh update usually gets it.
    if ! sudo apt-get install -y "${apt_packages[@]}"; then
      sleep 10
      sudo apt-get update
      sudo apt-get install -y --fix-missing "${apt_packages[@]}"
    fi
    ;;
  *)
    echo "Unsupported system: $os" >&2
    exit 1
    ;;
esac

step "Homebrew"
# Homebrew belongs to the account that installed it. On a shared machine, such
# as a CI box with a non-admin build account, every install from another account
# fails. So stop here, before anything in this account's home is changed.
brew_prefix="$(dirname "$(dirname "$brew_bin")")"
if [ -x "$brew_bin" ] && [ ! -w "$brew_prefix/Cellar" ]; then
  echo "Homebrew at $brew_prefix belongs to $(stat -f %Su "$brew_prefix" 2>/dev/null || stat -c %U "$brew_prefix") and $(id -un) can't write to it." >&2
  echo "Run this from that account, or not on this machine. Nothing has been changed." >&2
  exit 1
fi
if [ ! -x "$brew_bin" ]; then
  NONINTERACTIVE=1 /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
fi
eval "$("$brew_bin" shellenv)"
# Install what's missing and upgrade nothing, here or as a side effect of an
# install. On han the CI runners build with this same Homebrew, so an upgrade
# would change what CI builds with. Upgrading is a separate `brew upgrade`.
export HOMEBREW_BUNDLE_NO_UPGRADE=1 HOMEBREW_NO_INSTALL_UPGRADE=1 HOMEBREW_NO_INSTALLED_DEPENDENTS_CHECK=1

# Linked before anything is cloned or built, so git already has the gh
# credential helper when the GitHub login and the clones need it.
step "Config links"
"$repo/install.sh"

step "GitHub login"
brew list gh >/dev/null 2>&1 || brew install gh
if ! gh auth status >/dev/null 2>&1; then
  gh auth login --git-protocol https --web
fi

step "oh-my-zsh"
if [ ! -d "$HOME/.oh-my-zsh" ]; then
  RUNZSH=no KEEP_ZSHRC=yes CHSH=no sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" "" --unattended
fi
if [ "$os" = Linux ] && [ "$(getent passwd "$(id -un)" | cut -d: -f7)" != "$(command -v zsh)" ]; then
  sudo chsh -s "$(command -v zsh)" "$(id -un)"
fi

# The Brewfile's cargo, uv and npm lines need these three on PATH first.
step "Rust"
if [ ! -x "$HOME/.cargo/bin/rustup" ]; then
  curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --no-modify-path
fi
export PATH="$HOME/.cargo/bin:$PATH"
# rust-analyzer reads the standard library's source from rust-src.
rustup component add rust-src

step "uv"
if [ ! -x "$HOME/.local/bin/uv" ]; then
  curl -LsSf https://astral.sh/uv/install.sh | env INSTALLER_NO_MODIFY_PATH=1 sh
fi
export PATH="$HOME/.local/bin:$PATH"
uv self update || echo "uv self update failed; carrying on with $(uv --version)"

step "Python (uv)"
# The newest stable Python, as python and python3 in ~/.local/bin, which comes
# before the system's on PATH. A re-run moves it to the newest patch release.
# --default is still experimental in uv; the preview flag says we know.
uv python install --default --upgrade --preview-features python-install-default

step "Node (nvm) and npm packages"
export NVM_DIR="$HOME/.nvm"
if [ ! -s "$NVM_DIR/nvm.sh" ]; then
  curl -fsSL https://raw.githubusercontent.com/nvm-sh/nvm/master/install.sh | PROFILE=/dev/null bash
fi
# nvm.sh trips set -u.
set +u
# shellcheck source=/dev/null
. "$NVM_DIR/nvm.sh"
nvm install --lts
set -u
# nvm leaves its folder where it already was on the PATH, and a login shell
# has it there already, behind the Homebrew folder shellenv just put first.
# Homebrew's node and npm would then win, and install into Homebrew's folder.
export PATH="$NVM_BIN:$PATH"
# Installed here, not in the Brewfile: brew bundle runs npm without nvm's
# folder on the PATH, so nvm's npm can't find node, and brew bundle still
# reports success. Installed if missing, never upgraded, like the Brewfile.
npm_packages=(@openai/codex corepack)
for package in "${npm_packages[@]}"; do
  npm ls --global --depth=0 "$package" >/dev/null 2>&1 || npm install --global "$package"
done

step "Brewfile"
brew bundle --file="$repo/Brewfile"

step "dev-flow's linters"
# dev-flow's quality gate fails without oxlint and prettier. They're pinned to
# the versions its CI installs (coho-dev/dev-flow's
# .github/actions/linters/action.yml), and a machine with another version gets
# the pinned one.
#
# They're installed with Homebrew's npm, not nvm's. When `nvm install --lts`
# above moves to a new Node, packages installed under nvm stay behind with the
# old one. A shell opened before the move keeps the old Node on its PATH, so it
# has no linters. Homebrew's folder is on every shell's PATH whichever Node it
# has, including a non-interactive `ssh host '...'`, which never loads nvm.
# han's runners install the same two the same way.
linters=(oxlint@1.77.0 prettier@3.9.6)
for package in "${linters[@]}"; do
  "$brew_prefix/bin/npm" ls --global --depth=0 "$package" >/dev/null 2>&1 \
    || "$brew_prefix/bin/npm" install --global "$package"
done
# An older bootstrap installed them under nvm's Node. nvm's folder comes first
# on the PATH, so a copy there would hide the pinned one once the pins move.
for package in oxlint prettier; do
  if npm ls --global --depth=0 "$package" >/dev/null 2>&1; then
    npm uninstall --global "$package"
  fi
done

step "Rex"
# Rex holds the terminal sessions, here and on every host the laptop drives.
# On a Mac it comes with Rex.app, which has no Homebrew cask, so it's installed
# by hand. A Mac reached only over SSH, like han, needs nothing more: the first
# connection starts the account's server from the app.
# On Linux it goes into ~/.local/bin without sudo, with a server that starts at
# boot. Installed if missing, never upgraded, like the Brewfile.
if [ "$os" = Darwin ]; then
  rex="/Applications/Rex.app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex"
  if [ ! -x "$rex" ]; then
    echo "Rex.app isn't in /Applications. Install it from"
    echo "https://www.superlogical.com/rex/docs/installation, then run this again."
    exit 1
  fi
else
  rex="$HOME/.local/bin/rex"
  if [ ! -x "$rex" ]; then
    curl -fsSL https://pkgs.superlogical.com/rex/install.sh | sh -s -- --user
  fi
fi
# Rex's skill, and its hooks that tell Claude Code and Codex which Rex pane
# they're in. Rex writes and updates them itself, so they aren't kept here.
"$rex" skill setup --agent claude --agent codex

# herdr held the sessions before Rex. Its hooks would fail once it's gone, so
# they come out first. Stopping its server ends any session still in it.
if command -v herdr >/dev/null 2>&1; then
  step "Removing herdr"
  for agent in claude codex; do
    herdr integration uninstall "$agent" || true
  done
  herdr server stop || true
  if brew list herdr >/dev/null 2>&1; then
    brew uninstall herdr
  fi
  rm -f "$HOME/.local/bin/herdr"
fi
rm -rf "$HOME/.config/herdr"

# On a Mac these come from the Brewfile as apps.
if [ "$os" = Linux ]; then
  # Under WSL, Tailscale runs on Windows and WSL shares its network, so a copy
  # in here would only fight it over routes and DNS.
  if grep -qi microsoft /proc/version; then
    step "Docker (WSL: Tailscale belongs on the Windows side)"
  else
    step "Docker and Tailscale"
  fi
  if ! command -v docker >/dev/null 2>&1; then
    curl -fsSL https://get.docker.com | sudo sh
    sudo usermod -aG docker "$(id -un)"
  fi
  if ! grep -qi microsoft /proc/version && ! command -v tailscale >/dev/null 2>&1; then
    curl -fsSL https://tailscale.com/install.sh | sh
  fi
fi

step "Repos"
# A failed clone is listed and doesn't stop the rest of the setup.
"$repo/clone-repos.sh" || true

cat <<'EOF'

Left for you to do by hand:
  - Put secrets in ~/.zshrc.local (for example: export GEMINI_API_KEY=...).
  - Copy or create ~/.ssh keys if you use SSH for anything.
  - Sign in to Docker, Tailscale (sudo tailscale up on Linux), fly
    (flyctl auth login) and Claude Code.
Open a new terminal to load the shell config. On Linux, log out and back in
so the new default shell and the docker group take effect.
EOF
