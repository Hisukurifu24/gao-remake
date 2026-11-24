extends "res://tools/authored_floor.gd"
## Builds Floor 74 -- Slagford -- the seventh authored floor.
##
##     "$GODOT" --headless --path . --script res://tools/build_floor_74.gd
##     "$GODOT" --headless --path . --script res://tools/build_floor_74.gd -- --preview
##
## A forge town on the slopes of a volcano, built either side of the Slag Run --
## the channel the smiths dug to bring the lava down to their forges -- and joined
## across it by three bridges. North of the town the road forks. Up in the caldera
## is the Foundry, the labyrinth of the old forge-fortress, where Ignath the
## Forge-Eye works. Like the other floor tools this file is the layout; the
## plumbing is in tools/authored_floor.gd, and it overwrites.
##
## [b]A fork, where Ashlow is a loop, Lanternfall a chain, Brackwater a hub,
## Meridian a grid and Tarnwick a climb.[/b] Two roads go from Slagford to the
## Caldera Gate in front of the Foundry and never touch on the way. The high road
## goes the long way round by the west -- the obsidian quarry, the cinder terraces,
## the old watchtower -- with the puzzles and most of the floor's chests on it. The
## low road goes straight up the lava fields on a causeway, in half the walk, past
## twice the drakes for its length; the two islands off it each keep a gilded chest.
## Which one to take is the floor's question, and it is asked again on every climb.

const BIOME_PATH := "res://resources/biomes/volcanic.tres"
const OUT_PATH := "res://scenes/world/floor_74.tscn"

const FLOOR_NUMBER := 74
const BOSS_NAME := "Ignath the Forge-Eye"

const SIZE := Vector2i(112, 152)

# --- Slagford ----------------------------------------------------------------

## The town, astride the Slag Run: the forges on its north bank, the houses, the
## stores and the stairs on its south.
const SLAGFORD := Rect2i(16, 126, 80, 22)
## The Slag Run, lava the full width of the town, and its three bridges.
const SLAG_RUN := Rect2i(16, 134, 80, 3)
const BRIDGES := [Rect2i(28, 134, 4, 3), Rect2i(54, 134, 5, 3), Rect2i(82, 134, 4, 3)]
const NORTH_STREET := Rect2i(16, 131, 80, 2)
const SOUTH_STREET := Rect2i(16, 141, 80, 2)
const MAIN_STREET := Rect2i(55, 126, 3, 22)

## Where the road forks, just north of the town: the high road west, the low east.
const FORK := Vector2i(56, 121)
const HIGH_ROAD := [Vector2i(56, 127), Vector2i(56, 121), Vector2i(12, 121), Vector2i(12, 108)]
const LOW_ROAD := [Vector2i(56, 121), Vector2i(86, 121), Vector2i(86, 56), Vector2i(76, 56)]

# --- the high road ---------------------------------------------------------------

## The obsidian quarry, the cinder terraces and the old watchtower, each a cave of
## its own, in a zig-zag up the west of the floor.
const QUARRY := Rect2i(4, 100, 40, 16)
const TERRACES := Rect2i(24, 80, 36, 15)
const WATCHTOWER := Rect2i(4, 62, 30, 14)
const QUARRY_TO_TERRACES := [Vector2i(38, 106), Vector2i(38, 90)]
const TERRACES_TO_TOWER := [Vector2i(28, 87), Vector2i(14, 87), Vector2i(14, 70)]
const TOWER_TO_GATE := [Vector2i(30, 66), Vector2i(30, 58), Vector2i(36, 58)]
## The watchtower's ruin: a ring of tumbled stones round where it stood.
const TOWER_STONES := [Vector2i(9, 65), Vector2i(10, 70), Vector2i(17, 64),
		Vector2i(6, 68)]
## Spoil heaps in the quarry: obsidian too flawed to cut.
const SPOIL := [Vector2i(16, 113), Vector2i(26, 101), Vector2i(36, 101)]

# --- the low road ----------------------------------------------------------------

## The lava fields, and the lava over all of them but a ragged shore of ash.
const FIELDS := Rect2i(64, 66, 44, 52)
const LAVA := Rect2i(67, 69, 39, 46)
## Islands off the causeway, each reached by a spur.
const ISLANDS := [Rect2i(70, 77, 10, 7), Rect2i(94, 95, 10, 7)]
const SPURS := [
	[Vector2i(86, 80), Vector2i(76, 80)],
	[Vector2i(86, 98), Vector2i(98, 98)],
]

# --- the caldera ------------------------------------------------------------------

