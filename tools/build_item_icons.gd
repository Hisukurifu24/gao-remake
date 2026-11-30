extends SceneTree
## The bag's icons: one 16x16 PNG per item in assets/icons/items/, cut from the
## Ninja Adventure pack where it draws the thing and drawn here where it doesn't.
##
##   "$GODOT" --headless --path . --script res://tools/build_item_icons.gd
##
## Every icon is padded onto the same 16x16 canvas, centred, so every screen that
## draws one -- the bag, a shop row, the battle menu -- draws it at its own size.
## The pack's sprites are anything from 6x17 to 9x11, and a TextureRect that
## fits a 9x11 potion to a 16x16 box scales it by 1.45: no pixel the same size as
## its neighbour.
##
## The pack has no armour, rings or lanterns in its item set, so those four are
## pixel tables below, drawn in the pack's construction -- a one-pixel ink outline,
## a lit edge and a shaded one. Adding an item: a row in [constant ICONS] (a pack
## path, or a table and palette in [constant DRAWN]), then run this and point the
## item's .tres at the PNG. The inventory test refuses an icon that isn't here.

const OUT := "res://assets/icons/items"
const PACK := "res://assets/ninja_adventure/Items/"
const SIZE := 16

## Item id -> the pack sprite it is drawn as, or "" for one of [constant DRAWN].
const ICONS := {
	&"bronze_sword": "Weapons/Sword2/Sprite.png",
	&"kobold_blade": "Weapons/Katana/Sprite.png",
	&"iron_mace": "Weapons/Hammer/Sprite.png",
	&"frostbreaker_maul": "Weapons/Hammer/Sprite.png",
	# Hub counters' steel for the other styles
	&"heronbill_rapier": "Weapons/Rapier/Sprite.png",
	&"peatcutters_maul": "Weapons/Hammer/Sprite.png",
	&"icicle_estoc": "Weapons/Rapier/Sprite.png",
	&"hoarfrost_tachi": "Weapons/Katana/Sprite.png",
	&"slagglass_katana": "Weapons/Katana/Sprite.png",
	&"anvilhead_hammer": "Weapons/Hammer/Sprite.png",
	&"galecrest_saber": "Weapons/Ninjaku/Sprite.png",
	&"thunderhead_maul": "Weapons/Hammer/Sprite.png",
	&"rubyvein_estoc": "Weapons/Rapier/Sprite.png",
	&"wardkeepers_tachi": "Weapons/Ninjaku/Sprite.png",
	&"keepbreaker_maul": "Weapons/Hammer/Sprite.png",
	&"briar_rapier": "Weapons/Rapier/Sprite.png",
	&"ashlow_falchion": "Weapons/Katana/Sprite.png",
	&"shaftmans_cutlass": "Weapons/Ninjaku/Sprite.png",
	&"orebreaker_hammer": "Weapons/Hammer/Sprite.png",
	&"anneal_blade": "Weapons/BigSword/Sprite.png",
	&"heartwood_blade": "Weapons/Sword2/Sprite.png",
	&"deepiron_blade": "Weapons/Rapier/Sprite.png",
	&"drowned_blade": "Weapons/BigSword/Sprite.png",
	&"windscour_blade": "Weapons/Ninjaku/Sprite.png",
	&"palefire_blade": "Weapons/Sword2/Sprite.png",
	&"forgeeye_blade": "Weapons/BigSword/Sprite.png",
	&"stormcrest_blade": "Weapons/Rapier/Sprite.png",
	&"regents_second_blade": "Weapons/Katana/Sprite.png",
	&"leather_coat": "",
	&"blackwyrm_coat": "",
	&"reeves_oilskin": "",
	&"caravan_burnous": "",
	&"tarnfisher_parka": "",
	&"slagforged_mail": "",
	&"falconers_cloak": "",
	&"vigil_plate": "",
	&"guard_ring": "",
	&"swift_charm": "Resource/feather.png",
	&"small_potion": "Potion/WaterPot.png",
	&"health_potion": "Potion/LifePot.png",
	&"antidote": "Potion/Medipack.png",
	&"whetstone": "Resource/BarIron.png",
	&"boar_hide": "Food/Beaf.png",
	&"wolf_fang": "Food/SeedLargeWhite.png",
	&"kobold_fang": "Food/SeedLarge.png",
	&"bat_wing": "Food/TeaLeaf.png",
	&"nepent_ovule": "Food/SeedBig1.png",
	&"lizard_scale": "Resource/GemGreen.png",
	&"drake_scale": "Resource/GemRed.png",
	&"golem_core": "Resource/Rock.png",
	&"spirit_ash": "Resource/GemPurple.png",
	&"raid_tag": "Other/Stamp.png",
	&"dorrans_letter": "Other/Letter.png",
	&"warden_seal": "Other/Letter3.png",
	&"foremans_lantern": "",
	&"meridian_ring": "",
	&"ropeleaders_band": "",
	&"commanders_signet": "",
	&"bridgewardens_charm": "Resource/feather.png",
	&"archivists_brooch": "",
	# Villages' specialities
	&"clover_charm": "Resource/Grass.png",
	&"meadow_honey": "Food/Honey.png",
	&"wolfskin_cloak": "",
	&"bark_tonic": "Resource/Branch.png",
	&"delvers_pick": "Weapons/Pickaxe/Sprite.png",
	&"glowcap_broth": "Potion/MilkPot.png",
	&"kingdom_signet": "",
	&"hourglass_sand": "Object/Hourglass.png",
	&"lizardhide_vest": "",
	&"marsh_remedy": "Object/Gourd.png",
	&"glass_scimitar": "Weapons/Katana/Sprite.png",
	&"oasis_water": "Resource/Water.png",
	&"snowfur_mantle": "",
	&"smoked_char": "Food/Fish.png",
	&"emberforged_blade": "Weapons/Sword2/Sprite.png",
	&"ember_scroll": "Scroll/ScrollFire.png",
	&"skyglass_pendant": "Resource/GemYellow.png",
	&"gale_scroll": "Scroll/ScrollThunder.png",
	&"palace_guard_coat": "",
	&"royal_elixir": "Potion/Heart.png",
	# Travel, and the duellist's wager
	&"teleport_stone": "",
	&"duelists_rapier": "Weapons/Rapier/Sprite.png",
	# Floor bosses' trophies
	&"tusked_cleaver": "Weapons/Axe/Sprite.png",
	&"fieldwarden_band": "",
	&"thornbark_blade": "Weapons/Club/Sprite.png",
	&"mossweave_coat": "",
	&"gloomsteel_edge": "Weapons/Rapier/Sprite.png",
	&"echo_ring": "",
	&"relic_sabre": "Weapons/Ninjaku/Sprite.png",
	&"crumbled_aegis": "",
	&"bogfang_blade": "Weapons/Sai/Sprite.png",
	&"mirescale_ring": "",
	&"duneglass_saber": "Weapons/Katana/Sprite.png",
	&"sunbleached_wrap": "",
	&"rimebite_edge": "Weapons/Sword2/Sprite.png",
	&"frostlink_band": "",
	&"cinderheart_blade": "Weapons/BigSword/Sprite.png",
	&"obsidian_plate": "",
	&"zephyr_edge": "Weapons/Fork/Sprite.png",
	&"cloudsilk_cloak": "",
	&"crimson_guard_blade": "Weapons/Katana/Sprite.png",
	&"royal_guards_signet": "",
}

