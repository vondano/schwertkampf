class_name LabEditor
extends LabControl
## Grober Level-Editor: von oben Mauern ziehen, Türme, Tore, Häuser und Gruppen setzen, Notizen schreiben.
## Zinnen, Steine und Besatzung kommen von selbst. Gespeichert wird als lesbarer Text.

const FILE := "user://level.json"
const TOOLS := [["mauer", "Mauer"], ["burgmauer", "Burgmauer"], ["turm", "Turm"], ["tor", "Tor"], ["haus", "Haus"], ["gruppe", "Gegnergruppe"], ["notiz", "Notiz"]]

var parts: Array = []           ## [{"art", "von", "bis", "ort", "tore", "text"}, ...]
var tool := 0
var _from := Vector3.INF
var _center := Vector3(0, 0, -25)
var _high := 75.0
var _ui := PanelContainer.new()
var _note := LineEdit.new()
var _note_at := Vector3.ZERO
var _buttons: Array[Button] = []
var _marks := Node3D.new()
var _line: MeshInstance3D
var _back := 0


func setup(where: Lab) -> void:
	super(where)
	add_child(_marks)
	var mesh := BoxMesh.new()
	_line = Parts.node(self, mesh, lab.paint_of(Color(1, 0.6, 0.1), 1.0))
	_line.hide()
	if FileAccess.file_exists(FILE):
		read(FileAccess.get_file_as_string(FILE))
	_marks.hide()


func build(hud: CanvasLayer) -> void:
	_ui.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_ui.offset_left = 20
	_ui.offset_bottom = -20
	_ui.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var box := VBoxContainer.new()
	_ui.add_child(box)
	var row := HBoxContainer.new()
	box.add_child(row)
	for i in TOOLS.size():
		var b := _button(row, "%d %s" % [i + 1, TOOLS[i][1]], choose.bind(i))
		b.toggle_mode = true
		_buttons.append(b)
	var low := HBoxContainer.new()
	box.add_child(low)
	_button(low, "Ausprobieren", play)
	_button(low, "Als Text kopieren", func() -> void:
		DisplayServer.clipboard_set(text())
		lab.say("Kopiert. Du kannst den Text in den Chat einfügen."))
	_button(low, "Text einfügen", func() -> void:
		if read(DisplayServer.clipboard_get()):
			_changed()
		else:
			lab.say("In der Zwischenablage ist kein Level."))
	_button(low, "Alles löschen", func() -> void:
		parts.clear()
		_changed())
	_note.placeholder_text = "Notiz schreiben, Eingabe zum Speichern"
	_note.custom_minimum_size = Vector2(520, 36)
	_note.hide()
	_note.text_submitted.connect(_write_note)
	box.add_child(_note)
	_ui.hide()
	hud.add_child(_ui)


func _button(row: Container, text_: String, what: Callable) -> Button:
	var b := Button.new()
	b.text = text_
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(what)
	row.add_child(b)
	return b


func enter() -> void:
	_ui.show()
	_marks.show()
	choose(tool)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	lab.edit("defend", false)
	if lab.opt.layout != Lab.OWN:
		_back = lab.opt.layout
		lab.edit("layout", Lab.OWN)


func leave() -> void:
	_ui.hide()
	_marks.hide()
	_line.hide()
	_note.hide()
	_from = Vector3.INF
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func choose(i: int) -> void:
	tool = i
	_from = Vector3.INF
	for k in _buttons.size():
		_buttons[k].set_pressed_no_signal(k == i)


func play() -> void:
	lab.take(lab.player)
	lab.restart()


## Punkt am Boden unter der Maus
func _under_mouse() -> Vector3:
	var mouse := get_viewport().get_mouse_position()
	var from := lab.camera.project_ray_origin(mouse)
	var way := lab.camera.project_ray_normal(mouse)
	return (from + way * (from.y / maxf(-way.y, 0.05))).snapped(Vector3(0.5, 1, 0.5)) * Vector3(1, 0, 1)


