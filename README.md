# Schwertspiel

Kleiner Schwertkampf mit Strichmännchen. Die Maus führt die Schwertspitze.

**Starten:** `project.godot` in Godot 4 importieren, F5 drücken.

| Eingabe | Wirkung |
|---|---|
| Maus | Waffe führen |
| Linksklick (Angriff) | Stich auf den Zielpunkt. Tote auf der Klinge zur Seite ziehen schneidet sie frei |
| Linksklick (Block) | Wegstoßen. Genau in einen Schlag hinein öffnet die Deckung des Gegners |
| Maus im Block | schiebt die Deckung. Links wechselt die Waffe in die linke Hand. Stiche werden weggelenkt, wenn die Waffe ungefähr richtig steht |
| Rechtsklick | wechselt zwischen Angriffshaltung und Blockhaltung |
| Mausrad | Ziel wechseln |
| Mittlere Maustaste halten | umsehen, Loslassen visiert die Bildmitte an |
| F11 | Vollbild |
| WASD, Umschalt | laufen, rennen |
| Tab | Einstellungen, mit "Werte kopieren" |
| 1 bis 5 | Schwert, Messer, Lanze, Streitkolben, Energieklinge (schneidet durch alles, auch durch Waffen) |
| T | Rüstung: keine, leichte, schwere |
| F | nur Arena: Schrotflinte, ein Schuss für je 6 eigene Siege |
| Q | Gegner-Fokus an/aus |
| Esc / R | Menü / neu starten (nur Host) |

## Zerstörungslabor
Im Hauptmenü. Nur Einzelspieler. **Tab** öffnet das Menü: direkt in jedes Fluggerät einsteigen,
Killstreaks, Level-Editor, Aufbau, Verteidigung, Regler.

| Zu Fuß | |
|---|---|
| WASD, Umschalt, Leertaste | laufen, rennen, springen |
| 1 bis 0, Mausrad | Waffe (13 Stück) |
| Linksklick, Rechtsklick | schießen, zielen |
| V | Ich-Sicht |
| T | Visier wechseln: ohne, Red Dot, ACOG 4x, Zielfernrohr (Mausrad beim Zielen: Zoom) |
| E | in ein Fluggerät einsteigen (stehen hinter dem Start) |
| M, N | Cruise Missile, AC-130 |
| F | freie Kamera mit Explosion, Katapult, Gatling, Trebuchet |
| X, R, B, H | Zeitlupe, neu aufstellen, Aufbau wechseln, Text aus |

| Im Fluggerät | |
|---|---|
| Maus | Nase und Rollen, beim Helikopter neigen, bei der Drohne drehen |
| W/S, A/D | Flugzeuge: Schub und Seitenruder. Helikopter: steigen/sinken und drehen. Drohne: fliegen |
| Leertaste, Strg | Drohne und Helikopter-Schütze: hoch, runter |
| Links-, Rechtsklick | Waffe 1 und 2, als Schütze feuern und heranzoomen |
| C | Platz wechseln. Als Schütze fliegt es allein weiter |
| T | Wärmebild (nur Schütze) |
| G | Regler fürs Flugverhalten. Es wird weitergeflogen, gelenkt wird dabei mit den Pfeiltasten |
| V, E | Cockpit, aussteigen (in der Luft mit Fallschirm) |

**Verteidigung:** Wellen rücken auf die Fahne vor und hacken sich durch Mauern.
60 besiegte Gegner bringen eine Cruise Missile, 200 eine AC-130.

**Level-Editor:** Mauern von A nach B ziehen, Turm, Tor, Haus, Gegnergruppe, Notiz.
Speichert von selbst in `level.json` (unter Linux `~/.local/share/godot/app_userdata/Schwertspiel/`).
"Als Text kopieren" legt das Level in die Zwischenablage.

## Modi
Oben im Hauptmenü auswählen, dann "Allein spielen" oder "Koop hosten". Im Koop wählt der Host
für alle und kann mit **Esc** oder **Tab** auch mittendrin wechseln. Mit dem Regler "Einstieg" beginnt man
bei einer späteren Runde, Welle, einem späteren Lager oder einer späteren Basis. Alles ist eine erste Fassung zum Ausprobieren.

- **Freier Kampf:** wie bisher.
- **Arena:** Sind alle Gegner besiegt, kommt die nächste Runde, mal mit vielen leichten, mal mit wenigen starken Gegnern.
  Danach gibt es etwas Leben zurück, und Gefallene sind wieder dabei. Fallen alle, geht es wieder beim Einstieg los.
- **Verteidigung:** wie im Labor, alle Waffen und Fluggeräte sind frei. Cruise Missile und AC-130 verdient man sich gemeinsam.
  Spieler gehen durch das eigene Tor hindurch, Gegner müssen es aufhacken.
