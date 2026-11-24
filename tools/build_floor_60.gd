extends "res://tools/authored_floor.gd"
## Builds Floor 60 -- Tarnwick -- the sixth authored floor.
##
##     "$GODOT" --headless --path . --script res://tools/build_floor_60.gd
##     "$GODOT" --headless --path . --script res://tools/build_floor_60.gd -- --preview
##
## A mountain under snow, and at the foot of it Tarnwick: igloos and a log lodge
## on the shore of a frozen tarn, where the ice-fishers cut their holes. The way
## up is a switchback -- four benches cut into the pine slope one above the other,
## the woodcutters', the cairns', the frozen falls and the saddle -- and over the
## saddle is the Icefall, the labyrinth of broken glacier where Rimefire burns.
## Like the other floor tools this file is the layout; the plumbing is in
## tools/authored_floor.gd, and it overwrites.
##
## [b]A climb, where Ashlow is a loop, Lanternfall a chain, Brackwater a hub and
## Meridian a grid.[/b] Each bench is joined to the one above it by a ramp at one
## end and to the one below by a ramp at the other, so the way up crosses every
## bench end to end, and the trees between them hide each from the next. The way
## down is quick: from the head of each ramp above the first an ice chute drops
## straight to the foot of the slope in Tarnwick. A chute is a [MapExit] back into
## this same map, as Lanternfall's lift is, so the slide home is one way and the
## floor's monsters are back on the benches when you climb again.

const BIOME_PATH := "res://resources/biomes/ice.tres"
const OUT_PATH := "res://scenes/world/floor_60.tscn"

const FLOOR_NUMBER := 60
const BOSS_NAME := "Rimefire the Pale Flame"

## Tall, since it is a climb: the Icefall at the top, four benches under it, and
## Tarnwick and its tarn at the bottom.
const SIZE := Vector2i(104, 164)

# --- the benches, from the top down -----------------------------------------

## Each bench is a few overlapping clearings carved as caves, so the slope's edge
## wanders, and a ramp from the bench below arrives at one end. Ten rows of pine
## between benches: room for the vault and the crack's hollow in the slope.
const SADDLE := [Rect2i(6, 49, 28, 13), Rect2i(28, 48, 30, 15), Rect2i(54, 49, 24, 13),
		Rect2i(72, 48, 26, 14)]
const FALLS := [Rect2i(6, 72, 26, 12), Rect2i(26, 71, 30, 14), Rect2i(52, 72, 24, 12),
		Rect2i(72, 71, 26, 13)]
const CAIRNS := [Rect2i(6, 94, 24, 12), Rect2i(24, 93, 32, 14), Rect2i(50, 94, 26, 12),
		Rect2i(70, 93, 28, 13)]
const BENCH := [Rect2i(6, 116, 26, 12), Rect2i(26, 115, 30, 14), Rect2i(50, 116, 26, 12),
		Rect2i(70, 115, 28, 13)]
## A worn way along each bench, end to end, so the ramps join up.
const TRAILS := [
	[Vector2i(10, 55), Vector2i(92, 55)],
	[Vector2i(10, 78), Vector2i(93, 78)],
	[Vector2i(10, 100), Vector2i(93, 100)],
	[Vector2i(12, 121), Vector2i(93, 121)],
]
## The ramps up, alternating ends: Tarnwick to the woodcutters' bench in the east,
## to the cairns in the west, to the falls in the east, to the saddle in the west.
const RAMPS := [
	[Vector2i(93, 140), Vector2i(93, 121)],
	[Vector2i(10, 121), Vector2i(10, 100)],
	[Vector2i(93, 100), Vector2i(93, 78)],
	[Vector2i(10, 78), Vector2i(10, 55)],
]
## The ice chutes, one at the head of each ramp above the first, and where they
## let you off: the foot of the slope, on Tarnwick's north edge.
const CHUTES := [Vector2i(17, 104), Vector2i(86, 82), Vector2i(17, 60)]
const CHUTE_FOOT := Vector2i(56, 141)

## The frozen falls: a plunge pool frozen solid against the bench's back wall.
const FALLS_POOL := Rect2i(37, 72, 7, 3)
## Cairns on the cairn field, each a snowed-over mound of stones.
const CAIRN_STONES := [Vector2i(52, 97), Vector2i(57, 102), Vector2i(62, 97),
		Vector2i(66, 102), Vector2i(14, 97), Vector2i(20, 102)]