func button(which: int, on: bool) -> void:
	if which == MOUSE_BUTTON_LEFT and not lab._panel.visible:
		if on:
			press(_under_mouse())
		elif _from != Vector3.INF:
			release(_under_mouse())
	elif which == MOUSE_BUTTON_RIGHT and on:
		erase(_under_mouse())
	elif which == MOUSE_BUTTON_WHEEL_UP and on:
		_high = maxf(_high * 0.88, 20.0)
	elif which == MOUSE_BUTTON_WHEEL_DOWN and on:
		_high = minf(_high * 1.14, 260.0)


func key(code: Key) -> bool:
	if code >= KEY_1 and code < KEY_1 + TOOLS.size():
		choose(code - KEY_1)
	elif code == KEY_E:
		play()
	else:
		return code == KEY_B or code == KEY_F
	return true


func press(at: Vector3) -> void:
	var what: String = TOOLS[tool][0]
	match what:
		"mauer", "burgmauer":
			_from = at
		"tor":
			_gate(at)
		"notiz":
			_note_at = at
			_note.text = ""
			_note.show()
			_note.grab_focus()
		_:
			parts.append({"art": what, "ort": [at.x, at.z]})
			_changed()


func release(at: Vector3) -> void:
	var from := _from
	_from = Vector3.INF
	_line.hide()
	if from.distance_to(at) < 2.0:
		return
	# Sehr lange Mauern werden in Stücke geteilt.
	var pieces := ceili(from.distance_to(at) / 60.0)
	for i in pieces:
		var a := from.lerp(at, float(i) / pieces)
		var b := from.lerp(at, float(i + 1) / pieces)
		parts.append({"art": TOOLS[tool][0], "von": [a.x, a.z], "bis": [b.x, b.z], "tore": []})
	_changed()


## Ein Tor gehört in die nächste Mauer.
func _gate(at: Vector3) -> void:
	var best := {}
	var near := 5.0
	var spot := 0.0
	for p: Dictionary in parts:
		if p.has("von"):
			var a := Vector2(p.von[0], p.von[1])
			var b := Vector2(p.bis[0], p.bis[1])
			var on := Geometry2D.get_closest_point_to_segment(Vector2(at.x, at.z), a, b)
			var far := on.distance_to(Vector2(at.x, at.z))
			if far < near and a.distance_to(b) > 6.0:
				near = far
				best = p
				spot = clampf(a.distance_to(on), 2.5, a.distance_to(b) - 2.5)
	if best.is_empty():
		lab.say("Ein Tor braucht eine Mauer: direkt auf eine klicken.")
	else:
		best.tore.append(snappedf(spot, 0.1))
		_changed()


func _write_note(words: String) -> void:
	_note.hide()
	_note.release_focus()
	if words.strip_edges() != "":
		parts.append({"art": "notiz", "ort": [_note_at.x, _note_at.z], "text": words.strip_edges()})
		_changed()


func erase(at: Vector3) -> void:
	var best := -1
	var near := 5.0
	for i in parts.size():
		var p: Dictionary = parts[i]
		var here := Vector2(at.x, at.z)
		var far := INF
		if p.has("von"):
			far = Geometry2D.get_closest_point_to_segment(here, Vector2(p.von[0], p.von[1]), Vector2(p.bis[0], p.bis[1])).distance_to(here)
		else:
			far = Vector2(p.ort[0], p.ort[1]).distance_to(here)
		if far < near:
			near = far
			best = i
	if best >= 0:
		parts.remove_at(best)
		_changed()


func _changed() -> void:
	var file := FileAccess.open(FILE, FileAccess.WRITE)
	if file:
		file.store_string(text())
		file.close()
	_show_notes()
	if lab.opt.layout == Lab.OWN:
		lab.restart()


## Jede Zeile ein Teil, damit man es auch von Hand lesen kann
func text() -> String:
	var lines := []
	for p: Dictionary in parts:
		lines.append("  " + JSON.stringify(p))
	return "{\"level\": 1, \"teile\": [\n%s\n]}\n" % ",\n".join(lines)


