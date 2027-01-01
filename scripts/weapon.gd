class_name Weapon
extends RefCounted
## Eine Waffe aus fünf Werten. Alles andere (Trägheit, Wucht, Aussehen)
## ergibt sich daraus. Das Schwert ist der Maßstab, bei ihm sind alle Faktoren 1.
## Die Energieklinge ist der Sonderfall: Sie geht ohne Widerstand durch Gegner und Waffen.

const PRESETS := {
	#                Länge  Gewicht  Schwerpunkt  Schärfe
	"Schwert":      [1.0,   1.3,     0.35,        0.8],
	"Messer":       [0.35,  0.4,     0.2,         1.0],
	"Lanze":        [2.0,   2.0,     0.35,        0.6],
	"Streitkolben": [0.75,  2.2,     0.8,         0.0],
	"Energieklinge": [1.05, 0.7,     0.15,        1.0],
}
const ENERGY := "Energieklinge"
const ENEMY_KINDS := 4          ## nur die ersten bekommen auch Gegner
const LIMITS := [[0.25, 2.5], [0.2, 5.0], [0.0, 1.0], [0.0, 1.0], [0.5, 3.0], [0.0, 1.0]]
const PLAYER_SPEED := 1.5       ## Tempo, mit dem Spieler anfangen. Gegner haben 1.0.
const CAN_CUT := 0.4            ## ab dieser Schärfe lassen sich Körperteile abtrennen

var length := 1.0               ## m ab der Hand
var weight := 1.3               ## kg
var balance := 0.35             ## 0 = Gewicht an der Hand, 1 = an der Spitze
var sharp := 0.8                ## 0 = stumpf, 1 = rasiermesserscharf
var speed := 1.0                ## Tempo, reine Gefühlssache: ändert den Schaden nicht
var energy := false             ## Energieklinge

# Abgeleitet
var pull := 1.0                 ## Faktor: wie stark sie der Maus folgt
var damp := 1.0
var accel := 1.0
var max_speed := 10.0           ## rad/s
var sluggish := 1.0             ## Trägheit im Vergleich zum Schwert
var impact := 1.0               ## Masse hinter dem Treffer im Vergleich zum Schwert
var damage := 1.0
var keep := 0.9                 ## Wucht, die nach einem Treffer für den nächsten Gegner bleibt
var knock := 1.0                ## stumpfe Waffen werfen stärker um
var min_speed := 4.0            ## langsamere Berührungen tun nichts


static func preset(key: String, tempo := 1.0) -> Weapon:
	return from_array(PRESETS[key] + [tempo, 1.0 if key == ENERGY else 0.0])


## Nimmt auch fehlerhafte Werte aus dem Netz an und begrenzt sie.
static func from_array(a: Array) -> Weapon:
	var v := [1.0, 1.3, 0.35, 0.8, 1.0, 0.0]
	for i in mini(a.size(), LIMITS.size()):
		if (a[i] is float or a[i] is int) and is_finite(a[i]):
			v[i] = clampf(a[i], LIMITS[i][0], LIMITS[i][1])
	var w := Weapon.new()
	w.length = v[0]
	w.weight = v[1]
	w.balance = v[2]
	w.sharp = v[3]
	w.speed = v[4]
	w.energy = v[5] > 0.5
	w._derive()
	return w


func to_array() -> Array:
	return [length, weight, balance, sharp, speed, 1.0 if energy else 0.0]


func _derive() -> void:
	# Trägheit: Der feste Anteil sind die Arme.
	sluggish = (0.25 + weight * length * length * (0.08 + balance * balance)) / 0.5132
	pull = speed * speed / sluggish
	damp = speed * pow(sluggish, -0.6)
	accel = speed * speed / sluggish
	max_speed = speed * 10.0 * pow(sluggish, -0.25)
	impact = weight * (0.4 + balance * 1.7) / 1.2935
	damage = lerpf(pow(impact, 0.7), pow(impact, 0.25), sharp)
	keep = 1.0 if energy else lerpf(0.1, 1.0, sqrt(sharp))
	knock = 1.0 + maxf(0.8 - sharp, 0.0) * 1.6
	min_speed = lerpf(5.0, 3.75, sharp)


## Abstand der hinteren Hand
func hand_gap() -> float:
	return clampf(length * 0.18, 0.12, 0.36)