## Item id -> a colour the sprite's pale, unsaturated pixels -- a blade's steel --
## are multiplied by, for a piece drawn as another's sprite in another metal.
const TINTS := {
	&"heartwood_blade": Color(0.62, 0.95, 0.5),
	&"glass_scimitar": Color(0.62, 0.92, 1.0),
	&"emberforged_blade": Color(1.0, 0.62, 0.38),
	&"drowned_blade": Color(0.58, 0.82, 0.74),
	&"windscour_blade": Color(1.0, 0.86, 0.6),
	&"palefire_blade": Color(0.8, 0.93, 1.0),
	&"forgeeye_blade": Color(1.0, 0.78, 0.52),
	&"stormcrest_blade": Color(0.72, 0.88, 1.0),
	&"regents_second_blade": Color(1.0, 0.5, 0.48),
	&"bridgewardens_charm": Color(0.78, 0.9, 1.0),
	&"thornbark_blade": Color(0.7, 0.9, 0.55),
	&"duelists_rapier": Color(0.9, 0.85, 1.0),
	&"gloomsteel_edge": Color(0.55, 0.55, 0.7),
	&"relic_sabre": Color(1.0, 0.85, 0.5),
	&"bogfang_blade": Color(0.65, 0.85, 0.6),
	&"duneglass_saber": Color(1.0, 0.9, 0.7),
	&"rimebite_edge": Color(0.75, 0.92, 1.0),
	&"cinderheart_blade": Color(1.0, 0.6, 0.4),
	&"zephyr_edge": Color(0.8, 0.95, 1.0),
	&"crimson_guard_blade": Color(1.0, 0.45, 0.45),
	&"heronbill_rapier": Color(0.78, 0.88, 0.8),
	&"peatcutters_maul": Color(0.8, 0.68, 0.52),
	&"icicle_estoc": Color(0.8, 0.95, 1.0),
	&"hoarfrost_tachi": Color(0.72, 0.86, 1.0),
	&"slagglass_katana": Color(0.55, 0.5, 0.62),
	&"anvilhead_hammer": Color(1.0, 0.66, 0.45),
	&"galecrest_saber": Color(0.86, 0.95, 1.0),
	&"thunderhead_maul": Color(0.7, 0.76, 1.0),
	&"rubyvein_estoc": Color(1.0, 0.55, 0.55),
	&"wardkeepers_tachi": Color(1.0, 0.62, 0.55),
	&"keepbreaker_maul": Color(0.95, 0.5, 0.5),
	&"briar_rapier": Color(0.72, 0.9, 0.62),
	&"ashlow_falchion": Color(0.82, 0.78, 0.66),
	&"shaftmans_cutlass": Color(0.78, 0.74, 0.7),
	&"orebreaker_hammer": Color(0.7, 0.64, 0.6),
}

