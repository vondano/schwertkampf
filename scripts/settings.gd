class_name Settings
extends RefCounted
## Alle Werte, die im Tab-Menü einstellbar sind. Eine neue Zeile in DEFS genügt,
## dann erscheint der Regler im Menü und wird gespeichert und mitkopiert.

const FILE := "user://werte.cfg"
const DEFS := [
	# Kategorie, Schlüssel, Name, Standard, [min, max, Schritt] oder Auswahl oder leer (= Schalter)
	["Waffe", "laenge", "Länge (m)", 1.0, [0.25, 2.5, 0.05]],
	["Waffe", "gewicht", "Gewicht (kg)", 1.3, [0.2, 5.0, 0.1]],
	["Waffe", "schwerpunkt", "Schwerpunkt (Hand – Spitze)", 0.35, [0.0, 1.0, 0.05]],
	["Waffe", "schaerfe", "Schärfe (stumpf – scharf)", 0.8, [0.0, 1.0, 0.05]],
	["Waffe", "tempo", "Tempo (träge – flott)", 1.5, [0.5, 3.0, 0.05]],
	["Waffe", "energie", "Energieklinge (schneidet alles)", false, []],
	["Rüstung", "ruestung", "Rüstung (goldener Schein)", 0, ["Keine", "Leichte", "Schwere"]],
	["Gegner", "anzahl", "Gegner pro Spieler", 4, [1, 12, 1]],
	["Gegner", "leben", "Leben", 40, [10, 300, 5]],
	["Gegner", "angreifer_max", "Greifen gleichzeitig an (Automatisch: 2, ab 7 Gegnern 3)", 0, ["Automatisch", "1", "2", "3", "4", "5", "6"]],
	["Gegner", "gegnerwaffe", "Waffe", 0, ["Schwert", "Messer", "Lanze", "Streitkolben", "Wie meine", "Gemischt"]],
	["Gegner", "passiv", "Stehen nur still", false, []],
	["Anvisieren und Kamera", "zielart", "Zielart", 1, ["Automatisch", "Fest", "Freiansicht", "Gruppe"]],
	["Anvisieren und Kamera", "drehtempo", "Drehtempo zum Ziel", 1.0, [0.3, 2.5, 0.1]],
	["Anvisieren und Kamera", "kamera", "Kameraabstand (m)", 3.0, [1.8, 7.0, 0.1]],
	["Schweif", "schweif_art", "Art (Automatisch: scharf Wischer, stumpf Schatten)", 0, ["Automatisch", "Aus", "Wischer", "Schatten", "Beides"]],
	["Schweif", "schweif_staerke", "Intensität", 1.0, [0.1, 2.0, 0.1]],
	["Schweif", "schweif_dauer", "Dauer (s)", 0.12, [0.04, 0.4, 0.02]],
	["Schweif", "schweif_gegner", "Auch bei Gegnern", true, []],
	["Steuerung", "deckhilfe", "Hilfe beim Blocken (keine – viel)", 0.5, [0.0, 1.0, 0.05]],
	["Steuerung", "empfindlichkeit", "Mausempfindlichkeit", 4.2, [0.6, 15.0, 0.2]],
	["Anzeige", "fps", "Bilder pro Sekunde anzeigen", false, []],
]
const WEAPON_KEYS := ["laenge", "gewicht", "schwerpunkt", "schaerfe", "tempo", "energie"]

static var persist := true      ## Tests schalten das ab
static var _values := {}


static func value(key: String) -> Variant:
	if _values.is_empty():
		_load()
	return _values[key]


static func put(key: String, v: Variant) -> void:
	for d: Array in DEFS:
		if d[1] == key:
			value(key)          # stellt sicher, dass geladen ist
			_values[key] = _clean(d, v)


## Bringt einen Wert in den erlaubten Bereich und den richtigen Typ.
static func _clean(d: Array, v: Variant) -> Variant:
	if d[4].is_empty():
		return v if v is bool else d[3]
	if not (v is int or v is float) or not is_finite(v):
		return d[3]
	if d[4][0] is String:
		return clampi(int(v), 0, d[4].size() - 1)
	var x := clampf(v, d[4][0], d[4][1])
	return int(x) if d[3] is int else x


static func reset() -> void:
	for d: Array in DEFS:
		_values[d[1]] = d[3]


static func _load() -> void:
	reset()
	var file := ConfigFile.new()
	if persist and file.load(FILE) == OK:
		for d: Array in DEFS:
			_values[d[1]] = _clean(d, file.get_value("werte", d[1], d[3]))


static func save() -> void:
	if not persist or _values.is_empty():
		return
	var file := ConfigFile.new()
	for key: String in _values:
		file.set_value("werte", key, _values[key])
	file.save(FILE)


## Für die Zwischenablage
static func as_text() -> String:
	var lines := PackedStringArray(["Schwertspiel %s, meine Werte:" % Net.version()])
	var category := ""
	for d: Array in DEFS:
		if d[0] != category:
			category = d[0]
			lines.append("[%s]" % category)
		var v: Variant = value(d[1])
		var shown := str(snappedf(v, 0.01)) if v is float else str(v)
		if not d[4].is_empty() and d[4][0] is String:
			shown = d[4][v]
		elif v is bool:
			shown = "ja" if v else "nein"
		lines.append("%s = %s" % [d[1], shown])
	return "\n".join(lines)


static func weapon() -> Weapon:
	return Weapon.from_array(WEAPON_KEYS.map(func(k: String) -> float: return float(value(k))))


static func put_preset(key: String) -> void:
	for i in 4:
		put(WEAPON_KEYS[i], Weapon.PRESETS[key][i])
	put("energie", key == Weapon.ENERGY)
