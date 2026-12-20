# mac-kickstart

Een lichtgewicht en inspecteerbaar setup- en onderhoudsscript voor een MacBook. Met één commando worden macOS-updates geïnstalleerd, Homebrew ingericht, optionele software interactief binnengehaald en veelgebruikte systeeminstellingen toegepast. Na de eerste keer opent het script automatisch een overzichtelijk onderhoudsmenu.

## Inhoud van deze repository

* `macbook-setup.sh` — Hoofdscript met geïntegreerde softwarelijst, eerste-keer-setup en onderhoudsmenu.
* `README.md` — Documentatie, gebruiksinstructies en de volledige broncode van het script.

---

## Snel starten (1 commando)

Open **Terminal** op de MacBook en voer het volgende commando uit:

```bash
curl -fsSL https://raw.githubusercontent.com/charlesderidder/mac-kickstart/main/macbook-setup.sh | bash
```

> **Let op:** Bekijk `macbook-setup.sh` (of de broncode verderop in dit bestand) altijd eerst even voordat je een script direct uitvoert.

### Directe onderhoudscommando's

Je kunt ook direct een specifieke actie aanroepen zonder door het menu te gaan:

* **Alleen updaten:**
  ```bash
  curl -fsSL https://raw.githubusercontent.com/charlesderidder/mac-kickstart/main/macbook-setup.sh | bash -s -- --update
  ```
* **Alleen opschonen:**
  ```bash
  curl -fsSL https://raw.githubusercontent.com/charlesderidder/mac-kickstart/main/macbook-setup.sh | bash -s -- --clean
  ```
* **Alles in één keer (updaten + opschonen):**
  ```bash
  curl -fsSL https://raw.githubusercontent.com/charlesderidder/mac-kickstart/main/macbook-setup.sh | bash -s -- --maintain
  ```

---

## Lokaal uitvoeren

```bash
git clone https://github.com/charlesderidder/mac-kickstart.git
cd mac-kickstart
chmod +x macbook-setup.sh
./macbook-setup.sh
```

Ook lokaal werken de directe vlaggen (`./macbook-setup.sh --update`, `--clean` of `--maintain`).

---

## Wat doet het script?

### Eerste keer (automatische setup)
Bij de eerste run controleert het script of `~/.config/mac-kickstart/setup_done` bestaat. Zo niet, dan vraagt het stap voor stap of je:
1. **macOS-updates** wilt installeren via `softwareupdate`.
2. **Software** wilt selecteren en installeren (eerst worden Xcode Command Line Tools en Homebrew gecontroleerd/geïnstalleerd).
3. **Basis macOS-voorkeuren** wilt toepassen (Finder bestandsextensies/padbalk, Dock autohide zonder recente apps, herhaalde toetsaanslagen aan).

### Elke volgende keer (interactief menu)
Na de eerste run start het script direct het **mac-kickstart Menu**:
1. **Volledig onderhoud** (updates + opschonen + vrije schijfruimte)
2. **Alleen updaten** (macOS, Homebrew & Mac App Store via `mas`)
3. **Alleen opschonen** (prullenbak, Homebrew-cache, optioneel oude `.dmg`-bestanden en gebruikerscaches, DNS-flush & Quick Look reset)
4. **Software selecteren & installeren**
5. **Basis macOS-voorkeuren toepassen**
6. **Afsluiten**

---

## Volledige script: `macbook-setup.sh`

Dit is de complete inhoud van `macbook-setup.sh`. Je kunt dit kopiëren en opslaan als `macbook-setup.sh` in de root van je repository (of lokaal uitvoeren met `chmod +x macbook-setup.sh && ./macbook-setup.sh`).

