class_name TuningPanel
extends PanelContainer
## Das Tab-Menü: Kategorien zum Ein- und Ausklappen, erzeugt aus Settings.DEFS.

signal changed(key: String)
signal close_wanted

const HOST_ONLY := ["Gegner"]
var _bodies := {}               ## Kategorie -> Inhalt
var _heads := {}                ## Kategorie -> Kopfzeile
var _refresh: Array[Callable] = []
var _silent := false
var _info: Label
var _copy: Button
var _reset: Button


func _ready() -> void:
	set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	offset_left = -404
	offset_right = -20
	offset_top = 20
	offset_bottom = -20
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	add_child(margin)
	var outer := VBoxContainer.new()
	margin.add_child(outer)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for d: Array in Settings.DEFS:
		if not _bodies.has(d[0]):
			_category(list, d[0])
		_row(_bodies[d[0]], d)
	_info = _text(_bodies["Waffe"], "", 13)
	_unfold("Waffe", true)

	var row := HBoxContainer.new()
	outer.add_child(row)
	_copy = _button(row, "Werte kopieren", _on_copy)
	_reset = _button(row, "Zurücksetzen", _on_reset)
	_button(outer, "Zurück zum Kampf (Tab)", close_wanted.emit)
	hide()


func open(is_host: bool) -> void:
	for category: String in HOST_ONLY:
		_heads[category].visible = is_host
		_bodies[category].visible = is_host and _bodies[category].get_meta("open")
	_copy.text = "Werte kopieren"
	_reset.text = "Zurücksetzen"
	refresh()
	show()


## Regler an die aktuellen Werte anpassen
func refresh() -> void:
	_silent = true
	for update in _refresh:
		update.call()
	_silent = false
	var w := Settings.weapon()
	_info.text = "Trägheit %d %%, Wucht %d %% (Schwert = 100 %%)\nDurchschlag %d %% pro Gegner%s" % [
		w.sluggish * 100, w.impact * 100, w.keep * 100,
		"" if w.sharp >= Weapon.CAN_CUT else "\nZu stumpf zum Abtrennen"]


func _category(list: Control, title: String) -> void:
	var head := _button(list, "", func() -> void: _unfold(title, not _bodies[title].get_meta("open")))
	head.alignment = HORIZONTAL_ALIGNMENT_LEFT
	head.add_theme_font_size_override("font_size", 18)
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 12)
	pad.add_theme_constant_override("margin_right", 8)
	pad.add_theme_constant_override("margin_bottom", 8)
	list.add_child(pad)
	var body := VBoxContainer.new()
	pad.add_child(body)
	_heads[title] = head
	_bodies[title] = body
	if title == "Waffe":
		var grid := GridContainer.new()
		grid.columns = 2
		body.add_child(grid)
		for key: String in Weapon.PRESETS:
			_button(grid, "%d  %s" % [grid.get_child_count() + 1, key], func() -> void:
				Settings.put_preset(key)
				refresh()
				changed.emit("waffe"))
	_unfold(title, false)


func _unfold(title: String, on: bool) -> void:
	_bodies[title].visible = on
	_bodies[title].set_meta("open", on)
	_heads[title].text = ("–  " if on else "+  ") + title


func _row(parent: Control, d: Array) -> void:
	var key: String = d[1]
	if d[4].is_empty():
		var check := CheckBox.new()
		check.text = d[2]
		check.focus_mode = Control.FOCUS_NONE
		check.toggled.connect(func(on: bool) -> void: _edit(key, on))
		parent.add_child(check)
		_refresh.append(func() -> void: check.button_pressed = Settings.value(key))
	elif d[4][0] is String:
		_text(parent, d[2], 14)
		var choice := OptionButton.new()
		choice.focus_mode = Control.FOCUS_NONE
		for option: String in d[4]:
			choice.add_item(option)
		choice.item_selected.connect(func(i: int) -> void: _edit(key, i))
		parent.add_child(choice)
		_refresh.append(func() -> void: choice.select(Settings.value(key)))
	else:
		var label := _text(parent, "", 14)
		var slider := HSlider.new()
		slider.min_value = d[4][0]
		slider.max_value = d[4][1]
		slider.step = d[4][2]
		slider.focus_mode = Control.FOCUS_NONE
		slider.scrollable = false       # sonst verstellt das Mausrad beim Blättern Werte
		slider.value_changed.connect(func(v: float) -> void: _edit(key, v))
		parent.add_child(slider)
		_refresh.append(func() -> void:
			slider.value = Settings.value(key)
			label.text = "%s: %s" % [d[2], str(Settings.value(key)) if d[3] is int else str(snappedf(Settings.value(key), 0.01))])


func _edit(key: String, v: Variant) -> void:
	if _silent:
		return
	Settings.put(key, v)
	refresh()
	changed.emit(key)


func _on_copy() -> void:
	DisplayServer.clipboard_set(Settings.as_text())
	_copy.text = "Kopiert!"


func _on_reset() -> void:
	if _reset.text != "Wirklich?":
		_reset.text = "Wirklich?"
		return
	_reset.text = "Zurücksetzen"
	Settings.reset()
	refresh()
	changed.emit("alles")


func _button(parent: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(func() -> void: action.call())
	parent.add_child(button)
	return button


func _text(parent: Control, text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label
