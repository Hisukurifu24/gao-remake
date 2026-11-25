class_name KeyHints
extends HBoxContainer
## The line along the bottom of a menu saying which key does what, drawn with the
## pack's keycaps rather than "[E]" in brackets.
##
## A hint is [code][keys, what][/code]: [code]["E", "choose"][/code], or
## [code][["Left", "Right"], "change"][/code] for two keys that share a verb.
## A key is a name from the pack's keyboard set ([code]Key<name>.png[/code]),
## with the few the pack spells differently in [constant SPELLED], and the
## mouse's buttons in [constant MOUSE]. A key the pack doesn't draw but which types
## a character is that character on a blank cap ([GlyphCap]).
##
## A key may also be an action, as a [StringName]: [code][&"interact", "talk"][/code].
## That is drawn as whatever [method Settings.key_name] says it is on now -- a
## moved key, or the pad's button. With a pad in hand ([member Settings.pad]) every
## key named outright is drawn as the pad's button for the same job
## ([constant PAD_FOR]): Space is A, Esc is B, Q and E the shoulders. The line
## redraws itself when the player puts the pad down or picks it up.

const KEYBOARD := "res://assets/ninja_adventure/Ui/Input/Keyboard/Key%s.png"
const MOUSE := {
	"Click": "res://assets/ninja_adventure/Ui/Input/Mouse/MouseButtonLeft.png",
	"RClick": "res://assets/ninja_adventure/Ui/Input/Mouse/MouseButtonRight.png",
	"Wheel": "res://assets/ninja_adventure/Ui/Input/Mouse/MouseWheelUp.png",
}
const SPELLED := {"Esc": "Escape", "Del": "Delete"}
const GAMEPAD := "res://assets/ninja_adventure/Ui/Input/Gamepad/%s.png"
## A pad's button: [what a hint calls its cap, the word for it in running text, the
## pack's drawing]. The pack draws an Xbox pad, so that is how its buttons are named.
const PAD_CAPS := {
	JOY_BUTTON_A: ["Pad A", "A", "ButtonA/Idle"],
	JOY_BUTTON_B: ["Pad B", "B", "ButtonB/Idle"],
	JOY_BUTTON_X: ["Pad X", "X", "ButtonX/Idle"],
	JOY_BUTTON_Y: ["Pad Y", "Y", "ButtonY/ButtonY"],
	JOY_BUTTON_LEFT_SHOULDER: ["Pad LB", "LB", "ButtonLB"],
	JOY_BUTTON_RIGHT_SHOULDER: ["Pad RB", "RB", "ButtonRB"],
	JOY_BUTTON_BACK: ["Pad Select", "Select", "Select"],
	JOY_BUTTON_START: ["Pad Start", "Start", "Start"],
	JOY_BUTTON_RIGHT_STICK: ["Pad R3", "R3", "JoystickRightPressed"],
	JOY_BUTTON_DPAD_UP: ["Pad Up", "Up", "DPadUp"],
	JOY_BUTTON_DPAD_DOWN: ["Pad Down", "Down", "DPadDown"],
	JOY_BUTTON_DPAD_LEFT: ["Pad Left", "Left", "DPadLeft"],
	JOY_BUTTON_DPAD_RIGHT: ["Pad Right", "Right", "DPadRight"],
}
## The pad's button for each key the screens name outright and read off the
## keyboard: confirm and back, the menu's tab keys, drop and delete, sort, the
## arrows. [method MenuPage.is_key] hears these buttons as those keys, and a hint
## naming the key draws the button -- one table, so the two can't disagree.
const PAD_FOR := {
	KEY_SPACE: JOY_BUTTON_A, KEY_ENTER: JOY_BUTTON_A, KEY_ESCAPE: JOY_BUTTON_B,
	KEY_Q: JOY_BUTTON_LEFT_SHOULDER, KEY_E: JOY_BUTTON_RIGHT_SHOULDER,
	KEY_X: JOY_BUTTON_X, KEY_DELETE: JOY_BUTTON_X, KEY_R: JOY_BUTTON_RIGHT_STICK,
	KEY_TAB: JOY_BUTTON_Y,
	KEY_UP: JOY_BUTTON_DPAD_UP, KEY_DOWN: JOY_BUTTON_DPAD_DOWN,
	KEY_LEFT: JOY_BUTTON_DPAD_LEFT, KEY_RIGHT: JOY_BUTTON_DPAD_RIGHT,
}

