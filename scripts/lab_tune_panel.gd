class_name LabTunePanel
extends PanelContainer
## Regler fürs Flugverhalten. Solange das Fenster offen ist, fliegt man weiter:
## Die Maus stellt die Regler, gelenkt wird mit den Pfeiltasten.

var lab: Lab
var _kind := "heli"
var _pick := OptionButton.new()
var _rows := VBoxContainer.new()
var _copy: Button


func _ready() -> void:
	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	offset_left = -350
	offset_right = -16
	offset_top = 16
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	margin.add_child(box)
	_text(box, "Flugverhalten", 20)
	_text(box, "Es wird weitergeflogen. Pfeiltasten: lenken", 13)
	for kind: String in LabTune.USED:
		_pick.add_item(LabCraft.SPECS[kind].name)
	_pick.focus_mode = Control.FOCUS_NONE
	_pick.item_selected.connect(func(i: int) -> void: _show(LabTune.USED.keys()[i]))
	box.add_child(_pick)
	box.add_child(_rows)
	_copy = _button(box, "Alle Werte kopieren", func() -> void:
		DisplayServer.clipboard_set(LabTune.as_text())
		_copy.text = "Kopiert!")
	_button(box, "Dieses Fluggerät zurücksetzen", func() -> void:
		LabTune.reset(_kind)
		_show(_kind))
	_button(box, "Fertig (G)", close)
	hide()


func open() -> void:
	lab.show_panel(false)
	if lab.who is LabCraft:
		_kind = lab.who.kind
	_copy.text = "Alle Werte kopieren"
	_show(_kind)
	show()
	if lab.who:
		lab.who.button(MOUSE_BUTTON_LEFT, false)
		lab.who.button(MOUSE_BUTTON_RIGHT, false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close() -> void:
	hide()
	LabTune.save()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _show(kind: String) -> void:
	_kind = kind
	_pick.select(LabTune.USED.keys().find(kind))
	for n in _rows.get_children():
		_rows.remove_child(n)
		n.queue_free()
	for key: String in LabTune.USED[kind]:
		var d: Array = LabTune.DEFS[key]
		var label := _text(_rows, "", 14)
		var slider := HSlider.new()
		slider.name = key
		slider.min_value = d[1]
		# Der Schub zählt beim Helikopter anders als beim Flugzeug.
		slider.max_value = d[2] if key != "schub" or LabCraft.SPECS[kind].has("rotor") else 2.0
		slider.step = d[3]
		slider.value = LabTune.value(kind, key)
		slider.focus_mode = Control.FOCUS_NONE
		slider.scrollable = false
		var write := func() -> void:
			label.text = "%s: %s" % [d[0], snappedf(LabTune.value(kind, key), 0.01)]
		slider.value_changed.connect(func(v: float) -> void:
			LabTune.put(kind, key, v)
			write.call())
		_rows.add_child(slider)
		write.call()


func _text(parent: Control, text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label


func _button(parent: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	parent.add_child(button)
	return button
