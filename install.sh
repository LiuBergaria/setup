#!/bin/bash
# Sets up a new Mac: signs in to 1Password and GitHub, downloads the private
# dotfiles repo, and hands over to chezmoi. Safe to run again.
set -euo pipefail
export HOMEBREW_NO_ASK=1  # install without asking to confirm

source_dir="$HOME/.local/share/chezmoi"

if [[ "$(uname -s)" != Darwin ]]; then
  echo "This script is only for macOS." >&2
  exit 1
fi
if [[ ! -t 0 ]]; then
  echo 'Run it like this: /bin/bash -c "$(curl -fsSL <address of install.sh>)"' >&2
  exit 1
fi

if [[ "$(uname -m)" == arm64 ]]; then
  brew=/opt/homebrew/bin/brew
else
  brew=/usr/local/bin/brew
fi

echo "==> Homebrew"
if [[ ! -x "$brew" ]]; then
  # Ask for the password once, keep it valid, then run without questions.
  echo "   Homebrew needs your Mac password."
  sudo -v
  while kill -0 "$$" 2>/dev/null; do sudo -n true 2>/dev/null; sleep 50; done &
  keepalive=$!
  trap 'kill "$keepalive" 2>/dev/null || true' EXIT
  installer="$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
  NONINTERACTIVE=1 /bin/bash -c "$installer"
  kill "$keepalive" 2>/dev/null || true
  wait "$keepalive" 2>/dev/null || true  # keeps bash from printing "Terminated"
fi
eval "$("$brew" shellenv)"

echo "==> Tools needed to start"
brew install chezmoi gh
[[ -d "/Applications/1Password.app" ]] || brew install --cask 1password
if ! gh auth status --hostname github.com >/dev/null 2>&1; then
  echo
  echo "==> 1Password"
  echo "   - Sign in to your account. You'll need it for your GitHub password"
  echo "   - Settings > Security: turn on Touch ID"
  # Skip the "downloaded from the internet" warning if 1Password passes Apple's check.
  if spctl --assess --type execute --verbose=2 "/Applications/1Password.app" 2>&1 | grep -q "source=Notarized Developer ID"; then
    xattr -dr com.apple.quarantine "/Applications/1Password.app" 2>/dev/null || true
  fi
  open -a "1Password"
  read -r -p "   Press Return when done. "

  echo "==> GitHub"
  echo "   The code is copied for you. You can also approve it on your phone at github.com/login/device"
  gh auth login --hostname github.com --git-protocol https --web --clipboard
fi

echo "==> Dotfiles"
if [[ -d "$source_dir/.git" ]]; then
  echo "   Already downloaded."
else
  gh repo clone dotfiles "$source_dir"
fi

chezmoi init --apply