## Character -> its [GlyphCap], so a repaint gets back the same texture.
static var _glyph_caps := {}

var _text := ""
## The hints as given, so the line can be drawn again for the other hand.
var _hints: Array = []


func _init() -> void:
	add_theme_constant_override(&"separation", 4)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	Settings.device_changed.connect(func(_pad: bool) -> void: show_hints(_hints))


## Replaces the hints. Rebuilt every time: a hint line is a handful of nodes,
## and it changes when the page does, not every frame.
func show_hints(hints: Array) -> void:
	_hints = hints
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var words := PackedStringArray()
	for i in hints.size():
		var keys: Variant = hints[i][0]
		var what: String = hints[i][1]
		var names: Array = []
		for key: Variant in (keys if keys is Array else [keys]):
			var name := shown(key)
			# Del and X are both the pad's X: one cap.
			if not name.is_empty() and not names.has(name):
				names.append(name)
		if names.is_empty():
			continue
		if get_child_count() > 0:
			var gap := Control.new()
			gap.custom_minimum_size = Vector2(12, 0)
			add_child(gap)
		for key: String in names:
			add_child(_cap(key))
		var label := Label.new()
		label.text = what
		label.theme_type_variation = &"FieldLabel"
		label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		add_child(label)
		words.append("%s %s" % [" ".join(names.map(func(k: String) -> String: return "[%s]" % k)), what])
	_text = "   ".join(words)


## What the hints say, as text: for tests and tools.
func text() -> String:
	return _text


func _cap(key: String) -> TextureRect:
	var cap := TextureRect.new()
	cap.texture = texture_for(key)
	cap.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return cap


## What [param key] is drawn as now: an action's key or button, or a key named
## outright -- that key, or with a pad in hand the pad's button for its job. Empty
## for what a pad has nothing for (the mouse's buttons).
static func shown(key: Variant) -> String:
	if key is StringName:
		return Settings.key_name(key)
	var name := str(key)
	if not Settings.pad:
		return name
	if MOUSE.has(name):
		return ""
	var button: int = PAD_FOR.get(OS.find_keycode_from_string(SPELLED.get(name, name)), -1)
	return pad_name(button) if button >= 0 else name


## The cap a hint draws for the pad's [param button], or empty if it has none.
static func pad_name(button: int) -> String:
	return PAD_CAPS[button][0] if PAD_CAPS.has(button) else ""


## [param key] as running text says it: the key's own name, or the pad button's
## ("A", "LB") -- for the lines written in brackets rather than drawn.
static func word(key: Variant) -> String:
	var name := shown(key)
	for caps: Array in PAD_CAPS.values():
		if caps[0] == name:
			return caps[1]
	return name


## Whether [param key] can be drawn: the pack has it, or it types a character the
## font has. The bindings hold to this and [method Settings.key_name] falls back on
## it, so a key name from there always has a cap.
static func has_cap(key: String) -> bool:
	return ResourceLoader.exists(_path(key)) or _glyph(key) != 0


static func texture_for(key: String) -> Texture2D:
	for caps: Array in PAD_CAPS.values():
		if caps[0] == key:
			return load(GAMEPAD % caps[2]) as Texture2D
	if MOUSE.has(key):
		return load(MOUSE[key]) as Texture2D
	if ResourceLoader.exists(_path(key)):
		return load(_path(key)) as Texture2D
	var glyph := _glyph(key)
	if glyph == 0:
		push_warning("KeyHints: no cap can show key '%s'" % key)
		return null
	if not _glyph_caps.has(glyph):
		_glyph_caps[glyph] = GlyphCap.new(char(glyph))
	return _glyph_caps[glyph]


static func _path(key: String) -> String:
	return KEYBOARD % SPELLED.get(key, key)


## The character [param key] types, or 0. A key name is the character itself for an
## accented letter and a word for punctuation ("Period").
static func _glyph(key: String) -> int:
	var code := key.unicode_at(0) if key.length() == 1 else int(OS.find_keycode_from_string(key))
	if code <= KEY_SPACE or code >= KEY_SPECIAL:
		return 0
	return code if GlyphCap.FONT.has_char(code) else 0