# --- the foot of the mountain ------------------------------------------------

## Tarnwick, round its lodge; the tarn east of it, frozen, with the ice-fishers'
## shore round it.
const VILLAGE := Rect2i(8, 138, 54, 20)
const VILLAGE_STREET := Rect2i(8, 146, 54, 3)
const TARN := Rect2i(60, 135, 40, 26)
const TARN_ICE := Rect2i(68, 141, 24, 13)

## The labyrinth -- the Icefall -- 15x9 cells (62x38 tiles) over the saddle, its
## mouth in its south wall.
const LABYRINTH_AT := Vector2i(21, 6)
const LABYRINTH_CELLS := Vector2i(15, 9)
const LABYRINTH_MOUTH := 7
const LABYRINTH_SEED := 60
## Down from the maze's mouth onto the saddle.
const OUT_OF_LABYRINTH := Vector2i(52, 55)

## Where the puzzles go: a wisp on the tarn's shore that knows the way up to a
## shrine on the woodcutters' bench; four statues on the cairn field, with the
## vault in the slope behind it; a crack in the slope behind the falls; and on the
## saddle the old shrine's braziers, which the wind blows out if you are slow.
const WISP_FROM := Rect2i(62, 152, 6, 6)
const WISP_TO := Rect2i(8, 117, 20, 10)
const RING_ROOM := Rect2i(28, 95, 18, 10)
const VAULT_ROOM := Rect2i(72, 94, 24, 11)
const CRACK_ROOM := Rect2i(54, 73, 20, 10)
const RITE_ROOM := Rect2i(78, 50, 16, 10)
const SHRINE := Rect2i(78, 50, 16, 10)

## Named places, for the map screen. The labyrinth is named by [method _add_labyrinth].
const LANDMARKS := {
	"Tarnwick": VILLAGE,
	"the Tarn": TARN,
	"the Woodcutters' Bench": Rect2i(6, 115, 92, 14),
	"the Cairn Field": Rect2i(6, 93, 92, 14),
	"the Frozen Falls": Rect2i(6, 71, 92, 14),
	"the Saddle": Rect2i(6, 48, 92, 15),
}

const SPAWN_CELL := Vector2i(26, 150)
const STAIRS_CELL := Vector2i(26, 153)
## The teleport gate, on the street east of the lodge; its base is three wide.
const TELEPORT_CELL := Vector2i(44, 143)
const TELEPORT_ARRIVAL := Vector2i(44, 144)

## Buildings as [rect, house], see [method _house]. The ice band's houses are 0, 1
## and 2 igloos (3x3), 3 the lodge (4x5) and 4 a log hut (3x3); each rect is
## exactly its house's size.
const BUILDINGS := [
	[Rect2i(30, 140, 4, 5), 3],
	[Rect2i(12, 141, 3, 3), 0], [Rect2i(17, 141, 3, 3), 1], [Rect2i(22, 140, 3, 3), 2],
	[Rect2i(12, 151, 3, 3), 1], [Rect2i(34, 151, 3, 3), 0], [Rect2i(40, 151, 3, 3), 2],
	[Rect2i(49, 150, 3, 3), 1], [Rect2i(52, 140, 3, 3), 0],
	# The woodcutters' hut on the first bench, the climbers' on the saddle.
	[Rect2i(40, 116, 3, 3), 4],
	[Rect2i(20, 50, 3, 3), 4],
]