- **Belagerung:** Jeder steuert eine Waffe auf dem Hügel: Katapult, Trebuchet, Mörser oder Haubitze (**1 bis 4** oder Mausrad).
  Maus: zielen, Linksklick: schießen. **Q** wechselt die Zielhilfe (keine, Punkt, von oben), **C** schaltet die Flugkamera an.
  Das Lager am Hang gegenüber wehrt sich: erst Bogenschützen, dann Katapulte, ab Lager 3 Kanonen. Sie schießen sich ein.
  Geschafft ist es, wenn alle Gebäude und Geschütze zerstört sind.
- **Helikopter-Mission:** Einer fliegt, der andere schießt, **C** tauscht die Plätze. Roter Rauch zeigt die Basis.
  Ringsum stehen Nester mit Raketenwerfern, die nach und nach feuern und immer besser treffen.
  Ist die Basis zerstört, kommt eine größere.

Treffer werden in Belagerung und Helikopter-Mission vorerst nur gezählt, verlieren kann man dort nicht.

## Koop
Einer klickt auf "Koop hosten", die anderen tragen seine Adresse ein und klicken
auf "Koop beitreten". Port: **24555 UDP**, muss beim Host freigegeben sein.
Bis zu 6 Spieler, Einsteigen geht jederzeit. Alle brauchen dieselbe Version.

## Aufbau
- `scripts/fighter.gd`: Figur, Schwert, Wackeln, Umfallen. **Stellschrauben stehen ganz oben.**
- `scripts/combat.gd`: Treffer, Schaden, Paraden
- `scripts/weapon.gd`: Waffenwerte. **Neue Waffen kommen in `PRESETS`.**
- `scripts/settings.gd`: **alle einstellbaren Werte und ihre Standards**
- `scripts/tuning_panel.gd`: Tab-Menü
- `scripts/targeting.gd`: Arten des Anvisierens
- `scripts/director.gd`: wer von den Gegnern angreift und wo die anderen warten
- `scripts/trail.gd`: Schweif der Klinge
- `scripts/ragdoll.gd`: Umfallen und Zerteilen
- `scripts/parts.gd`: sichtbare Teile
- `scripts/player_brain.gd`, `scripts/ai_brain.gd`: Steuerung durch Spieler bzw. KI
- `scripts/main.gd`: Runden, Kamera, Anzeige
- `scripts/net.gd`: Verbindung und Nachrichten
- `scripts/arena.gd`: Regeln der Arena (**wer in welcher Runde kommt, Leben, Waffen**)
- `scripts/lab_mission.gd`: Belagerung und Helikopter-Mission (**Stellschrauben stehen ganz oben**)
- `scripts/lab_catapult.gd`: Belagerungswaffen, Zielhilfen, Flugkamera (**Werte in `KINDS`**)
- `scripts/lab_land.gd`: Tal und Hang der Belagerung. Dieselbe Formel steht in `lab/gelaende.gdshaderinc`, immer beide ändern.
- `scripts/lab_koop.gd`: Koop für das Labor, `scripts/lab_mate.gd`: wie man Mitspieler sieht
- `scripts/menu.gd`: Menü und späterer Einstieg (**Grenzen in `ENTRIES`**)
- `scripts/overlay.gd`: Zielmarken
- `scripts/sfx.gd`: Geräusche und Partikel
- `scripts/lab.gd`, `scripts/lab_*.gd`, `lab/`: Zerstörungslabor. Teile, Staub und Rauch rechnet die Grafikkarte.
- `scripts/lab_plan.gd` baut die Gebäude, `lab_bau.gd` prüft den Halt, `lab_lump.gd` sind fallende Brocken.
- `scripts/lab_control.gd`: Grundlage für alles, was man im Labor steuert. `lab_player.gd` Figur, `lab_craft.gd` Fluggeräte
  (**Werte in `SPECS`**), `lab_tune.gd` und `lab_tune_panel.gd` Regler fürs Flugverhalten (gespeichert in `flug.cfg`), `lab_gunship.gd` AC-130, `lab_missile.gd` Cruise Missile, `lab_editor.gd` Editor
- `scripts/lab_guns.gd`: Bodenwaffen (**Tabelle `GUNS`**), `lab_waves.gd`: Verteidigung, `lab_world.gd`: Landschaft
- `tests/labor.gd`, `tests/arsenal.gd`: Selbsttests des Labors, `tests/alle.sh`: alle zusammen
- `tests/smoke.gd`, `tests/netztest.py`: Selbsttests
- `tests/modi_allein.gd`, `tests/neues.gd`, `tests/moditest.py`: Selbsttests der Modi, allein, im Einzelnen und zu zweit

Bei jeder Änderung am Netzwerk oder Kampf `config/version` in `project.godot` erhöhen.

## Nächste Schritte
1. Gegnergruppen, Arten des Anvisierens und Schweif ausprobieren, Lieblingswerte übernehmen
2. Die vier Modi im Koop ausprobieren, dann einzeln weiterbauen
3. Kombis zu zweit
