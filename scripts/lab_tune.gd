class_name LabTune
extends RefCounted
## Einstellbares Flugverhalten je Fluggerät. Die Standardwerte stehen in LabCraft.SPECS,
## hier liegt nur, was von Hand verändert wurde. Gespeichert wird von selbst.

const FILE := "user://flug.cfg"
## Schlüssel -> [Beschriftung, kleinster, größter, Schritt]
const DEFS := {
	"nick": ["Nicken: Nase hoch und runter", 0.2, 4.0, 0.05],
	"roll": ["Rollen: seitlich kippen", 0.2, 5.0, 0.05],
	"gier": ["Gieren: Drehen mit A und D", 0.1, 4.0, 0.05],
	"maus": ["Mausempfindlichkeit", 0.2, 3.0, 0.05],
	"traege": ["Trägheit beim Drehen (s)", 0.0, 1.2, 0.02],
	"folgt": ["Flugrichtung folgt der Nase", 0.4, 9.0, 0.1],
	"schub": ["Schub", 0.1, 25.0, 0.05],
	"luft": ["Luftwiderstand", 0.02, 3.0, 0.01],
	"gerade": ["Stellt sich von selbst gerade", 0.0, 4.0, 0.05]}
## Was bei welchem Fluggerät etwas bewirkt
const USED := {
	"heli": ["nick", "roll", "gier", "maus", "traege", "schub", "luft", "gerade"],
	"jet": ["nick", "roll", "gier", "maus", "traege", "folgt", "schub", "luft", "gerade"],
	"doppel": ["nick", "roll", "gier", "maus", "traege", "folgt", "schub", "luft", "gerade"],
	"drache": ["nick", "roll", "gier", "maus", "traege", "folgt", "luft", "gerade"],
	"drohne": ["gier", "maus", "traege", "schub", "luft"]}

static var _own := {}           ## Fluggerät -> {Schlüssel: Wert}
static var _loaded := false


static func standard(kind: String, key: String) -> float:
	var s: Dictionary = LabCraft.SPECS[kind]
	match key:
		"nick": return s.turn.x
		"roll": return s.turn.y
		"gier": return s.turn.z
		"folgt": return s.get("grip", 3.0)
		"schub": return s.get("lift", s.get("accel", 1.0))
		"luft": return s.get("drag", 1.0)
		"gerade": return s.get("level", 0.0)
		"traege": return 0.0
	return 1.0


static func value(kind: String, key: String) -> float:
	if not _loaded:
		_load()
	return _own[kind][key] if _own.has(kind) and _own[kind].has(key) else standard(kind, key)


static func put(kind: String, key: String, v: float) -> void:
	value(kind, key)            # stellt sicher, dass geladen ist
	if not _own.has(kind):
		_own[kind] = {}
	_own[kind][key] = clampf(v, DEFS[key][1], DEFS[key][2])


static func reset(kind: String) -> void:
	_own.erase(kind)
	save()


static func _load() -> void:
	_loaded = true
	var file := ConfigFile.new()
	if not Settings.persist or file.load(FILE) != OK:
		return
	for kind: String in USED:
		for key: String in USED[kind]:
			var v: Variant = file.get_value(kind, key, null)
			if (v is float or v is int) and is_finite(v):
				put(kind, key, v)


static func save() -> void:
	if not Settings.persist:
		return
	var file := ConfigFile.new()
	for kind: String in _own:
		for key: String in _own[kind]:
			file.set_value(kind, key, _own[kind][key])
	file.save(FILE)


## Alle Fluggeräte als Text. Geändertes zeigt auch den alten Wert.
static func as_text() -> String:
	var lines := PackedStringArray(["Schwertspiel %s, mein Flugverhalten:" % Net.version()])
	for kind: String in USED:
		lines.append("[%s]" % LabCraft.SPECS[kind].name)
		for key: String in USED[kind]:
			var now := value(kind, key)
			var old := standard(kind, key)
			lines.append("%s = %s%s" % [key, snappedf(now, 0.01), "" if is_equal_approx(now, old) else "   (Standard %s)" % snappedf(old, 0.01)])
	return "\n".join(lines)