const NPCS := [
	{"at": Vector2i(36, 145), "name": "Sigrun", "display": "Sigrun the ice-fisher",
		"look": "Eskimo", "flag": &"met_sigrun", "dialogue": "res://resources/dialogue/sigrun.tres"},
	{"at": Vector2i(89, 142), "name": "Brynja", "display": "Brynja the guide",
		"look": "NinjaEskimo", "flag": &"met_brynja", "dialogue": "res://resources/dialogue/brynja.tres"},
	{"at": Vector2i(34, 143), "name": "Eir", "display": "Eir the lodge-keeper", "look": "Cavegirl",
		"flag": &"", "shop": "tarnwick_lodge"},
	{"at": Vector2i(22, 55), "name": "Haldor", "display": "Haldor of the rope team", "look": "Caveman",
		"flag": &"", "dialogue": "res://resources/dialogue/haldor.tres"},
	{"at": Vector2i(26, 57), "name": "Ketil", "display": "Ketil of the rope team", "look": "Hunter",
		"flag": &"", "lines": [
			"Haldor says we wait for the wolves to thin. The wolves say otherwise. Every night, at length.",
			"The chute's right there. I could be in the lodge before my tea went cold. Haldor says a rope team comes down together or not at all.",
		]},
	{"at": Vector2i(15, 53), "name": "Asa", "display": "Asa of the rope team", "look": "FighterWhite",
		"flag": &"", "lines": [
			"We came up to re-set the fixed lines over the saddle. Then the wolves came up behind us. Then the lines froze.",
			"Over the saddle is the Icefall. Every serac in it is moving, very slowly, and something in the middle of it burns without melting a thing.",
		]},
	{"at": Vector2i(20, 147), "name": "Fisher", "display": "an ice-fisher", "look": "Villager4",
		"flag": &"", "lines": [
			"Cut the hole, drop the line, wait. The tarn has char in it older than the castle. They don't bite since the fires went cold.",
			"Tarnwick's fires still burn. They just don't warm anything. You can hold your hand in them. Don't make a habit of it.",
		]},
	{"at": Vector2i(45, 120), "name": "Woodcutter", "display": "a woodcutter", "look": "Villager6",
		"flag": &"", "lines": [
			"Pine burns bright up here and gives nothing back. We cut twice what we used to and the lodge is colder than last winter.",
			"The ramp at the east end goes down to Tarnwick, the one at the west end up to the cairns. Every bench is like that. You'll be sick of it by the saddle.",
		]},
	{"at": Vector2i(60, 101), "name": "Cairnkeeper", "display": "the cairn-keeper", "look": "OldMan3",
		"flag": &"", "lines": [
			"A stone for everyone who went up and didn't come down. The castle doesn't keep a list. Somebody has to.",
			"Most of them fell in the Icefall. The rest were the climb itself. A switchback is a long way to be careless on.",
		]},
]

## Three on the benches and one on the tarn's shore, two of them gilded: the
## cairn field's calls the wolves down, and the saddle's -- the band's own mantle,
## three floors before any furrier sells one -- drops you into the Icefall.
const CHESTS := [
	{"at": Vector2i(60, 119), "item": &"whetstone", "amount": 3,
		"flag": &"chest_tarnwick_bench"},
	{"at": Vector2i(84, 97), "item": &"kingdom_signet", "amount": 1,
		"flag": &"chest_tarnwick_cairns", "gilded": true, "trap": &"alarm"},
	{"at": Vector2i(20, 75), "item": &"health_potion", "amount": 3,
		"flag": &"chest_tarnwick_falls"},
	{"at": Vector2i(64, 52), "item": &"snowfur_mantle", "amount": 1,
		"flag": &"chest_tarnwick_saddle", "gilded": true, "trap": &"teleport"},
	{"at": Vector2i(96, 157), "item": &"smoked_char", "amount": 2,
		"flag": &"chest_tarnwick_tarn"},
]
## The Icefall's own, at one of its dead ends.
const LABYRINTH_CHEST := {"item": &"health_potion", "amount": 3,
	"flag": &"chest_tarnwick_icefall"}

## Fourteen, which is [method FloorTuning.monster_count] for this floor -- none in
## Tarnwick or on the tarn. Wolves on every bench, because Brynja's job wants
## them thinned.
const MONSTERS := [
	[Vector2i(30, 120), &"dire_wolf"],
	[Vector2i(66, 123), &"stone_golem"],
	[Vector2i(82, 119), &"dire_wolf"],
	[Vector2i(22, 98), &"dire_wolf"],
	[Vector2i(40, 102), &"stone_golem"],
	[Vector2i(70, 98), &"dire_wolf"],
	[Vector2i(88, 103), &"stone_golem"],
	[Vector2i(76, 77), &"dire_wolf"],
	[Vector2i(48, 80), &"stone_golem"],
	[Vector2i(30, 76), &"dire_wolf"],
	[Vector2i(12, 81), &"stone_golem"],
	[Vector2i(38, 59), &"dire_wolf"],
	[Vector2i(70, 58), &"stone_golem"],
	[Vector2i(86, 58), &"dire_wolf"],
]
const LABYRINTH_MONSTERS := [&"stone_golem", &"dire_wolf", &"stone_golem"]


func _init() -> void:
	floor_number = FLOOR_NUMBER
	size = SIZE
	biome_path = BIOME_PATH
	out_path = OUT_PATH


