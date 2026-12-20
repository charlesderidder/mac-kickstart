#!/usr/bin/env bash
set -euo pipefail

SCRIPT_VERSION="1.1.0"
REPO_RAW_URL="https://raw.githubusercontent.com/charlesderidder/mac-kickstart/main"
SCRIPT_URL="${REPO_RAW_URL}/macbook-setup.sh"

CONFIG_DIR="${HOME}/.config/mac-kickstart"
MARKER_FILE="${CONFIG_DIR}/setup_done"
LOCAL_SCRIPT_PATH="${CONFIG_DIR}/macbook-setup.sh"
UPDATE_BIN_DIR="${HOME}/.local/bin"
UPDATE_CMD_PATH="${UPDATE_BIN_DIR}/update"
TMP_BREWFILE=""
TMP_REMOTE_SCRIPT=""

cleanup() {
  if [[ -n "$TMP_BREWFILE" && -f "$TMP_BREWFILE" ]]; then
    rm -f "$TMP_BREWFILE"
  fi
  if [[ -n "$TMP_REMOTE_SCRIPT" && -f "$TMP_REMOTE_SCRIPT" ]]; then
    rm -f "$TMP_REMOTE_SCRIPT"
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

ask_yes_no() {
  local prompt="$1"
  local default="${2:-n}"
  local reply

  if [[ "$default" == "j" ]]; then
    printf "%s [J/n]: " "$prompt" > /dev/tty
  else
    printf "%s [j/N]: " "$prompt" > /dev/tty
  fi

  read -r reply < /dev/tty || reply=""
  reply="$(printf "%s" "$reply" | tr '[:upper:]' '[:lower:]')"

  if [[ -z "$reply" ]]; then
    reply="$default"
  fi

  [[ "$reply" == "j" || "$reply" == "ja" || "$reply" == "y" || "$reply" == "yes" ]]
}

install_update_command() {
  mkdir -p "$CONFIG_DIR" "$UPDATE_BIN_DIR"

  # Lokale kopie van het huidige script bewaren (of verse downloaden)
  if [[ -n "${BASH_SOURCE[0]:-}" && -f "${BASH_SOURCE[0]}" ]]; then
    cp "${BASH_SOURCE[0]}" "$LOCAL_SCRIPT_PATH"
  else
    curl -fsSL --max-time 10 "$SCRIPT_URL" -o "$LOCAL_SCRIPT_PATH" 2>/dev/null || true
  fi
  chmod +x "$LOCAL_SCRIPT_PATH" 2>/dev/null || true

  cat <<'EOF' > "$UPDATE_CMD_PATH"
#!/usr/bin/env bash
set -euo pipefail
exec /bin/bash "${HOME}/.config/mac-kickstart/macbook-setup.sh" --maintain "$@"
EOF
  chmod +x "$UPDATE_CMD_PATH"

  if [[ ":${PATH}:" != *":${UPDATE_BIN_DIR}:"* ]]; then
    touch "${HOME}/.zshrc"
    if ! grep -q 'HOME/.local/bin' "${HOME}/.zshrc"; then
      printf '\nexport PATH="$HOME/.local/bin:$PATH"\n' >> "${HOME}/.zshrc"
    fi
    export PATH="${UPDATE_BIN_DIR}:${PATH}"
  fi

  log "Commando 'update' geïnstalleerd op ${UPDATE_CMD_PATH}."
}

check_for_script_update() {
  if [[ "${SKIP_SELF_UPDATE:-0}" == "1" ]]; then
    return 0
  fi

  if ! command -v curl >/dev/null 2>&1; then
    return 0
  fi

  TMP_REMOTE_SCRIPT="$(mktemp -t mac-kickstart.XXXXXX)"
  if ! curl -fsSL --connect-timeout 3 --max-time 8 "$SCRIPT_URL" -o "$TMP_REMOTE_SCRIPT" 2>/dev/null; then
    return 0
  fi

  local remote_version
  remote_version="$(sed -n 's/^SCRIPT_VERSION="\([^"]*\)".*/\1/p' "$TMP_REMOTE_SCRIPT" | head -n 1)"

  if [[ -n "$remote_version" && "$remote_version" != "$SCRIPT_VERSION" ]]; then
    log "Nieuwere scriptversie gevonden op GitHub: v${remote_version} (huidig: v${SCRIPT_VERSION})."
    if ask_yes_no "Nieuwe scriptversie downloaden en direct gebruiken?" "j"; then
      mkdir -p "$CONFIG_DIR"
      cp "$TMP_REMOTE_SCRIPT" "$LOCAL_SCRIPT_PATH"
      chmod +x "$LOCAL_SCRIPT_PATH"
      export SKIP_SELF_UPDATE=1
      exec /bin/bash "$LOCAL_SCRIPT_PATH" "$@"
    fi
  fi
}

ensure_xcode() {
  log "Xcode Command Line Tools controleren..."
  if ! xcode-select -p >/dev/null 2>&1; then
    xcode-select --install || true
    echo "Rond de Xcode Command Line Tools-dialoog af en voer het script daarna opnieuw uit."
    exit 1
  fi
}

ensure_homebrew() {
  log "Homebrew controleren..."
  if ! command -v brew >/dev/null 2>&1; then
    NONINTERACTIVE=1 /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
  fi
  load_brew_env
}

update_system() {
  log "macOS-updates controleren en installeren..."
  sudo softwareupdate -i -a || true

  load_brew_env
  if command -v brew >/dev/null 2>&1; then
    log "Homebrew-pakketten en casks bijwerken..."
    brew update
    brew upgrade
    brew cleanup --prune=all
  fi

  if command -v mas >/dev/null 2>&1; then
    log "Mac App Store-apps bijwerken..."
    mas upgrade || true
  fi

  log "Updates afgerond."
}

clean_system() {
  log "Start opschonen van macOS..."

  if ask_yes_no "Prullenbak (~/.Trash) definitief legen?" "j"; then
    rm -rf "${HOME}/.Trash/"* 2>/dev/null || true
    echo "Prullenbak geleegd."
  fi

  load_brew_env
  if command -v brew >/dev/null 2>&1; then
    log "Homebrew-cache en oude versies opruimen..."
    brew cleanup --prune=all || true
    brew doctor || true
  fi

  if ask_yes_no "Oude .dmg-bestanden (>30 dagen) uit Downloads verwijderen?" "n"; then
    find "${HOME}/Downloads" -maxdepth 1 -type f -name "*.dmg" -mtime +30 -print -delete 2>/dev/null || true
    echo "Oude .dmg-bestanden opgeruimd."
  fi

  if ask_yes_no "Gebruikerscaches (~/Library/Caches) opruimen? (apps bouwen dit zelf weer op)" "n"; then
    rm -rf "${HOME}/Library/Caches/"* 2>/dev/null || true
    echo "Gebruikerscaches opgeruimd."
  fi

  log "DNS-cache en Quick Look resetten..."
  sudo dscacheutil -flushcache || true
  sudo killall -HUP mDNSResponder || true
  qlmanage -r >/dev/null 2>&1 || true

  log "Opschonen afgerond."
}

full_maintenance() {
  update_system
  clean_system
  log "Vrije schijfruimte na onderhoud:"
  df -h / | awk 'NR==1 || NR==2'
}

apply_macos_defaults() {
  log "Basis macOS-voorkeuren toepassen..."
  defaults write com.apple.finder AppleShowAllExtensions -bool true
  defaults write com.apple.finder ShowPathbar -bool true
  defaults write com.apple.finder FXPreferredViewStyle -string "Nlsv"
  defaults write com.apple.dock autohide -bool true
  defaults write com.apple.dock show-recents -bool false
  defaults write NSGlobalDomain ApplePressAndHoldEnabled -bool false

  killall Finder >/dev/null 2>&1 || true
  killall Dock >/dev/null 2>&1 || true
  log "macOS-voorkeuren toegepast."
}

install_software_interactive() {
  ensure_xcode
  ensure_homebrew

  TMP_BREWFILE="$(mktemp -t Brewfile.XXXXXX)"
  : > "$TMP_BREWFILE"

  echo ""
  echo "=== Software selecteren ==="
  echo "Kies per onderdeel of je het wilt installeren:"
  echo ""

  if ask_yes_no "CLI-tools (git, mas, jq, ripgrep, ffmpeg, fd, bat, eza, fzf, htop) installeren?" "j"; then
    cat <<'EOF' >> "$TMP_BREWFILE"
brew "git"
brew "mas"
brew "jq"
brew "ripgrep"
brew "ffmpeg"
brew "fd"
brew "bat"
brew "eza"
brew "fzf"
brew "htop"
EOF
  fi

  local apps=(
    "cask|google-chrome|Google Chrome"
    "cask|firefox|Firefox"
    "cask|visual-studio-code|Visual Studio Code"
    "cask|raycast|Raycast"
    "cask|rectangle|Rectangle"
    "cask|alt-tab|AltTab"
    "cask|maccy|Maccy"
    "cask|stats|Stats"
    "cask|iterm2|iTerm2"
    "cask|iina|IINA"
    "cask|keka|Keka"
    "cask|bitwarden|Bitwarden"
    "cask|monitorcontrol|MonitorControl"
    "cask|wireshark|Wireshark"
    "cask|bruno|Bruno"
  )

  for entry in "${apps[@]}"; do
    IFS='|' read -r type pkg label <<< "$entry"
    if ask_yes_no "$label installeren?" "n"; then
      printf '%s "%s"\n' "$type" "$pkg" >> "$TMP_BREWFILE"
    fi
  done

  if [[ -s "$TMP_BREWFILE" ]]; then
    log "Geselecteerde software installeren..."
    brew bundle --file="$TMP_BREWFILE"
    log "Software-installatie voltooid."
  else
    log "Geen software geselecteerd; installatie overgeslagen."
  fi
}

run_first_time_setup() {
  log "Eerste keer gedetecteerd: mac-kickstart setup wordt gestart."

  if ask_yes_no "Wil je eerst macOS-updates controleren en installeren?" "j"; then
    update_system
  fi

  if ask_yes_no "Wil je nu software selecteren en installeren?" "j"; then
    install_software_interactive
  else
    log "Software-installatie overgeslagen. Je kunt dit later altijd vanuit het menu starten."
  fi

  if ask_yes_no "Wil je de basis macOS-voorkeuren toepassen (Finder/Dock)?" "j"; then
    apply_macos_defaults
  fi

  install_update_command
  date '+%Y-%m-%d %H:%M:%S' > "$MARKER_FILE"
  log "Eerste setup afgerond. Je kunt voortaan ook 'update' typen in Terminal."
}

show_menu() {
  while true; do
    echo ""
    echo "======================================"
    echo "      mac-kickstart Menu (v${SCRIPT_VERSION})      "
    echo "======================================"
    echo "1) Volledig onderhoud (updates + opschonen)"
    echo "2) Alleen updaten (macOS, Homebrew & App Store)"
    echo "3) Alleen opschonen (prullenbak, caches, DNS)"
    echo "4) Software selecteren & installeren"
    echo "5) Basis macOS-voorkeuren toepassen"
    echo "6) 'update'-commando opnieuw installeren"
    echo "7) Afsluiten"
    echo "--------------------------------------"
    printf "Maak een keuze [1-7]: " > /dev/tty
    read -r choice < /dev/tty || choice="7"

    case "$choice" in
      1) full_maintenance ;;
      2) update_system ;;
      3) clean_system ;;
      4) install_software_interactive ;;
      5) apply_macos_defaults ;;
      6) install_update_command ;;
      7) log "Afgesloten."; exit 0 ;;
      *) echo "Ongeldige keuze, kies 1 t/m 7." ;;
    esac
  done
}

check_for_script_update "$@"

case "${1:-}" in
  --update)
    update_system
    exit 0
    ;;
  --clean)
    clean_system
    exit 0
    ;;
  --maintain)
    full_maintenance
    exit 0
    ;;
esac

if [[ ! -f "$MARKER_FILE" ]]; then
  run_first_time_setup
else
  show_menu
fi