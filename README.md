# mac-kickstart

Een lichtgewicht en inspecteerbaar setup-script voor een nieuwe MacBook. Met één commando worden macOS-updates geïnstalleerd, Homebrew ingericht, onmisbare software via een `Brewfile` binnengehaald en veelgebruikte systeeminstellingen toegepast.

## Inhoud van deze repository

* `macbook-setup.sh` — Hoofdscript voor de eerste installatie en latere updates (`--update`).
* `Brewfile` — Overzicht van alle CLI-tools, desktop-apps (casks) en optionele Mac App Store-apps.
* `README.md` — Documentatie en gebruiksinstructies.

## Snel starten (1 commando)

Open **Terminal** op de nieuwe MacBook en voer het volgende commando uit:

```bash
curl -fsSL [https://raw.githubusercontent.com/charlesderidder/mac-kickstart/main/macbook-setup.sh](https://raw.githubusercontent.com/charlesderidder/mac-kickstart/main/macbook-setup.sh) | bash


```

Updaten: te gebruiken als de installatie is uitgevoerd

```bash
curl -fsSL [./macbook-setup.sh --update](./macbook-setup.sh --update) | bash