const INK := "141b1b"

## A coat from the front, drawn as its left half and mirrored: o ink, c lit, a
## cloth, b shade, d the opening down the middle, e the belt.
const COAT_HALF := [
	"........",
	"....oooo",
	"..oocaad",
	".ocaaaad",
	"ocaaaaad",
	"ocaoaaad",
	"ocaoaaad",
	"ocaoaaad",
	"ocaoeeee",
	"obaobaad",
	"obaobaad",
	"oooobaad",
	"...obaad",
	"...obbbd",
	"...ooooo",
	"........",
]

const RING := [
	"................",
	"................",
	"................",
	"......oooo......",
	"....oocaaaoo....",
	"...ocaoooobao...",
	"..ocao....obao..",
	"..oao......obo..",
	"..oao......obo..",
	"..oabo....obbo..",
	"...obboooobbo...",
	"....oobbbboo....",
	"......oooo......",
	"................",
	"................",
	"................",
]

## A teleport stone: a cut crystal standing on its point. o ink, c the lit facet,
## a and b the faces, d the dark one.
const CRYSTAL := [
	"................",
	".......oo.......",
	"......ocao......",
	".....occaao.....",
	"....occaaabo....",
	"...occcaaabbo...",
	"...ocaaaabbbo...",
	"..ocaaaaabbbdo..",
	"..oaaaaabbbbdo..",
	"...oaaaabbbdo...",
	"...oaaabbbbdo...",
	"....oaabbbdo....",
	".....oabbdo.....",
	"......obdo......",
	".......oo.......",
	"................",
]