## The Caldera Gate, the ash plain in front of the Foundry where the roads meet.
const CALDERA_GATE := Rect2i(24, 48, 64, 16)

## The labyrinth -- the Foundry -- 16x9 cells (66x38 tiles) across the north of
## the floor, its mouth in its south wall.
const LABYRINTH_AT := Vector2i(23, 6)
const LABYRINTH_CELLS := Vector2i(16, 9)
const LABYRINTH_MOUTH := 8
const LABYRINTH_SEED := 74
## Down from the maze's mouth onto the Caldera Gate.
const OUT_OF_LABYRINTH := Vector2i(56, 54)

## Where the puzzles go: a wisp in Slagford's north bank that knows the way up the
## high road to a shrine in the quarry; four obsidian statues in the quarry's west;
## a crack in the rock over the terraces; the watchtower's braziers, lit in the
## order its tablet gives; and the vault in the slope behind the watchtower.
const WISP_FROM := Rect2i(17, 127, 8, 4)
const WISP_TO := Rect2i(26, 104, 12, 9)
const RING_ROOM := Rect2i(6, 102, 18, 10)
const CRACK_ROOM := Rect2i(40, 81, 14, 9)
const RITE_ROOM := Rect2i(18, 63, 14, 11)
const VAULT_ROOM := Rect2i(4, 62, 14, 10)

## Named places, for the map screen. The labyrinth is named by [method _add_labyrinth].
const LANDMARKS := {
	"Slagford": SLAGFORD,
	"the Slag Run": SLAG_RUN,
	"the Obsidian Quarry": QUARRY,
	"the Cinder Terraces": TERRACES,
	"the Old Watchtower": WATCHTOWER,
	"the Lava Fields": FIELDS,
	"the Caldera Gate": CALDERA_GATE,
}

const SPAWN_CELL := Vector2i(60, 142)
const STAIRS_CELL := Vector2i(60, 145)
## The teleport gate, on the south street west of the main street; its base is
## three wide.
const TELEPORT_CELL := Vector2i(48, 140)
const TELEPORT_ARRIVAL := Vector2i(48, 141)

## Buildings as [rect, house], see [method _house]. The volcanic band's houses are
## 0 a kiln (3x4), 1 a stone dome (3x3), 2 a tiled roof (4x3), 3 a shop under its
## sign (3x3) and 4 a timber house (3x3); each rect is exactly its house's size.
const BUILDINGS := [
	# The forges, on the north bank.
	[Rect2i(36, 126, 3, 4), 0], [Rect2i(42, 126, 3, 4), 0], [Rect2i(66, 126, 3, 4), 0],
	[Rect2i(72, 127, 3, 3), 1], [Rect2i(86, 127, 3, 3), 4],
	# The south bank's houses and the stores.
	[Rect2i(20, 138, 4, 3), 2], [Rect2i(26, 138, 3, 3), 1], [Rect2i(38, 137, 3, 3), 3],
	[Rect2i(66, 138, 3, 3), 4], [Rect2i(72, 138, 4, 3), 2], [Rect2i(88, 138, 3, 3), 1],
	[Rect2i(22, 144, 3, 3), 4], [Rect2i(34, 144, 3, 3), 1], [Rect2i(76, 144, 3, 3), 1],
	# The quarrymen's hut.
	[Rect2i(30, 110, 3, 3), 4],
]

## Mott and Dace stand in the Foundry's safe zone, so they are placed off it once
## the maze has grown; see [method _build].
const NPCS := [
	{"at": Vector2i(40, 130), "name": "Hagen", "display": "Hagen the master smith",
		"look": "SamuraiBlue", "flag": &"met_hagen", "dialogue": "res://resources/dialogue/hagen.tres"},
	{"at": Vector2i(60, 128), "name": "Petra", "display": "Petra of the Army",
		"look": "GladiatorBlue", "flag": &"met_petra", "dialogue": "res://resources/dialogue/petra.tres"},
	{"at": Vector2i(39, 140), "name": "Ilse", "display": "Ilse the ironmonger", "look": "Woman",
		"flag": &"", "shop": "slagford_stores"},
	{"at": Vector2i(46, 129), "name": "Apprentice", "display": "a smith's apprentice", "look": "Boy",
		"flag": &"", "lines": [
			"Master Hagen says the Run's the best fire on the castle. It never goes out and it never wants feeding. It just wants watching.",
			"An Army man bought a sword off us last week and paid in advance for the next one. He hasn't come back for it. They never do, Master says.",
		]},
	{"at": Vector2i(80, 143), "name": "Smelter", "display": "a smelter", "look": "Villager5",
		"flag": &"", "lines": [
			"Two roads to the caldera. The high road's for people who want to arrive. The low road's for people in a hurry.",
			"The Army went up the low road. Twelve of them, in step, singing. You could hear them from here until you couldn't.",
		]},
	{"at": Vector2i(22, 108), "name": "Quarryman", "display": "a quarryman", "look": "Caveman2",
		"flag": &"", "lines": [
			"Obsidian. Holds an edge like nothing else and breaks like nothing else. Hagen buys every flawless block we cut, which is one in thirty.",
			"The golems were statues once, they say. Somebody's statues. Now they're nobody's, and they don't like being quarried round.",
		]},
	{"at": Vector2i(48, 60), "name": "Scout", "display": "a scout", "look": "Hunter",
		"flag": &"", "lines": [
			"Both roads end here, whichever you took. Everyone who comes up says the other one would've been quicker.",
			"That's the Foundry. The Army went in a week ago. The ones who came out went back down the high road, slowly, and didn't stop to talk.",
		]},
]