func read(words: String) -> bool:
	var json := JSON.new()
	if json.parse(words) != OK or not json.data is Dictionary or not json.data.get("teile") is Array:
		return false
	var good := []
	for p: Variant in json.data.teile:
		if p is Dictionary and _valid(p):
			good.append(p)
	parts = good
	_show_notes()
	return true


func _valid(p: Dictionary) -> bool:
	var pair := func(v: Variant) -> bool: return v is Array and v.size() == 2 and v[0] is float and v[1] is float and absf(v[0]) < 1000.0 and absf(v[1]) < 1000.0
	match p.get("art"):
		"mauer", "burgmauer":
			if not (pair.call(p.get("von")) and pair.call(p.get("bis"))):
				return false
			var gates := []
			for g: Variant in p.get("tore") if p.get("tore") is Array else []:
				if g is float:
					gates.append(g)
			p["tore"] = gates
			return Vector2(p.von[0], p.von[1]).distance_to(Vector2(p.bis[0], p.bis[1])) < 200.0
		"turm", "haus", "gruppe":
			return pair.call(p.get("ort"))
		"notiz":
			return pair.call(p.get("ort")) and p.get("text") is String
	return false


## Bauwerke für Lab.restart: [[Bauplan, Ort], ...]
func places() -> Array:
	var out := []
	for p: Dictionary in parts:
		match p.art:
			"mauer", "burgmauer":
				var a := Vector3(p.von[0], 0, p.von[1])
				var b := Vector3(p.bis[0], 0, p.bis[1])
				var way := b - a
				var kind := LabPlan.Kind.WALL if p.art == "mauer" else LabPlan.Kind.CASTLE
				out.append([LabPlan.custom(kind, way.length(), atan2(-way.z, way.x), p.tore), (a + b) * 0.5])
			"turm":
				out.append([LabPlan.Kind.TOWER, Vector3(p.ort[0], 0, p.ort[1])])
			"haus":
				out.append([LabPlan.Kind.HOUSE, Vector3(p.ort[0], 0, p.ort[1])])
	return out


func camps() -> Array:
	var out := []
	for p: Dictionary in parts:
		if p.art == "gruppe":
			out.append(Vector3(p.ort[0], 0, p.ort[1]))
	return out


func _show_notes() -> void:
	for n in _marks.get_children():
		n.queue_free()
	for p: Dictionary in parts:
		if p.art == "notiz":
			var label := Label3D.new()
			label.text = p.text
			label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			label.no_depth_test = true
			label.fixed_size = true
			label.pixel_size = 0.0016
			label.font_size = 26
			label.outline_size = 10
			label.modulate = Color(1, 0.92, 0.4)
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			label.width = 340
			label.position = Vector3(p.ort[0], 3.0, p.ort[1])
			_marks.add_child(label)


func tick(dt: float) -> void:
	if not _note.visible:
		_center += Vector3(axis(KEY_A, KEY_D), 0, axis(KEY_W, KEY_S)) * _high * 0.9 * dt
		_center = _center.clamp(Vector3(-600, 0, -800), Vector3(600, 0, 600))
	var cam := lab.camera
	cam.position = _center + Vector3(0, _high, _high * 0.45)
	cam.basis = Basis.looking_at(_center - cam.position)
	if _from != Vector3.INF:
		var to := _under_mouse()
		var way := to - _from
		_line.visible = way.length() > 0.5
		if _line.visible:
			_line.position = (_from + to) * 0.5 + Vector3.UP * 0.5
			_line.basis = Basis(Vector3.UP, atan2(-way.z, way.x)) * Basis.from_scale(Vector3(way.length(), 1.0, 0.8))


func info() -> String:
	return "Level-Editor: %s\n1 bis 7: Baustein   Linksklick: setzen, Mauern von A nach B ziehen   Rechtsklick: löschen\nWASD: verschieben   Mausrad: Höhe   E: ausprobieren\nZinnen, Tore und Besatzung kommen von selbst. Mit Notizen beschreibst du, was dort hin soll." % TOOLS[tool][1]


func sight() -> String:
	return ""
