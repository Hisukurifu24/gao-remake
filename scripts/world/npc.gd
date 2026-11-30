class_name Npc
extends Interactable
## A talkable villager.
##
## Real characters get a [Dialogue] resource. [member lines] stays as the quick
## path for throwaway extras -- a one-line "the fields are dangerous at night"
## villager should not need a .tres.

## Wins over [member lines] when set.
@export var dialogue: Dialogue
## A shopkeeper: talking to them opens the counter instead of a conversation.
## Wins over both of the above -- what they say is the shop's greeting.
@export var shop: Shop
## A smith: talking to them opens the forge, the same way. A smith with things to
## say as well (Nezha) has a [member dialogue] whose menu opens it instead, with
## a [code]OPEN_FORGE[/code] effect.
@export var smith: Smith

## Their walk sheet, in the Ninja Adventure layout (4 columns by 7 rows). Empty
## keeps the scene's default villager.
@export var sprite_sheet: Texture2D

@export_group("Simple text")
@export var speaker := "Villager"
@export_multiline var lines: PackedStringArray = PackedStringArray()

@export_group("State")
## Set once the player has finished a conversation with this NPC. Deliberately
## set *after* the talk, not before: a dialogue whose first line is gated on
## "have we met?" must still see the answer the player would expect.
@export var met_flag: StringName = &""
## Not there -- not drawn, not solid, not offered -- until this flag is set, and
## then fades in where they stand: a settled floor's lost player, who is only in
## the labyrinth once somebody has asked you to go and find them.
@export var hidden_until: StringName = &""
## There until this flag is set, then gone -- once the conversation that set it is
## over, fading out where they stood: the guide in the town, who goes on ahead to
## the field gate once you have agreed to meet him there.
@export var gone_when: StringName = &""

## Talks first: until this flag is set, they start their conversation themselves
## when the player comes within [constant AUTO_REACH] of them in plain sight -- once
## each time the player comes near, never through a box, a menu, a fight or a fade.
## Corvin, whose [member met_flag] is the flag, so it is a first meeting only; the
## prologue's testers, until you have done what they are teaching.
@export var auto_talk_until: StringName = &""

## How long a hidden NPC takes to appear once their flag is set.
const APPEAR_TIME := 0.6
## How near the player comes before an [member auto_talk_until] NPC speaks, and how
## far they must go again before it will a second time.
const AUTO_REACH := 36.0
const AUTO_REARM := 64.0
## The sheet's first row: facing down, up, left, right.
const FACING_FRAMES := {Vector2i.DOWN: 0, Vector2i.UP: 1, Vector2i.LEFT: 2, Vector2i.RIGHT: 3}

var _auto_armed := true

## Off: nobody talks first. For the tests and tools that boot new games and
## are not about the tutorial -- Corvin stands two steps from the spawn, and his
## greeting would hold the lock every save and screenshot is waiting on.
static var auto_talk_enabled := true


func _ready() -> void:
	if sprite_sheet != null:
		($Sprite2D as Sprite2D).texture = sprite_sheet
	# What they have for you, over their head.
	add_child(QuestMark.new(self))
	if is_hidden():
		_set_present(false)
		if not _is_gone():
			EventBus.flag_changed.connect(_on_flag_changed)
	elif gone_when != &"":
		EventBus.flag_changed.connect(_on_gone_flag)



# Never [method Node.set_physics_process]: an [Escortee] or a [Duellist] steps on
# ticks through its own override, and turning processing off here stopped them dead.
func _physics_process(_delta: float) -> void:
	if auto_talk_until == &"" or not auto_talk_enabled or GameState.has_flag(auto_talk_until):
		return
	var player := get_tree().get_first_node_in_group(&"player") as Node2D
	if player == null or is_hidden():
		return
	var distance := player.global_position.distance_to(global_position)
	if distance > AUTO_REARM:
		_auto_armed = true
	if not _auto_armed or distance > AUTO_REACH or not wants_to_talk():
		return
	if not _in_sight(player):
		return
	_auto_armed = false
	face(player.global_position)
	if player.has_method(&"face"):
		player.call(&"face", global_position)
	interact(player)


## Whether nothing is in the way of starting a conversation now.
static func wants_to_talk() -> bool:
	return not GameState.is_input_locked() and not DialogueRunner.is_running() \
			and not CombatManager.is_running() and not _card_up()


## The floor's card (or a modifier's headline) is up: nobody talks over a title.
static func _card_up() -> bool:
	var tree := Engine.get_main_loop() as SceneTree
	var hud := tree.get_first_node_in_group(&"hud") if tree != null else null
	return hud != null and not str(hud.call(&"headline")).is_empty()


## Turns them to look at [param point].
func face(point: Vector2) -> void:
	var sprite := get_node_or_null(^"Sprite2D") as Sprite2D
	if sprite == null:
		return
	var to := point - global_position
	var way := Vector2i(0, signi(roundi(to.y))) if absf(to.y) >= absf(to.x) 			else Vector2i(signi(roundi(to.x)), 0)
	if FACING_FRAMES.has(way):
		sprite.frame = FACING_FRAMES[way]


## No wall between them and [param player] (layer 1, the world).
func _in_sight(player: Node2D) -> bool:
	var query := PhysicsRayQueryParameters2D.create(global_position + Vector2(0, -4),
			player.global_position + Vector2(0, -4), 1)
	var solid := get_node_or_null(^"Solid") as CollisionObject2D
	if solid != null:
		query.exclude = [solid.get_rid()]
	return get_world_2d().direct_space_state.intersect_ray(query).is_empty()


func is_available() -> bool:
	return not is_hidden()


func is_hidden() -> bool:
	return (hidden_until != &"" and not GameState.has_flag(hidden_until)) or _is_gone()


func _is_gone() -> bool:
	return gone_when != &"" and GameState.has_flag(gone_when)


func interact(by: Node) -> void:
	super.interact(by)
	if shop != null:
		EventBus.shop_requested.emit(shop)
	elif smith != null:
		EventBus.forge_requested.emit(smith)
	elif dialogue != null:
		await DialogueRunner.start(dialogue)
	elif not lines.is_empty():
		await DialogueRunner.say(speaker, lines)
	if met_flag != &"":
		GameState.set_flag(met_flag)


func _on_flag_changed(flag: StringName, _value: Variant) -> void:
	if flag != hidden_until or is_hidden():
		return
	EventBus.flag_changed.disconnect(_on_flag_changed)
	# Drawn at once, solid once the player isn't standing where it appeared.
	visible = true
	SolidWhenClear.attach($Solid)
	modulate.a = 0.0
	create_tween().tween_property(self, ^"modulate:a", 1.0, APPEAR_TIME)
	if gone_when != &"":
		EventBus.flag_changed.connect(_on_gone_flag)


## [member gone_when] set: out of the conversation first, then gone.
func _on_gone_flag(flag: StringName, _value: Variant) -> void:
	if flag != gone_when or not _is_gone():
		return
	EventBus.flag_changed.disconnect(_on_gone_flag)
	while DialogueRunner.is_running():
		await EventBus.dialogue_finished
	var fade := create_tween()
	fade.tween_property(self, ^"modulate:a", 0.0, APPEAR_TIME)
	await fade.finished
	_set_present(false)


## Drawn and solid, or neither.
func _set_present(present: bool) -> void:
	visible = present
	for shape in $Solid.get_children():
		(shape as CollisionShape2D).set_deferred(&"disabled", not present)