## Three on the high road and two on islands off the low road, both gilded: the
## near island's holds the band's own blade, a floor before any forge-town sells
## one, and drops you into the Foundry; the far one's calls the drakes.
const CHESTS := [
	{"at": Vector2i(10, 111), "item": &"whetstone", "amount": 3,
		"flag": &"chest_slagford_quarry"},
	{"at": Vector2i(54, 88), "item": &"health_potion", "amount": 3,
		"flag": &"chest_slagford_terraces"},
	{"at": Vector2i(22, 73), "item": &"ember_scroll", "amount": 2,
		"flag": &"chest_slagford_watchtower"},
	{"at": Vector2i(73, 80), "item": &"emberforged_blade", "amount": 1,
		"flag": &"chest_slagford_island", "gilded": true, "trap": &"teleport"},
	{"at": Vector2i(100, 98), "item": &"kingdom_signet", "amount": 1,
		"flag": &"chest_slagford_far_island", "gilded": true, "trap": &"alarm"},
]
## The Foundry's own, at one of its dead ends.
const LABYRINTH_CHEST := {"item": &"health_potion", "amount": 3,
	"flag": &"chest_slagford_foundry"}

## Fifteen, which is [method FloorTuning.monster_count] for this floor -- none in
## Slagford. Golems in the quarry, because Hagen's job wants three of them gone,
## and drakes thickest on the low road's causeway.
const MONSTERS := [
	# The high road: eight in a long walk.
	[Vector2i(18, 106), &"stone_golem"],
	[Vector2i(30, 104), &"stone_golem"],
	[Vector2i(36, 112), &"stone_golem"],
	[Vector2i(10, 104), &"ember_drake"],
	[Vector2i(32, 86), &"stone_golem"],
	[Vector2i(48, 90), &"ember_drake"],
	[Vector2i(13, 66), &"stone_golem"],
	[Vector2i(26, 69), &"ember_drake"],
	# The low road: five in half the walk.
	[Vector2i(86, 112), &"ember_drake"],
	[Vector2i(86, 101), &"ember_drake"],
	[Vector2i(86, 90), &"stone_golem"],
	[Vector2i(86, 76), &"ember_drake"],
	[Vector2i(86, 67), &"ember_drake"],
	# The Caldera Gate.
	[Vector2i(40, 56), &"ember_drake"],
	[Vector2i(72, 55), &"stone_golem"],
]
const LABYRINTH_MONSTERS := [&"ember_drake", &"stone_golem", &"ember_drake"]


func _init() -> void:
	floor_number = FLOOR_NUMBER
	size = SIZE
	biome_path = BIOME_PATH
	out_path = OUT_PATH