const LANTERN := [
	"................",
	"......oooo......",
	".....o....o.....",
	"....oooooooo....",
	"...ommmmmmmmo...",
	"....oddddddo....",
	"....oylllyyo....",
	"....oyllfyyo....",
	"....oylffyyo....",
	"....oyyffyyo....",
	"....oyyyyyyo....",
	"....oddddddo....",
	"...ommmmmmmmo...",
	"....oooooooo....",
	"................",
	"................",
]

## Item id -> [table, palette]. A table is 16 rows of 16 (or, mirrored, 8).
var DRAWN := {
	&"leather_coat": [_mirror(COAT_HALF),
			{"c": "c8895a", "a": "a0673f", "b": "7a4a2c", "d": "4e2e1c", "e": "d8b26a"}],
	&"blackwyrm_coat": [_mirror(COAT_HALF),
			{"c": "6b7486", "a": "454c5c", "b": "2e3340", "d": "1b1f26", "e": "a33c3c"}],
	&"guard_ring": [RING, {"c": "ffffff", "a": "c9d4d8", "b": "7d8c94"}],
	&"wolfskin_cloak": [_mirror(COAT_HALF),
			{"c": "b8b8b0", "a": "8c8a84", "b": "625f5a", "d": "3a3836", "e": "c8a46a"}],
	&"reeves_oilskin": [_mirror(COAT_HALF),
			{"c": "9a9a5a", "a": "6e7040", "b": "4a4c2c", "d": "2c2e1a", "e": "c89a4a"}],
	&"lizardhide_vest": [_mirror(COAT_HALF),
			{"c": "8fb86a", "a": "5f8a48", "b": "3f6034", "d": "263c22", "e": "b0884a"}],
	&"snowfur_mantle": [_mirror(COAT_HALF),
			{"c": "ffffff", "a": "dfe6f0", "b": "aab6c8", "d": "6c7a90", "e": "7aa4d8"}],
	&"palace_guard_coat": [_mirror(COAT_HALF),
			{"c": "e0605a", "a": "b23a36", "b": "7e2426", "d": "4a1418", "e": "f0c860"}],
	&"kingdom_signet": [RING, {"c": "fff2b0", "a": "e0b84a", "b": "a07a2a"}],
	&"meridian_ring": [RING, {"c": "ffe0b0", "a": "d88a3a", "b": "8e4e22"}],
	&"caravan_burnous": [_mirror(COAT_HALF),
			{"c": "fbf2dc", "a": "e2d2ae", "b": "b4a07a", "d": "6e5c3e", "e": "3c7cc0"}],
	&"tarnfisher_parka": [_mirror(COAT_HALF),
			{"c": "c4d2dc", "a": "8ea4b6", "b": "62788c", "d": "38485a", "e": "f2f6fa"}],
	&"ropeleaders_band": [RING, {"c": "e8f4ff", "a": "8fb4d8", "b": "4a6e94"}],
	&"slagforged_mail": [_mirror(COAT_HALF),
			{"c": "8a7f7a", "a": "5e5552", "b": "3e3838", "d": "241f22", "e": "e0703a"}],
	&"commanders_signet": [RING, {"c": "d8e0d0", "a": "8a9a80", "b": "4e5a48"}],
	&"falconers_cloak": [_mirror(COAT_HALF),
			{"c": "c9b28a", "a": "9a8260", "b": "6a5640", "d": "3e3226", "e": "eef4fa"}],
	&"vigil_plate": [_mirror(COAT_HALF),
			{"c": "d4d8dc", "a": "a2a8b0", "b": "6c727c", "d": "3a3e46", "e": "c8323a"}],
	&"archivists_brooch": [RING, {"c": "ffb4b0", "a": "d0484a", "b": "7e1e26"}],
	&"foremans_lantern": [LANTERN,
			{"m": "c9944c", "d": "7a4f2e", "y": "ffd27a", "l": "fff4c8", "f": "f08a3c"}],
	&"teleport_stone": [CRYSTAL,
			{"c": "e8fbff", "a": "7fd6f0", "b": "3a8ec0", "d": "1f4e80"}],
	&"fieldwarden_band": [RING, {"c": "e4f7c8", "a": "86c25a", "b": "467a30"}],
	&"mossweave_coat": [_mirror(COAT_HALF),
			{"c": "9cbf6a", "a": "6c9248", "b": "48683a", "d": "2a3e24", "e": "8a6a3e"}],
	&"echo_ring": [RING, {"c": "e6dcf4", "a": "9a88c0", "b": "5a4a7e"}],
	&"crumbled_aegis": [_mirror(COAT_HALF),
			{"c": "f0d6a0", "a": "d0aa6a", "b": "9a7442", "d": "5e4426", "e": "7a5030"}],
	&"mirescale_ring": [RING, {"c": "c8f0e0", "a": "4aa088", "b": "24604e"}],
	&"sunbleached_wrap": [_mirror(COAT_HALF),
			{"c": "ffffff", "a": "efe6d0", "b": "c8b890", "d": "8a7a54", "e": "d0883a"}],
	&"frostlink_band": [RING, {"c": "ffffff", "a": "a8dcf8", "b": "5a94c8"}],
	&"obsidian_plate": [_mirror(COAT_HALF),
			{"c": "5a5466", "a": "36323e", "b": "221f28", "d": "121016", "e": "e0603a"}],
	&"cloudsilk_cloak": [_mirror(COAT_HALF),
			{"c": "ffffff", "a": "e4f0fa", "b": "b0c8e0", "d": "7090b0", "e": "f0d070"}],
	&"royal_guards_signet": [RING, {"c": "ffe8a0", "a": "e0a040", "b": "b8303a"}],
}


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var failed := 0
	for id: StringName in ICONS:
		var icon := _icon(id)
		if icon == null:
			failed += 1
			continue
		var path := ProjectSettings.globalize_path("%s/%s.png" % [OUT, id])
		if icon.save_png(path) != OK:
			push_error("build_item_icons: can't write %s" % path)
			failed += 1
	print("build_item_icons: %d icons, %d failed" % [ICONS.size() - failed, failed])
	quit(1 if failed > 0 else 0)


