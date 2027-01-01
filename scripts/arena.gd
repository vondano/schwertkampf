class_name Arena
extends RefCounted
## Regeln der Arena: wer in welcher Runde kommt, was er aushält und womit er kämpft.
## **Zum Anpassen der Schwierigkeit reicht diese Datei.** Den Ablauf macht main.gd.

const HEAL := 40.0              ## so viel Leben bekommt man nach jeder geschafften Runde zurück
const SHELL_KILLS := 6          ## so viele eigene Siege bringen einen Schuss der Schrotflinte
## Arten von Gegnern. skill: 0 = Anfänger, 1 = deckt fast alles. boost: Waffe länger, schwerer und schneller
const KINDS := {
	"leicht": {"hp": 22.0, "skill": 0.15, "boost": 0.0, "color": Color(0.85, 0.42, 0.34), "weapons": ["Messer", "Schwert"]},
	"mittel": {"hp": 45.0, "skill": 0.45, "boost": 0.05, "color": Color(0.72, 0.24, 0.2), "weapons": ["Schwert", "Schwert", "Lanze"]},
	"schwer": {"hp": 90.0, "skill": 0.7, "boost": 0.15, "color": Color(0.45, 0.1, 0.1), "weapons": ["Schwert", "Lanze", "Streitkolben"]},
	"huene": {"hp": 190.0, "skill": 0.85, "boost": 0.3, "color": Color(0.16, 0.07, 0.1), "weapons": ["Streitkolben", "Schwert", "Lanze"]}}
## Wer pro Spieler kommt: [leicht, mittel, schwer, Hüne]. Mal viele, mal wenige dafür starke.
const ROUNDS := [[1, 0, 0, 0], [2, 0, 0, 0], [3, 0, 0, 0], [0, 0, 1, 0], [1, 0, 1, 0], [1, 0, 2, 0], [0, 4, 0, 0], [0, 0, 0, 1],
	[4, 0, 2, 0], [3, 0, 0, 1], [0, 1, 3, 0], [0, 0, 0, 2], [3, 3, 1, 0], [0, 0, 2, 1], [8, 0, 0, 0], [0, 2, 2, 1],
	[0, 0, 0, 3], [4, 4, 0, 0], [0, 0, 5, 0], [2, 2, 2, 2]]
const REPEAT := 8               ## nach der letzten Zeile geht es ab dieser Runde von vorn los, nur stärker
const HARDER := 0.3             ## Zuwachs je Wiederholung


## Diese Modi laufen im normalen Kampf, alle anderen im Labor.
static func in_fight(mode: String) -> bool:
	return mode in ["kampf", "arena"]


## Wie oft die Liste schon durch ist
static func lap(stage: int) -> int:
	return maxi(stage - REPEAT, 0) / (ROUNDS.size() - REPEAT + 1) if stage > ROUNDS.size() else 0


static func row(stage: int) -> Array:
	return ROUNDS[stage - 1] if stage <= ROUNDS.size() else ROUNDS[REPEAT - 1 + (stage - REPEAT) % (ROUNDS.size() - REPEAT + 1)]


## Alle Gegner der Runde: Namen aus KINDS, die Starken stehen vorn
static func squad(stage: int, players: int) -> Array[String]:
	var out: Array[String] = []
	var names: Array = KINDS.keys()
	for k: int in [3, 2, 1, 0]:
		for i: int in int(row(stage)[k]) * maxi(players, 1):
			out.append(names[k])
	return out


static func health(kind: String, stage: int) -> float:
	return KINDS[kind].hp * (1.0 + lap(stage) * HARDER)


static func skill(kind: String, stage: int) -> float:
	return minf(KINDS[kind].skill + lap(stage) * 0.1, 0.95)


static func weapon(kind: String, stage: int) -> Array:
	var w: Array = Weapon.PRESETS[KINDS[kind].weapons.pick_random()].duplicate()
	var more := minf(KINDS[kind].boost + lap(stage) * 0.08, 0.6)
	w[0] *= 1.0 + more * 0.5
	w[1] *= 1.0 + more
	return w + [1.0 + more]
