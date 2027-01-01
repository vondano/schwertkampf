class_name Menu
extends CenterContainer
## Hauptmenü und Pausenmenü.

signal solo
signal host
signal join(address: String)
signal resume
signal lab
signal leave
signal switch(mode: String)

## Alle Modi, die man auswählen kann. "kampf" und "arena" laufen in main.gd, der Rest im Labor.
const MODES := {"kampf": "Freier Kampf", "arena": "Arena", "verteidigung": "Verteidigung",
	"belagerung": "Belagerung", "heli": "Helikopter-Mission"}
## Zum Testen kann man später einsteigen: [wie es heißt, höchste Zahl]
const ENTRIES := {"arena": ["Runde", 40], "verteidigung": ["Welle", 60], "belagerung": ["Lager", 12], "heli": ["Basis", 15]}
const SETTINGS := "user://einstellungen.cfg"
var _box: VBoxContainer
var _address := ""
var starts := {}                ## Modus -> wo man einsteigt
var mode := "kampf"             ## gewählter Modus für "Allein spielen" und "Koop hosten"


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	add_child(panel)
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 28)
	panel.add_child(margin)
	_box = VBoxContainer.new()
	_box.custom_minimum_size.x = 380
	_box.add_theme_constant_override("separation", 10)
	margin.add_child(_box)
	# Die Version steht immer unten in der Ecke, außerhalb des Kastens in der Mitte.
	var version := Label.new()
	version.name = "Version"
	version.text = "Version " + Net.version()
	version.top_level = true
	version.add_theme_font_size_override("font_size", 16)
	version.add_theme_color_override("font_color", Color(0.15, 0.17, 0.2))
	add_child(version)
	version.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 14)
	version.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	version.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var file := ConfigFile.new()
	if file.load(SETTINGS) == OK:
		_address = file.get_value("netz", "adresse", "")


func show_main(message := "") -> void:
	_open("Schwertspiel")
	if message:
		_line(message, Color(1, 0.75, 0.45))
	_modes()
	_button("Allein spielen", solo.emit)
	_button("Koop hosten", host.emit)
	var field := LineEdit.new()
	field.text = _address
	field.placeholder_text = "Adresse des Hosts, z. B. 192.168.178.20"
	_box.add_child(field)
	var go := func() -> void:
		_address = field.text.strip_edges()
		var file := ConfigFile.new()
		file.set_value("netz", "adresse", _address)
		file.save(SETTINGS)
		join.emit(_address)
	field.text_submitted.connect(func(_t: String) -> void: go.call())
	_button("Koop beitreten", go)
	_button("Zerstörungslabor", lab.emit)
	_button("Beenden", get_tree().quit)
	_line("F11: Vollbild", Color(0.8, 0.84, 0.88), 14)


func show_wait(address: String) -> void:
	_open("Verbinde mit %s ..." % address)
	_button("Abbrechen", leave.emit)


func show_pause(info: String, can_switch := false) -> void:
	_open("Menü")
	if info:
		_line(info, Color(0.85, 0.88, 0.92))
	_button("Weiter", resume.emit)
	if can_switch:
		_modes()
		_button("Diesen Modus starten", func() -> void: switch.emit(mode))
	_button("Zum Hauptmenü", leave.emit)


func _open(title: String) -> void:
	for child in _box.get_children():
		child.queue_free()
	_line(title, Color.WHITE, 26)
	show()


## Auswahl des Modus. Mitspieler bekommen immer den vom Host.
func _modes() -> void:
	_box.add_child(picker())


## Ab welcher Runde, Welle oder Basis es losgeht
func entry(key: String) -> int:
	return starts.get(key, 1)


## Auswahl von Modus und Einstieg, auch für das Menü im Labor
func picker() -> VBoxContainer:
	var all := VBoxContainer.new()
	var label := Label.new()
	var slider := HSlider.new()
	slider.name = "Einstieg"
	slider.min_value = 1
	slider.focus_mode = Control.FOCUS_NONE
	slider.scrollable = false
	var refresh := func() -> void:
		label.visible = ENTRIES.has(mode)
		slider.visible = label.visible
		if label.visible:
			slider.max_value = ENTRIES[mode][1]
			slider.set_value_no_signal(entry(mode))
			label.text = "Einstieg: %s %d" % [ENTRIES[mode][0], entry(mode)]
	slider.value_changed.connect(func(v: float) -> void:
		starts[mode] = int(v)
		refresh.call())
	all.add_child(mode_box(mode, func(key: String) -> void:
		mode = key
		refresh.call()))
	all.add_child(label)
	all.add_child(slider)
	refresh.call()
	return all


static func mode_box(now: String, picked: Callable) -> OptionButton:
	var box := OptionButton.new()
	box.focus_mode = Control.FOCUS_NONE
	box.custom_minimum_size.y = 36
	var keys: Array = MODES.keys()
	for key: String in keys:
		box.add_item("Modus: " + MODES[key])
	box.select(maxi(keys.find(now), 0))
	box.item_selected.connect(func(i: int) -> void: picked.call(keys[i]))
	return box


func _line(text: String, tint: Color, font_size := 16) -> void:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	_box.add_child(label)


func _button(text: String, action: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 40
	button.pressed.connect(func() -> void: action.call())
	_box.add_child(button)
