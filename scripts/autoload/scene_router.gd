extends Node
## Map transitions with a fade.
##
## The running scene is always [code]scenes/main.tscn[/code]; maps are swapped
## in and out of its WorldRoot rather than via [method SceneTree.change_scene_to_file],
## so HUD, autoload-driven UI and the fade overlay survive a transition.
##
## A map asks to leave by name of the *spawn point* it wants to arrive at:
##     SceneRouter.change_map("res://scenes/world/field.tscn", &"from_town")

signal map_changed(map_path: String)
signal floor_entered(floor_number: int)

const FADE_TIME := 0.25
## How the screen closes over a move and opens on the next map: black ([constant
## FADE]), diamonds running the way the player is going ([constant WIPE] -- a door,
## a field's edge, stairs), or the castle's teleport light, the player going white
## in it ([constant LIGHT] -- a gate, a trap).
enum Style { FADE, WIPE, LIGHT }
const WIPE_TIME := 0.3
const LIGHT_TIME := 0.4
## Coming to at a floor's entrance after a boss put you down: slower, a blackout.
const DEFEAT_FADE := 0.9
const LIGHT_COLOR := Color(0.86, 0.95, 1.0)
## The player in the light, as it takes them and as it lets them go.
const GLOW := Color(2.6, 2.8, 3.0)
## A diamond is this many units across.
const WIPE_CELL := 16.0
const WIPE_SHADER := preload("res://ui/transition_wipe.gdshader")
## How [member GameState.current_map_path] names a floor built by
## [FloorRegistry] rather than loaded from a scene: [code]floor://25[/code] -- and a
## dungeon's level above the first, [code]floor://25/3[/code].
const FLOOR_SCHEME := "floor://"

var _world_root: Node = null
var _fade: ColorRect
var _pending_spawn: StringName = &""
## Where a loaded game puts the player instead of a spawn point: see [method resume].
var _pending_place: Dictionary = {}
var _busy := false
var _wipe: ShaderMaterial
## The way the player was going when the move began: a wipe runs that way.
var _direction := Vector2.RIGHT


func _ready() -> void:
	# Physics interpolation is on for what walks on ticks (monsters, a wisp, whoever
	# you are escorting) and off for everything else: the player and every camera
	# move on drawn frames, and an interpolated Camera2D is forced onto ticks. Here,
	# because the first camera (the title's backdrop) is up before the main scene is.
	get_tree().root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	EventBus.floor_return_requested.connect(_on_floor_return_requested)
	var layer := CanvasLayer.new()
	layer.name = "TransitionLayer"
	layer.layer = 128
	add_child(layer)

	_fade = ColorRect.new()
	_fade.name = "Fade"
	_fade.color = Color.BLACK
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.visible = false
	layer.add_child(_fade)
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_wipe = ShaderMaterial.new()
	_wipe.shader = WIPE_SHADER


## Whether a fade is under way: a map change, a blink or leaving for the title.
func is_busy() -> bool:
	return _busy


## Called by Main once, so the router knows where maps go.
func register_world_root(node: Node) -> void:
	_world_root = node


func change_map(map_path: String, spawn: StringName = &"", fade_time := FADE_TIME,
		style := Style.FADE) -> void:
	# Any map by its path: a door out of a house goes back to whatever it stood on.
	if map_path.begins_with(FLOOR_SCHEME):
		var at := floor_at(map_path)
		await enter_floor(at.x, spawn, fade_time, at.y, style)
		return
	if map_path.begins_with(HouseInterior.SCHEME):
		await _transition(func() -> Node:
			return HouseInterior.build(map_path)
		, spawn, map_path, fade_time, style)
		return
	if not ResourceLoader.exists(map_path):
		push_error("SceneRouter: map does not exist: %s" % map_path)
		return
	await _transition(func() -> Node:
		return (load(map_path) as PackedScene).instantiate()
	, spawn, map_path, fade_time, style)


