#!/usr/bin/env bash
set -euo pipefail

REPO_RAW_URL="https://raw.githubusercontent.com/charlesderidder/mac-kickstart/main"
TMP_BREWFILE=""

cleanup() {
  if [[ -n "$TMP_BREWFILE" && -f "$TMP_BREWFILE" ]]; then
    rm -f "$TMP_BREWFILE"
  fi
}
trap cleanup EXIT

log() {
  printf "\n[%s] %s\n" "$(date '+%H:%M:%S')" "$1"
}

load_brew_env() {
  if [[ -x /opt/homebrew/bin/brew ]]; then
    eval "$(/opt/homebrew/bin/brew shellenv)"
  elif [[ -x /usr/local/bin/brew ]]; then
    eval "$(/usr/local/bin/brew shellenv)"
  fi
}

resolve_brewfile() {
  local script_path="${BASH_SOURCE[0]:-}"
  if [[ -n "$script_path" && -f "$script_path" ]]; then
    local script_dir
    script_dir="$(cd "$(dirname "$script_path")" && pwd)"
    if [[ -f "${script_dir}/Brewfile" ]]; then
      echo "${script_dir}/Brewfile"
      return 0
    fi
  fi

  TMP_BREWFILE="$(mktemp -t Brewfile.XXXXXX)"
  if curl -fsSL "${REPO_RAW_URL}/Brewfile" -o "$TMP_BREWFILE"; then
    echo "$TMP_BREWFILE"
    return 0
  fi

  return 1
}

if [[ "${1:-}" == "--update" ]]; then
  log "macOS-updates controleren en installeren..."
  sudo softwareupdate -i -a || true

  load_brew_env
  if command -v brew >/dev/null 2>&1; then
    log "Homebrew-pakketten en casks bijwerken..."
    brew update
    brew upgrade
    brew cleanup
  fi
  exit 0
fi

log "1. macOS-updates installeren..."
sudo softwareupdate -i -a || true

log "2. Xcode Command Line Tools controleren..."
if ! xcode-select -p >/dev/null 2>&1; then
  xcode-select --install || true
  echo "Rond de Xcode Command Line Tools-dialoog af en voer het commando daarna opnieuw uit."
  exit 1
fi

log "3. Homebrew installeren (indien nog niet aanwezig)..."
if ! command -v brew >/dev/null 2>&1; then
  NONINTERACTIVE=1 /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
fi

load_brew_env

log "4. Software uit Brewfile installeren..."
if BREWFILE="$(resolve_brewfile)"; then
  brew bundle --file="$BREWFILE"
else
  echo "Geen Brewfile gevonden (lokaal of op GitHub); sla bulk-installatie over."
fi

log "5. Basis macOS-voorkeuren toepassen..."
defaults write com.apple.finder AppleShowAllExtensions -bool true
defaults write com.apple.finder ShowPathbar -bool true
defaults write com.apple.finder FXPreferredViewStyle -string "Nlsv"
defaults write com.apple.dock autohide -bool true
defaults write com.apple.dock show-recents -bool false
defaults write NSGlobalDomain ApplePressAndHoldEnabled -bool false

killall Finder >/dev/null 2>&1 || true
killall Dock >/dev/null 2>&1 || true

log "Klaar. Controleer Systeeminstellingen voor herstarts of beveiligingsgoedkeuringen."