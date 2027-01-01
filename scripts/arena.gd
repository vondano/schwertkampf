class_name Arena
extends RefCounted
## Regeln der Arena: wie viele Gegner kommen, wie viel sie aushalten und womit sie kämpfen.
## **Zum Anpassen der Schwierigkeit reicht diese Datei.** Den Ablauf macht main.gd.

const HEAL := 40.0              ## so viel Leben bekommt man nach jeder geschafften Runde zurück
## Womit die Gegner in der jeweiligen Runde kämpfen. Nach der letzten Zeile bleibt es gemischt.
const WEAPONS := [["Messer"], ["Messer", "Schwert"], ["Schwert"], ["Schwert", "Streitkolben"],
	["Schwert", "Streitkolben", "Lanze"]]


## Diese Modi laufen im normalen Kampf, alle anderen im Labor.
static func in_fight(mode: String) -> bool:
	return mode in ["kampf", "arena"]


static func count(stage: int, players: int) -> int:
	return mini(1 + stage, 8) * maxi(players, 1)


static func health(stage: int) -> float:
	return minf(25.0 + stage * 7.0, 150.0)


## 0 = Anfänger, 1 = deckt fast alles
static func skill(stage: int) -> float:
	return minf(0.2 + stage * 0.07, 0.85)


## Ab Runde 5 werden die Waffen selbst länger, schwerer und schneller.
static func weapon(stage: int) -> Array:
	var kind: String = WEAPONS[mini(stage, WEAPONS.size()) - 1].pick_random()
	var w: Array = Weapon.PRESETS[kind].duplicate()
	var more := clampf((stage - 4) * 0.05, 0.0, 0.3)
	w[0] *= 1.0 + more * 0.6
	w[1] *= 1.0 + more
	return w + [1.0 + more]