## Travels to a floor of Aincrad. The floor may be authored or generated --
## [FloorRegistry] decides, and nothing here needs to know which it got. On a
## dungeon, [param level] is which of its maps; everywhere else there is one.
func enter_floor(floor_number: int, spawn: StringName = &"", fade_time := FADE_TIME,
		level := 1, style := Style.FADE) -> void:
	floor_number = clampi(floor_number, 1, FloorTuning.TOP_FLOOR)
	if not GameState.is_floor_unlocked(floor_number):
		push_warning("SceneRouter: floor %d is still locked." % floor_number)
		return
	level = clampi(level, 1, FloorRegistry.levels_of(floor_number))
	await _transition(func() -> Node:
		return FloorRegistry.build_floor(floor_number, level)
	, spawn, floor_path(floor_number, level), fade_time, style)
	GameState.current_floor = floor_number
	floor_entered.emit(floor_number)


## How a floor's [param level] is named in [member GameState.current_map_path]: the
## first level is the floor itself, so a floor that became a dungeon is still
## [code]floor://n[/code] to every gate, defeat and save that knew it before.
static func floor_path(floor_number: int, level := 1) -> String:
	if level <= 1:
		return FLOOR_SCHEME + str(floor_number)
	return "%s%d/%d" % [FLOOR_SCHEME, floor_number, level]


## [method floor_path] read back: (floor, level).
static func floor_at(path: String) -> Vector2i:
	var parts := path.trim_prefix(FLOOR_SCHEME).split("/")
	return Vector2i(int(parts[0]), int(parts[1]) if parts.size() > 1 else 1)


## Goes back to [param map_path] -- a scene, or a [constant FLOOR_SCHEME] floor --
## and puts the player at [param position] (map-local) facing [param facing]
## rather than on a spawn point. A loaded game's way in. If the map has changed
## under the spot since, [GameMap] falls back to its default spawn; if the path
## names nothing, the player goes to the current floor's entrance.
func resume(map_path: String, position: Vector2, facing: Vector2, fade_time := FADE_TIME) -> void:
	_pending_place = {"position": position, "facing": facing}
	if map_path.begins_with(FLOOR_SCHEME):
		var at := floor_at(map_path)
		await enter_floor(at.x, &"", fade_time, at.y)
	elif map_path != "" and (ResourceLoader.exists(map_path) or not HouseInterior.parse(map_path).is_empty()):
		await change_map(map_path, &"", fade_time)
	else:
		push_warning("SceneRouter: no map at '%s'; resuming at floor %d's entrance"
				% [map_path, GameState.current_floor])
		_pending_place = {}
		await enter_floor(GameState.current_floor, &"", fade_time)
	# Taken by the map, normally. Cleared anyway, so a resume refused mid-transition
	# never leaks into the next map change.
	_pending_place = {}


## A teleport stone: every screen shut -- the bag it was used from -- and off to
## the gate where [param floor_number] begins, in the castle's light as a gate
## sends you. Waits a frame for the menu to let go of its lock; a move already
## under way by then is the one that happens, and the stone [param item_id] goes
## back in the bag rather than being spent on nothing.
func _on_floor_return_requested(floor_number: int, item_id: StringName) -> void:
	EventBus.screens_close_requested.emit()
	await get_tree().process_frame
	if _busy or current_map() == null:
		EventBus.item_granted.emit(item_id, 1)
		return
	Audio.play(&"warp")
	enter_floor(floor_number, &"gate", LIGHT_TIME, 1, Style.LIGHT)


## Fades out, runs [param action], fades back in -- a move within a map that
## should not be watched, such as a trap's teleport. Holds the input lock.
func blink(action: Callable, fade_time := FADE_TIME, style := Style.FADE) -> void:
	if _busy:
		action.call()
		return
	_busy = true
	GameState.push_input_lock()
	_direction = _travel_direction()
	await _fade_to(1.0, fade_time, style)
	action.call()
	await get_tree().process_frame
	await _fade_to(0.0, fade_time, style)
	GameState.pop_input_lock()
	_busy = false


## Fades out of the map onto nothing: the way back to the title. [param action]
## runs in the dark once the map is gone -- the title putting itself up -- so the
## fade back in shows it. Holds the input lock throughout.
func leave(action := Callable(), fade_time := FADE_TIME) -> void:
	if _busy:
		return
	_busy = true
	GameState.push_input_lock()
	await _fade_to(1.0, fade_time)
	if _world_root != null:
		for child in _world_root.get_children():
			_world_root.remove_child(child)
			child.queue_free()
	if action.is_valid():
		action.call()
	await get_tree().process_frame
	await _fade_to(0.0, fade_time)
	GameState.pop_input_lock()
	_busy = false