func _icon(id: StringName) -> Image:
	var canvas := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var source := String(ICONS[id])
	if source.is_empty():
		var drawn: Array = DRAWN[id]
		_paint(canvas, drawn[0], drawn[1])
		return canvas
	var sprite := Image.load_from_file(ProjectSettings.globalize_path(PACK + source))
	if sprite == null:
		push_error("build_item_icons: %s has no sprite at %s" % [id, source])
		return null
	sprite.convert(Image.FORMAT_RGBA8)
	var used := sprite.get_used_rect()
	if used.size.x > SIZE or used.size.y > SIZE:
		push_error("build_item_icons: %s is %s, bigger than a tile" % [source, used.size])
		return null
	# Centred, rounding down: an odd margin goes to the right and the bottom.
	var at := (Vector2i(SIZE, SIZE) - used.size) / 2
	canvas.blit_rect(sprite, used, at)
	if TINTS.has(id):
		_tint(canvas, TINTS[id])
	return canvas


func _tint(canvas: Image, by: Color) -> void:
	for y in SIZE:
		for x in SIZE:
			var pixel := canvas.get_pixel(x, y)
			if pixel.a > 0.0 and pixel.s < 0.2 and pixel.v > 0.45:
				canvas.set_pixel(x, y, Color(pixel.r * by.r, pixel.g * by.g, pixel.b * by.b, pixel.a))


func _paint(canvas: Image, table: Array, palette: Dictionary) -> void:
	for y in table.size():
		var row: String = table[y]
		for x in row.length():
			var key := row[x]
			if key == ".":
				continue
			canvas.set_pixel(x, y, Color(INK if key == "o" else palette[key]))


func _mirror(half: Array) -> Array:
	var rows := []
	for row: String in half:
		var back := ""
		for i in range(row.length() - 1, -1, -1):
			back += row[i]
		rows.append(row + back)
	return rows