func _build() -> Node2D:
	var map := _new_map("Floor74", &"floor_74", "Floor 74 - Slagford")
	_name_places(map, LANDMARKS)

	_carve(SLAGFORD, _biome.floor_tile)
	_carve_cave(QUARRY, _biome.floor_tile, 0.10, 3, 0.4)
	_carve_cave(TERRACES, _biome.floor_alt_tile, 0.10, 4, 1.7)
	_carve_cave(WATCHTOWER, _biome.floor_tile, 0.10, 3, 2.9)
	_carve_cave(CALDERA_GATE, _biome.floor_tile, 0.08, 4, 0.9)
	_carve_cave(FIELDS, _biome.floor_tile, 0.10, 5, 2.2)
	# The lava goes over the fields first and the causeway and islands are carved
	# back out of it, so the low road is the only ground across.
	_block_cells(_ellipse(LAVA, 0.10, 5, 0.6), _biome.liquid_tile)
	for island: Rect2i in ISLANDS:
		_carve_cave(island, _biome.floor_alt_tile, 0.08, 3, 0.0)
	for spur: Array in SPURS:
		_carve_path(spur, 3)
	_carve_path(HIGH_ROAD, 3)
	_carve_path(LOW_ROAD, 3)
	_carve_path(QUARRY_TO_TERRACES, 3)
	_carve_path(TERRACES_TO_TOWER, 3)
	_carve_path(TOWER_TO_GATE, 3)
	_grow_labyrinth(LABYRINTH_AT, LABYRINTH_CELLS, Side.NORTH, LABYRINTH_MOUTH, LABYRINTH_SEED)
	_carve_path([_lab.doorstep, OUT_OF_LABYRINTH], 3)

	for street: Rect2i in [NORTH_STREET, SOUTH_STREET, MAIN_STREET]:
		_pave(street, _biome.path_tile)
	_block(SLAG_RUN, _biome.liquid_tile)
	for bridge: Rect2i in BRIDGES:
		_carve(bridge, _biome.path_tile)
	for cell: Vector2i in TOWER_STONES + SPOIL:
		_block(Rect2i(cell, Vector2i.ONE), _biome.obstacle_tile)
	for building: Array in BUILDINGS:
		_house(building[0], building[1])

	var npcs := NPCS.duplicate()
	npcs.append_array(_survivors())
	var chest_cells: Array[Vector2i] = []
	for entry in CHESTS:
		chest_cells.append(entry["at"])
	var keep_out: Array[Vector2i] = [SPAWN_CELL, STAIRS_CELL, TELEPORT_CELL, FORK]
	for entry in npcs:
		keep_out.append(entry["at"])
	_new_puzzles(chest_cells, keep_out)
	_pin(_puzzles.pin_wisp(WISP_FROM, WISP_TO), "the wisp")
	_pin(_puzzles.pin_statues(RING_ROOM), "the statues")
	_pin(_puzzles.pin_crack(CRACK_ROOM, Vector2i.UP), "the cracked wall")
	_pin(_puzzles.pin_rite(RITE_ROOM, Rite.ORDERED), "the braziers")
	_pin(_puzzles.pin_vault(VAULT_ROOM, Vector2i.UP), "the vault")
	_join_walls()

	# Every arrival but the gate's lands by the stairs: up them, back down them, or
	# waking in Slagford after losing to Ignath.
	_add_spawns(map, {
		&"default": SPAWN_CELL, &"from_below": SPAWN_CELL, &"from_above": SPAWN_CELL,
		&"gate": TELEPORT_ARRIVAL,
	})
	_add_stairs(map, STAIRS_CELL)
	_add_teleport_gate(map, TELEPORT_CELL)
	for entry in npcs:
		_add_npc(map, entry)
	for index in CHESTS.size():
		_add_chest(map, index, CHESTS[index])
	for index in MONSTERS.size():
		_add_monster(map, index, MONSTERS[index][0], MONSTERS[index][1])
	_add_labyrinth(map, "the Foundry", LABYRINTH_MONSTERS, MONSTERS.size(), LABYRINTH_CHEST,
			CHESTS.size())
	_place_puzzles(map)
	_add_boss_gate(map, Vector2i.ZERO, BOSS_NAME, "the labyrinth door")
	_add_player(map, SPAWN_CELL)
	return map


## What is left of the Army's raid, sitting out the Foundry in its safe zone. The
## room is a 2x2 block of maze cells opened into one, so its middle two rows and
## columns -- where the walls between the four cells stood -- are never in front of
## a doorway: they stand there, clear of the fire.
func _survivors() -> Array:
	var camp: Rect2i = _lab.camp_room
	return [
		{"at": camp.position + Vector2i(2, 1), "name": "Mott", "display": "Sergeant Mott of the Army",
			"look": "Knight", "flag": &"", "dialogue": "res://resources/dialogue/mott.tres"},
		{"at": camp.position + Vector2i(5, 2), "name": "Dace", "display": "Dace of the Army",
			"look": "RedGladiator", "flag": &"", "lines": [
				"Twelve went in. Commander Vorst said a raid that waits for a scouting report is a raid that never happens. He said it at the door.",
				"Mott says we go down when we can walk past the drakes. I can walk. I just can't make myself go back past that door.",
			]},
	]
