extends "res://tools/authored_floor.gd"
## Builds the prologue's map: the closed beta's Floor 1 on its last day -- one road
## east through four clearings, a tester waiting in each, and a dark tunnel at the
## end of it to a fire where they all meet to watch the servers go down.
##
##     "$GODOT" --headless --path . --script res://tools/build_prologue.gd
##     "$GODOT" --headless --path . --script res://tools/build_prologue.gd -- --preview
##
## It overwrites scenes/world/prologue.tscn. Not one of the hundred floors: nothing
## registers it, there is no boss, and the [Prologue] node on it runs the steps.
## What each clearing teaches is [code]scripts/world/prologue.gd[/code]'s table;
## this file only has to put the right tester in the right place.

const BIOME_PATH := "res://resources/biomes/meadow.tres"
const OUT_PATH := "res://scenes/world/prologue.tscn"
const DIRECTOR := "res://scripts/world/prologue.gd"

const FLOOR_NUMBER := 1
const DRESS_SEED := 2022

## Four clearings west to east, a road three wide between them, and the tunnel's
## mouth beside the last: Corvin's (the start), Mira's (a chest), Dorn's (the
## boars), Argo's (the map).
const SIZE := Vector2i(96, 30)
const START := Rect2i(3, 9, 15, 12)
const MIRA := Rect2i(26, 8, 13, 14)
const DORN := Rect2i(45, 6, 18, 18)
const ARGO := Rect2i(68, 11, 7, 9)
const ROAD: Array[Vector2i] = [Vector2i(10, 15), Vector2i(71, 15)]
## The tunnel: two wide, round two corners, and dark; then the fire's room.
const TUNNEL: Array[Vector2i] = [Vector2i(74, 15), Vector2i(79, 15), Vector2i(79, 5),
		Vector2i(87, 5), Vector2i(87, 15)]
const FIRE_ROOM := Rect2i(82, 15, 11, 10)
const DARK := Rect2i(74, 3, 21, 23)

const GROVES: Array[Vector2i] = [
	Vector2i(4, 10), Vector2i(15, 18), Vector2i(36, 9), Vector2i(27, 19), Vector2i(46, 7),
	Vector2i(60, 7), Vector2i(46, 21), Vector2i(60, 21),
]

const SPAWN_CELL := Vector2i(7, 15)
const CHEST_CELL := Vector2i(33, 11)
const BOAR_CELL := Vector2i(56, 14)
const CAMPFIRE_CELL := Vector2i(87, 20)

const NPCS := [
	{"at": Vector2i(11, 14), "name": "Corvin", "display": "Corvin the beta tester", "look": "NinjaGreen",
		"flag": &"", "lines": [
			"That's it. Face somebody and press the key -- jobs, shops, gossip, it all starts like that.",
			"A month of this beta and I still can't believe it's a game.",
		]},
	{"at": Vector2i(30, 14), "name": "Mira", "display": "Mira the beta tester", "look": "Woman",
		"flag": &"", "lines": [
			"Thirty days, and I never once found the same chest twice. Somebody's always quicker.",
		]},
	{"at": Vector2i(49, 14), "name": "Dorn", "display": "Dorn the beta tester", "look": "Knight",
		"flag": &"", "lines": [
			"Boars, boars, boars. On launch day there'll be ten thousand of us after them.",
		]},
	{"at": Vector2i(71, 13), "name": "Argo", "display": "Argo the Rat", "look": "NinjaYellow",
		"flag": &"", "lines": [
			"Information's free today, since it's the last one. Don't get used to it.",
		]},
]


func _init() -> void:
	floor_number = FLOOR_NUMBER
	size = SIZE
	biome_path = BIOME_PATH
	out_path = OUT_PATH
	dress_seed = DRESS_SEED
	needs_boss_gate = false


func _build() -> Node2D:
	var map := _new_map("Prologue", &"prologue", "The closed beta")
	map.set(&"region", "Closed beta -- last day")

	for room in [START, MIRA, DORN, ARGO]:
		_carve(room, _biome.floor_tile)
	_carve_path(ROAD)
	_carve(FIRE_ROOM, _biome.floor_tile)
	_carve_path(TUNNEL, 2)
	for spot in GROVES:
		_block(Rect2i(spot, Vector2i(2, 2)), _biome.wall_tile)
	_join_walls()

	map.set(&"dark_area", DARK)
	map.set(&"lit_areas", [FIRE_ROOM] as Array[Rect2i])
	map.set(&"safe_zones", [FIRE_ROOM] as Array[Rect2i])
	_name_places(map, {"Corvin's clearing": START, "Mira's clearing": MIRA,
			"Dorn's clearing": DORN, "the tunnel": DARK, "the last fire": FIRE_ROOM})

	var fire_round := {
		&"fire_corvin": CAMPFIRE_CELL + Vector2i(-2, -2),
		&"fire_mira": CAMPFIRE_CELL + Vector2i(2, -2),
		&"fire_dorn": CAMPFIRE_CELL + Vector2i(-3, 1),
		&"fire_argo": CAMPFIRE_CELL + Vector2i(3, 1),
	}
	var spawns := {&"default": SPAWN_CELL, &"boar": BOAR_CELL}
	spawns.merge(fire_round)
	_add_spawns(map, spawns)
	for entry in NPCS:
		_add_npc(map, entry)
	_add_chest(map, 0, {"at": CHEST_CELL, "item": &"small_potion", "amount": 3, "flag": &"prologue_chest"})
	var fire := (load(CAMPFIRE_SCENE) as PackedScene).instantiate()
	fire.name = "Campfire"
	fire.position = Vector2(CAMPFIRE_CELL.x * TILE, (CAMPFIRE_CELL.y + 1) * TILE)
	_add(map, fire)
	var director := Node.new()
	director.name = "Prologue"
	director.set_script(load(DIRECTOR))
	_add(map, director)
	_add_player(map, SPAWN_CELL)
	return map