```bash
#!/usr/bin/env bash
set -euo pipefail

CONFIG_DIR="${HOME}/.config/mac-kickstart"
MARKER_FILE="${CONFIG_DIR}/setup_done"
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

  # Prullenbak legen
  if ask_yes_no "Prullenbak (~/.Trash) definitief legen?" "j"; then
    rm -rf "${HOME}/.Trash/"* 2>/dev/null || true
    echo "Prullenbak geleegd."
  fi

  # Oude Homebrew-downloads en caches
  load_brew_env
  if command -v brew >/dev/null 2>&1; then
    log "Homebrew-cache en oude versies opruimen..."
    brew cleanup --prune=all || true
    brew doctor || true
  fi

  # Oude .dmg-installers in Downloads opruimen (optioneel)
  if ask_yes_no "Oude .dmg-bestanden (>30 dagen) uit Downloads verwijderen?" "n"; then
    find "${HOME}/Downloads" -maxdepth 1 -type f -name "*.dmg" -mtime +30 -print -delete 2>/dev/null || true
    echo "Oude .dmg-bestanden opgeruimd."
  fi

  # Gebruikerscaches (veilige opschoning van losse cache-mappen)
  if ask_yes_no "Gebruikerscaches (~/Library/Caches) opruimen? (apps bouwen dit zelf weer op)" "n"; then
    rm -rf "${HOME}/Library/Caches/"* 2>/dev/null || true
    echo "Gebruikerscaches opgeruimd."
  fi

  # DNS-cache en Quick Look resetten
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

  mkdir -p "$CONFIG_DIR"
  date '+%Y-%m-%d %H:%M:%S' > "$MARKER_FILE"
  log "Eerste setup afgerond en opgeslagen. Volgende keer start direct het menu."
}

show_menu() {
  while true; do
    echo ""
    echo "======================================"
    echo "          mac-kickstart Menu          "
    echo "======================================"
    echo "1) Volledig onderhoud (updates + opschonen)"
    echo "2) Alleen updaten (macOS, Homebrew & App Store)"
    echo "3) Alleen opschonen (prullenbak, caches, DNS)"
    echo "4) Software selecteren & installeren"
    echo "5) Basis macOS-voorkeuren toepassen"
    echo "6) Afsluiten"
    echo "--------------------------------------"
    printf "Maak een keuze [1-6]: " > /dev/tty
    read -r choice < /dev/tty || choice="6"

    case "$choice" in
      1) full_maintenance ;;
      2) update_system ;;
      3) clean_system ;;
      4) install_software_interactive ;;
      5) apply_macos_defaults ;;
      6) log "Afgesloten."; exit 0 ;;
      *) echo "Ongeldige keuze, kies 1 t/m 6." ;;
    esac
  done
}

# Directe vlaggen ondersteunen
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

# Eerste keer -> automatische vragen, daarna -> menu
if [[ ! -f "$MARKER_FILE" ]]; then
  run_first_time_setup
else
  show_menu
fi
```

---

## Testen vóór gebruik

1. **Controleren of het script op GitHub bereikbaar is:**
   ```bash
   curl -sI https://raw.githubusercontent.com/charlesderidder/mac-kickstart/main/macbook-setup.sh | head -n 1
   ```
2. **Syntax-check uitvoeren zonder het script te draaien:**
   ```bash
   curl -fsSL https://raw.githubusercontent.com/charlesderidder/mac-kickstart/main/macbook-setup.sh | bash -n
   ```

## Aandachtspunten

* Bij de eerste run en bij systeemupdates/DNS-flush vraagt macOS om je beheerderswachtwoord voor `sudo`.
* Als de Xcode Command Line Tools nog geïnstalleerd moeten worden, rond eerst de dialoog af en voer het commando daarna opnieuw uit.
* Voor Mac App Store-apps (`mas`) moet je vooraf ingelogd zijn in de App Store.
* Wil je de eerste-keer-vragen nogmaals forceren? Verwijder dan het markeerbestand:
  ```bash
  rm -f ~/.config/mac-kickstart/setup_done
  ```

## Licentie

MIT