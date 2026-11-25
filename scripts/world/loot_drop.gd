class_name LootDrop
extends Node2D
## Something a monster dropped, lying where it fell until you walk over it.
##
## [GameMap.drop_loot] puts one down per item when a [Monster] is beaten
## ([member Encounter.loot_on_ground]): it hops out of the body onto open ground,
## lands with a bounce, and from then on drifts to the player once they are close
## and goes in the bag on touching them -- no key, the way an MMO's drops work.
##
## In the bag the same way as any reward: [signal EventBus.item_granted], which
## [Inventory] alone hears. It asks [method Inventory.fits] first, as a chest
## does, so a full bag leaves it lying there (saying so once) rather than quietly
## eating it; it tries again when the bag changes.
##
## Not saved, not solid, not an [Interactable]: like the monster it came from, it
## is gone once you leave the map. Its hop and drift use the global RNG --
## behaviour, not generation.

## How far from the body each drop lands.
const SCATTER := 9.0
## The hop out: how long, and how high at its top.
const POP_TIME := 0.38
const POP_HEIGHT := 12.0
## Close enough to drift to you, and close enough to be picked up.
const MAGNET := 20.0
const REACH := 6.0
## How fast it drifts at the edge of [constant MAGNET], and how much faster as it
## nears: it should land in the bag, not crawl there.
const DRIFT_SPEED := 70.0
const DRIFT_PULL := 6.0
## Its idle bob over the ground.
const BOB := 1.5
const BOB_TIME := 0.6
## How long a pick-up's name floats over you.
const FLOAT_TIME := 0.9
const FLOAT_RISE := 12.0
const FLOAT_SIZE := 8

## The item it is, by id.
var item_id: StringName = &""
## Where it lands (map-local). Set before it enters the tree.
var landing := Vector2.ZERO
## Down and waiting to be picked up.
var landed := false

var _item: Item
var _sprite: Sprite2D
var _drift := 0.0
## The bag had no room last time it tried: it waits for the bag to change.
var _refused := false


func _ready() -> void:
	_item = ItemLibrary.get_item(item_id) if ItemLibrary.exists(item_id) else null
	if _item == null:
		push_error("LootDrop: no item '%s'." % item_id)
		queue_free()
		return
	name = "Loot_%s" % item_id
	# Sorted by its feet with the player and the props, under the labyrinth's dark.
	_sprite = Sprite2D.new()
	_sprite.texture = _item.icon
	_sprite.offset = Vector2(0, -7)
	add_child(_sprite)
	EventBus.inventory_changed.connect(_on_inventory_changed)
	_hop()


func _draw() -> void:
	# A shadow on the ground under it, so it reads as lying there and not floating.
	draw_set_transform(Vector2(0, -1), 0.0, Vector2(1.0, 0.45))
	draw_circle(Vector2.ZERO, 4.0, Color(0, 0, 0, 0.3))


## Out of the body and onto the ground: an arc from where it fell to [member
## landing], one bounce, then the idle bob.
func _hop() -> void:
	var from := position
	var tween := create_tween()
	tween.tween_method(func(t: float) -> void:
		position = from.lerp(landing, t)
		_sprite.position.y = -4.0 * POP_HEIGHT * t * (1.0 - t),
		0.0, 1.0, POP_TIME)
	tween.tween_callback(_land)
	tween.tween_property(_sprite, ^"position:y", -3.0, 0.08).set_ease(Tween.EASE_OUT)
	tween.tween_property(_sprite, ^"position:y", 0.0, 0.08).set_ease(Tween.EASE_IN)
	tween.tween_callback(_bob)


func _land() -> void:
	landed = true
	if is_inside_tree():
		Audio.play(&"loot_drop")


func _bob() -> void:
	var tween := create_tween().set_loops()
	tween.tween_property(_sprite, ^"position:y", -BOB, BOB_TIME) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(_sprite, ^"position:y", 0.0, BOB_TIME) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## Drawn frames, not ticks, like the player it drifts to: on a fast screen a
## tick-stepped drift stutters under the camera.
func _process(delta: float) -> void:
	if not landed or _refused or GameState.is_input_locked():
		_drift = 0.0
		return
	var player := get_tree().get_first_node_in_group(&"player") as Node2D
	if player == null:
		return
	var to := player.global_position - global_position
	var distance := to.length()
	if distance <= REACH:
		pick_up()
		return
	if distance > MAGNET:
		_drift = 0.0
		return
	_drift += delta
	var speed := DRIFT_SPEED * (1.0 + DRIFT_PULL * _drift)
	global_position += to.normalized() * minf(speed * delta, distance)


## Into the bag, if it fits. Returns whether it went in. Called on touching the
## player, and by tests.
func pick_up() -> bool:
	if _item == null or is_queued_for_deletion():
		return false
	if not Inventory.fits(_item, 1):
		_refused = true
		Audio.play(&"refuse")
		_float("Bag full", UiPalette.GLASS_DIM)
		return false
	EventBus.item_granted.emit(item_id, 1)
	Audio.play(&"pickup")
	_float("+ %s" % _item.label(), _item.rarity_color())
	queue_free()
	return true


func _on_inventory_changed() -> void:
	_refused = false


## A line over where it was picked up, rising and fading -- on the map, so it
## stays put while the player walks on.
func _float(text: String, color: Color) -> void:
	var map := get_parent() as Node2D
	if map == null or not is_inside_tree():
		return
	var label := Label.new()
	label.text = text
	label.theme_type_variation = &"FieldLabel"
	label.add_theme_font_size_override(&"font_size", FLOAT_SIZE)
	label.add_theme_color_override(&"font_color", color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.z_index = 5
	map.add_child(label)
	label.size = Vector2(96, 10)
	label.position = position + Vector2(-48, -26)
	var tween := label.create_tween().set_parallel()
	tween.tween_property(label, ^"position:y", label.position.y - FLOAT_RISE, FLOAT_TIME)
	tween.tween_property(label, ^"modulate:a", 0.0, FLOAT_TIME).set_delay(FLOAT_TIME * 0.5)
	tween.chain().tween_callback(label.queue_free)
