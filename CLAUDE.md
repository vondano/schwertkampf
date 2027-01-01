# Schwertspiel

Nichtkommerzielles Hobbyprojekt: 3D-Schwertkampf in Third Person mit Strichmännchen, zum Spielen mit Freunden. Gefühl wie Half Sword, aber leichter zu steuern.
Godot 4.8, GDScript, Renderer GL Compatibility.

## Wo was liegt

- `README.md`: Steuerung und was jede Datei tut. Zuerst lesen.
- `main.tscn` mit `scripts/main.gd`: normales Spiel mit Koop (bis 6 Spieler, UDP 24555), 120 Ticks pro Sekunde. Startet auch alle Modi.
- Modi: Freier Kampf und Arena laufen in `main.gd`. Verteidigung, Belagerung und Helikopter-Mission sind das Labor mit gesetztem `link`, dann gleicht `lab_koop.gd` alles ab.
- `lab.tscn` mit `scripts/lab*.gd` und Shadern in `lab/`: Zerstörungslabor, der Sandkasten zum Ausprobieren, 60 Ticks. Aus dem Hauptmenü geöffnet nur Einzelspieler.
- `tests/`: Selbsttests.
- **Ideen und Konzepte liegen nicht hier**, sondern im privaten Repo `vondano/obsidian-privat` unter `Spiele/Schwertkampf/IDEEN.md`. Neue Ideen nur dort eintragen, nie in dieses Repo.

## Bauen und testen

`godot` steht für den Pfad zu Godot 4.8. Die Befehle laufen im Projektordner.

```
godot --headless --path . --import          # nach dem Klonen und nach jeder neuen class_name-Datei
bash tests/alle.sh /pfad/zu/godot           # alle Tests, Exit 0 = alles in Ordnung (braucht python3)
godot --headless --path . --fixed-fps 60 -s tests/labor.gd      # einzeln: Labor
godot --headless --path . --fixed-fps 60 -s tests/arsenal.gd    # einzeln: Waffen, Fluggeräte, Editor

mkdir -p export/linux && touch export/.gdignore
godot --headless --path . --export-release Linux export/linux/schwertspiel.x86_64
mkdir -p export/windows
godot --headless --path . --export-release Windows export/windows/schwertspiel.exe
```

Der Export braucht die Exportvorlagen von Godot für Linux und Windows. `export/` und `.godot/` gehören nicht ins Repo.
Bei jeder ausgelieferten Version `config/version` in `project.godot` erhöhen, im Koop brauchen alle dieselbe.

GDScript-Fallen: Bei Werten ohne festen Typ den Typ hinschreiben (`var x: float = ...` statt `:=`), `randfn()` braucht zwei Argumente.

## Arbeitsweise

- Deutsch, kurz, ohne Fachjargon. Immer nur ein Punkt oder eine Frage auf einmal.
- Kleine Schritte. Nichts von selbst dazubauen: Ideen werden erst besprochen und nur auf ausdrücklichen Wunsch gebaut.
- Beim Ideensammeln nicht zu schnell konkret werden.
- Ablauf: Version liefern, Rückmeldung abwarten, dann weiter.
- Versionen für Linux (CachyOS) und Windows. Zum Herunterladen liegen sie bei den GitHub-Releases, die Karte in `vondano/spiele` verweist darauf.
- Spaß vor Realismus, nichts Nerviges, kein Friendly Fire.
- Muss auch auf langsameren Rechnern flüssig laufen.
- Neue Modi zuerst einzeln im Labor ausprobieren.
- Koop: Jeder soll ein direktes Gefühl haben, strenge Gleichheit ist zweitrangig. Der Host rechnet, übertragen wird sparsam, Effekte macht jeder PC selbst. Im Labor rechnet jeder seine eigenen Treffer und meldet sie, den Rest macht der Host.

Vom Nutzer für gut befunden, nicht ungefragt ändern: Mausrad-Zielwechsel, Umsehen mit der mittleren Maustaste, Zielart „Gruppe“, höchstens 3 Angreifer ab 7 Gegnern, Streitkolben bleibt hängen, Stich auf den Mauspunkt, Grundregel fürs Blocken, Effekte im Labor.