## The map the player is on, or null between maps. For views that draw it --
## the map screen -- and nothing that should be changing it.
func current_map() -> Node:
	if _world_root == null or _world_root.get_child_count() == 0:
		return null
	return _world_root.get_child(0)


## Maps call this in _ready() to learn which spawn point to use.
## Returns &"" on a cold boot, meaning "use the map's default".
func consume_spawn() -> StringName:
	var spawn := _pending_spawn
	_pending_spawn = &""
	return spawn


## Maps call this in _ready() after [method consume_spawn]: where a loaded game
## stood ([code]position[/code], [code]facing[/code]), or empty for any other
## arrival.
func consume_placement() -> Dictionary:
	var place := _pending_place
	_pending_place = {}
	return place


func _transition(build_map: Callable, spawn: StringName, path_hint: String, fade_time: float,
		style := Style.FADE) -> void:
	if _busy:
		return
	if _world_root == null:
		push_error("SceneRouter: no world root registered; call register_world_root() first.")
		return

	_busy = true
	_pending_spawn = spawn
	GameState.push_input_lock()

	_direction = _travel_direction()
	await _fade_to(1.0, fade_time, style)

	for child in _world_root.get_children():
		_world_root.remove_child(child)
		child.queue_free()

	var map: Node = build_map.call()
	if map == null:
		push_error("SceneRouter: failed to build map for %s" % path_hint)
		GameState.pop_input_lock()
		_busy = false
		return

	_world_root.add_child(map)
	GameState.current_map_path = path_hint
	map_changed.emit(path_hint)

	# Let the new map's _ready() place the player before revealing it.
	await get_tree().process_frame

	await _fade_to(0.0, fade_time, style)
	GameState.pop_input_lock()
	_busy = false


## Covers the screen ([param alpha] 1) or opens it (0) over [param duration], the
## way [param style] does it. A wipe ends as the plain rect, covered or gone, so
## the next half may be any style.
func _fade_to(alpha: float, duration: float, style := Style.FADE) -> void:
	_fade.visible = true
	_fade.color = LIGHT_COLOR if style == Style.LIGHT else Color.BLACK
	_glow(style, alpha > 0.0, duration)
	var tween := create_tween()
	if style == Style.WIPE and duration > 0.0:
		_fade.material = _wipe
		_fade.modulate.a = 1.0
		_wipe.set_shader_parameter(&"revealing", alpha <= 0.0)
		_wipe.set_shader_parameter(&"direction", _direction)
		_wipe.set_shader_parameter(&"cells", _fade.size / WIPE_CELL)
		_wipe.set_shader_parameter(&"progress", 0.0)
		tween.tween_method(func(done: float) -> void:
			_wipe.set_shader_parameter(&"progress", done), 0.0, 1.0, duration)
	else:
		_fade.material = null
		_fade.modulate.a = 1.0 - alpha
		tween.tween_property(_fade, "modulate:a", alpha, duration)
	await tween.finished
	_fade.material = null
	_fade.modulate.a = alpha
	_fade.visible = alpha > 0.0


## The player going white as the light takes them ([param taken]), and coming back
## out of it on the other side. Only in the light.
func _glow(style: Style, taken: bool, duration: float) -> void:
	var map := current_map()
	var sprite := map.get_node_or_null(^"Player/Sprite2D") as CanvasItem if map != null else null
	if style != Style.LIGHT or sprite == null:
		return
	sprite.self_modulate = Color.WHITE if taken else GLOW
	sprite.create_tween().tween_property(sprite, "self_modulate",
			GLOW if taken else Color.WHITE, maxf(duration, 0.01))


## Which way the player is facing as a move begins -- the way a wipe runs.
func _travel_direction() -> Vector2:
	var map := current_map()
	var player := map.get_node_or_null(^"Player") if map != null else null
	var facing: Variant = player.get(&"facing") if player != null else null
	if facing is Vector2 and (facing as Vector2) != Vector2.ZERO:
		return (facing as Vector2).normalized()
	return Vector2.RIGHT
