#!/usr/bin/env bash
# Legt die beiden Verknüpfungen auf den Desktop. Nach Änderungen hier noch einmal ausführen.
set -eu
HIER=$(cd "$(dirname "$0")" && pwd)
ZIEL="$HOME/.local/bin"
DESKTOP=$(xdg-user-dir DESKTOP)
mkdir -p "$ZIEL"
install -m 755 "$HIER/schwertspiel-aktuell" "$HIER/schwertkampf-claude" "$ZIEL/"

verknuepfung() { # Datei, Name, Beschreibung, Befehl, Symbol, Kategorie
	printf '[Desktop Entry]\nType=Application\nName=%s\nComment=%s\nExec="%s"\nIcon=%s\nTerminal=false\nCategories=%s;\n' \
		"$2" "$3" "$ZIEL/$4" "$5" "$6" > "$DESKTOP/$1.desktop"
	chmod 755 "$DESKTOP/$1.desktop"
}
verknuepfung schwertspiel-aktuell "Schwertspiel (aktuell)" "Holt die neueste Version und startet sie" schwertspiel-aktuell input-gaming Game
verknuepfung schwertkampf-claude "Schwertkampf mit Claude" "Claude Code im Projektordner, mit Fernzugriff" schwertkampf-claude utilities-terminal Development
