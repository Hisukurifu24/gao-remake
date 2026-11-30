class_name MenuPage
extends Control
## One tab of the game menu. The menu owns opening, closing, the tabs, the input
## lock and the key line; a page only draws what it shows and answers the keys
## the menu passes it.
##
## Each page is a view like every other screen: it reads the autoloads and calls
## back into them, and never decides a rule they don't.

## The page wants its key line redrawn -- what [kbd]E[/kbd] does has changed.
signal hints_changed

## The menu this page is in, set when the menu builds it.
var menu: Node


## The tab's name.
func title() -> String:
	return ""


## The page has just come up: read everything afresh.
func shown() -> void:
	pass


## The page is going away -- the menu is closing or another tab was picked.
func hidden() -> void:
	pass


## A key the menu didn't want. True if the page used it.
func handle(_event: InputEvent) -> bool:
	return false


## Esc, before the menu closes on it. True if the page used it to step back out
## of something of its own (the settings, say) instead.
func back() -> bool:
	return false


## The page's own keys, as [KeyHints] wants them. The menu adds its own after.
func hints() -> Array:
	return []


## The next key is the page's whatever it is, so the menu's own don't apply.
func hints_only() -> bool:
	return false


## A stick held over sends a stream of motion, every one of it past the deadzone:
## read as presses, the cursor would run off the end of the list. So a stick is one
## step a push, counted where it crosses [constant STICK_PUSH] and not again until
## it comes back under [constant STICK_REST]. Every screen asks these four, never
## the actions, so the rule holds everywhere at once.
const STICK_PUSH := 0.5
const STICK_REST := 0.3

## Which way each axis of the left stick is pushed now: -1, 0 or 1.
static var _stick := {}
## The motion [method _stick_step] last read, and the step it found, so the four
## questions asked of one event get one answer.
static var _stick_event: InputEvent = null
static var _stick_found := Vector2i.ZERO


static func is_up(event: InputEvent) -> bool:
	return _way(event, &"move_up", &"ui_up", Vector2i.UP)


static func is_down(event: InputEvent) -> bool:
	return _way(event, &"move_down", &"ui_down", Vector2i.DOWN)


static func is_left(event: InputEvent) -> bool:
	return _way(event, &"move_left", &"ui_left", Vector2i.LEFT)


static func is_right(event: InputEvent) -> bool:
	return _way(event, &"move_right", &"ui_right", Vector2i.RIGHT)


## Esc, or the pad's B -- and Start, which opens the menu and so closes it.
static func is_back(event: InputEvent) -> bool:
	return event.is_action_pressed(&"pause") or event.is_action_pressed(&"ui_cancel")


static func _way(event: InputEvent, move: StringName, ui: StringName, way: Vector2i) -> bool:
	if event is InputEventJoypadMotion:
		return _stick_step(event as InputEventJoypadMotion) == way
	return event.is_action_pressed(move) or event.is_action_pressed(ui)


## Every motion the window gets, before anything handles it ([Settings] passes it
## on): the stick's rest is heard even while no screen is asking -- a menu gone
## busy or shut with the stick still held would otherwise never see it let go, and
## the next push the same way would count for nothing.
static func hear(event: InputEvent) -> void:
	if event is InputEventJoypadMotion:
		_stick_step(event as InputEventJoypadMotion)


## The step [param motion] makes, if it pushes the left stick over: none for the
## stream while it is held, or for any other stick.
static func _stick_step(motion: InputEventJoypadMotion) -> Vector2i:
	if motion == _stick_event:
		return _stick_found
	_stick_event = motion
	_stick_found = Vector2i.ZERO
	if motion.axis != JOY_AXIS_LEFT_X and motion.axis != JOY_AXIS_LEFT_Y:
		return _stick_found
	var was: int = _stick.get(motion.axis, 0)
	var now := was
	if absf(motion.axis_value) >= STICK_PUSH:
		now = 1 if motion.axis_value > 0.0 else -1
	elif absf(motion.axis_value) < STICK_REST:
		now = 0
	_stick[motion.axis] = now
	if now != 0 and now != was:
		_stick_found = Vector2i(now, 0) if motion.axis == JOY_AXIS_LEFT_X else Vector2i(0, now)
	return _stick_found


## Space and Enter -- and E too, on a screen that isn't the game menu: inside it,
## E changes tab and never reaches a page.
static func is_confirm(event: InputEvent) -> bool:
	return event.is_action_pressed(&"interact") or event.is_action_pressed(&"ui_accept")


## A key read straight off the keyboard, for the few that exist only on one page
## (drop, sort): two more project-wide actions for keys nothing else uses is a
## worse trade than this. The pad's button for the same job counts as the key
## ([constant KeyHints.PAD_FOR]): LB and RB are Q and E, X is drop.
static func is_key(event: InputEvent, key: Key) -> bool:
	var button := event as InputEventJoypadButton
	if button != null:
		return button.pressed and KeyHints.PAD_FOR.get(key, -1) == button.button_index
	var pressed := event as InputEventKey
	return pressed != null and pressed.pressed and not pressed.echo \
			and pressed.physical_keycode == key


## A label in one call: the pages build most of their layout in code.
static func label(text := "", variation := &"", parent: Control = null) -> Label:
	var made := Label.new()
	made.text = text
	made.theme_type_variation = variation
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if parent != null:
		parent.add_child(made)
	return made


static func box(vertical: bool, separation: int, parent: Control = null) -> BoxContainer:
	var made: BoxContainer = VBoxContainer.new() if vertical else HBoxContainer.new()
	made.add_theme_constant_override(&"separation", separation)
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if parent != null:
		parent.add_child(made)
	return made


static func panel(variation := &"InsetPanel", parent: Control = null) -> PanelContainer:
	var made := PanelContainer.new()
	made.theme_type_variation = variation
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if parent != null:
		parent.add_child(made)
	return made


static func icon_rect(texture: Texture2D, size := Vector2(16, 16), parent: Control = null) -> TextureRect:
	var made := TextureRect.new()
	made.texture = texture
	made.custom_minimum_size = size
	made.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	made.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if parent != null:
		parent.add_child(made)
	return made


static func spacer(parent: Control) -> Control:
	var made := Control.new()
	made.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	made.size_flags_vertical = Control.SIZE_EXPAND_FILL
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(made)
	return made