func _build() -> Node2D:
	var map := _new_map("Floor60", &"floor_60", "Floor 60 - Tarnwick")
	_name_places(map, LANDMARKS)

	_carve(VILLAGE, _biome.floor_tile)
	_carve_cave(TARN, _biome.floor_alt_tile, 0.08, 4, 0.6)
	for bench: Array in [BENCH, CAIRNS, FALLS, SADDLE]:
		var phase := 0.0
		for lobe: Rect2i in bench:
			_carve_cave(lobe, _biome.floor_tile, 0.10, 3, phase)
			phase += 1.3
	for trail: Array in TRAILS:
		_carve_path(trail, 3)
	for ramp: Array in RAMPS:
		_carve_path(ramp, 3)
	_carve(SHRINE, _biome.special_tile)
	_pave(VILLAGE_STREET, _biome.path_tile)
	_pave(Rect2i(31, 145, 2, 1), _biome.path_tile)
	_carve_path([Vector2i(60, 147), Vector2i(64, 147)], 3)
	_grow_labyrinth(LABYRINTH_AT, LABYRINTH_CELLS, Side.NORTH, LABYRINTH_MOUTH, LABYRINTH_SEED)
	_carve_path([_lab.doorstep, OUT_OF_LABYRINTH], 3)
	for chute: Vector2i in CHUTES:
		_pave(Rect2i(chute.x - 1, chute.y - 1, 3, 2), _biome.path_tile)
	_pave(Rect2i(CHUTE_FOOT.x - 1, CHUTE_FOOT.y - 1, 3, 2), _biome.path_tile)

	# Ice is painted over ground, as a pool carved and filled is.
	_block_cells(_ellipse(TARN_ICE, 0.12, 3, 1.0), _biome.liquid_tile)
	_block(FALLS_POOL, _biome.liquid_tile)
	for cell: Vector2i in CAIRN_STONES:
		_block(Rect2i(cell, Vector2i.ONE), _biome.obstacle_tile)
	for building: Array in BUILDINGS:
		_house(building[0], building[1])

	var chest_cells: Array[Vector2i] = []
	for entry in CHESTS:
		chest_cells.append(entry["at"])
	var keep_out: Array[Vector2i] = [SPAWN_CELL, STAIRS_CELL, TELEPORT_CELL, CHUTE_FOOT]
	keep_out.append_array(CHUTES)
	for entry in NPCS:
		keep_out.append(entry["at"])
	_new_puzzles(chest_cells, keep_out)
	_pin(_puzzles.pin_wisp(WISP_FROM, WISP_TO), "the wisp")
	_pin(_puzzles.pin_rite(RITE_ROOM, Rite.TIMED), "the braziers")
	_pin(_puzzles.pin_statues(RING_ROOM), "the statues")
	_pin(_puzzles.pin_vault(VAULT_ROOM, Vector2i.UP), "the vault")
	_pin(_puzzles.pin_crack(CRACK_ROOM, Vector2i.UP), "the cracked wall")
	_join_walls()

	# Every arrival but the gate's and the chutes' lands by the stairs: up them,
	# back down them, or waking in Tarnwick after losing to Rimefire.
	_add_spawns(map, {
		&"default": SPAWN_CELL, &"from_below": SPAWN_CELL, &"from_above": SPAWN_CELL,
		&"gate": TELEPORT_ARRIVAL, &"from_chute": CHUTE_FOOT,
	})
	_add_stairs(map, STAIRS_CELL)
	_add_teleport_gate(map, TELEPORT_CELL)
	for entry in NPCS:
		_add_npc(map, entry)
	for index in CHESTS.size():
		_add_chest(map, index, CHESTS[index])
	for index in MONSTERS.size():
		_add_monster(map, index, MONSTERS[index][0], MONSTERS[index][1])
	for index in CHUTES.size():
		_add_exit(map, "Chute%d" % index, CHUTES[index], OUT_PATH, &"from_chute", "Slide",
				"the ice chute down to Tarnwick")
	_add_labyrinth(map, "the Icefall", LABYRINTH_MONSTERS, MONSTERS.size(), LABYRINTH_CHEST,
			CHESTS.size())
	_place_puzzles(map)
	_add_boss_gate(map, Vector2i.ZERO, BOSS_NAME, "the labyrinth door")
	_add_player(map, SPAWN_CELL)
	return map
