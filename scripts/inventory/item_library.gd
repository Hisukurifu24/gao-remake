class_name ItemLibrary
## Every [Item] in the game, by id.
##
## The bridge between the ids that already float around the codebase --
## [member EnemyType.loot], [Chest.item_id], a [DialogueEffect]'s GIVE_ITEM --
## and the resources they name. Nothing outside this file should build a path to
## a .tres; ask here instead, and a renamed file breaks in one place.
##
## Listed explicitly rather than scanned from the directory, for the same reason
## [SkillLibrary] and [constant FloorRegistry.AUTHORED] are: [code]res://[/code]
## directory listing is unreliable in exported builds.
##
## Adding an item is a .tres in [code]resources/items/[/code], an entry in
## [constant ITEMS], and an icon from [code]tools/build_item_icons.gd[/code].

const ITEM_PATH := "res://resources/items/%s.tres"

const ITEMS: PackedStringArray = [
	# Consumables
	"small_potion", "health_potion", "antidote", "whetstone",
	# Weapons
	"bronze_sword", "kobold_blade", "anneal_blade", "heartwood_blade", "deepiron_blade",
	"drowned_blade", "windscour_blade", "palefire_blade", "forgeeye_blade", "stormcrest_blade", "regents_second_blade",
	"iron_mace", "frostbreaker_maul",
	# Hub counters' steel for the other styles, past where their boss trophies run out
	"heronbill_rapier", "peatcutters_maul", "icicle_estoc", "hoarfrost_tachi", "slagglass_katana",
	"anvilhead_hammer", "galecrest_saber", "thunderhead_maul", "rubyvein_estoc", "wardkeepers_tachi",
	"keepbreaker_maul", "briar_rapier", "ashlow_falchion",
	"shaftmans_cutlass", "orebreaker_hammer",
	# Armor
	"leather_coat", "blackwyrm_coat", "reeves_oilskin", "caravan_burnous", "tarnfisher_parka",
	"slagforged_mail", "falconers_cloak", "vigil_plate",
	# Accessories
	"guard_ring", "swift_charm", "warden_seal", "foremans_lantern", "meridian_ring",
	"ropeleaders_band", "commanders_signet", "bridgewardens_charm", "archivists_brooch",
	# Materials -- every monster's drop table points at one of these
	"boar_hide", "wolf_fang", "bat_wing", "nepent_ovule", "kobold_fang",
	"lizard_scale", "drake_scale", "golem_core", "spirit_ash",
	# Key items
	"raid_tag", "dorrans_letter",
	# Villages' specialities -- each band's own, sold only at its villages' counter
	# (ShopLibrary.village_shop), a wearable sidegrade and a consumable apiece
	"clover_charm", "meadow_honey", "wolfskin_cloak", "bark_tonic", "delvers_pick",
	"glowcap_broth", "kingdom_signet", "hourglass_sand", "lizardhide_vest", "marsh_remedy",
	"glass_scimitar", "oasis_water", "snowfur_mantle", "smoked_char", "emberforged_blade",
	"ember_scroll", "skyglass_pendant", "gale_scroll", "palace_guard_coat", "royal_elixir",
	# Travel
	"teleport_stone",
	# A camp duellist's wager
	"duelists_rapier",
	# Floor bosses' trophies -- Bestiary.BOSS_TROPHIES, a pair per band, never sold
	"tusked_cleaver", "fieldwarden_band", "thornbark_blade", "mossweave_coat",
	"gloomsteel_edge", "echo_ring", "relic_sabre", "crumbled_aegis",
	"bogfang_blade", "mirescale_ring", "duneglass_saber", "sunbleached_wrap",
	"rimebite_edge", "frostlink_band", "cinderheart_blade", "obsidian_plate",
	"zephyr_edge", "cloudsilk_cloak", "crimson_guard_blade", "royal_guards_signet",
]

static var _cache: Dictionary[StringName, Item] = {}
static var _all: Array[Item] = []


## The item [param id] names, or null (with an error) if there is no such thing.
## A null return is always a content bug -- an id in a loot table or a dialogue
## effect that never got a resource -- so it is loud rather than silent.
static func get_item(id: StringName) -> Item:
	if id == &"":
		return null
	if _cache.has(id):
		return _cache[id]
	var path := ITEM_PATH % id
	if not ResourceLoader.exists(path):
		push_error("ItemLibrary: no such item '%s'" % id)
		return null
	var item: Item = load(path)
	if item == null:
		push_error("ItemLibrary: '%s' failed to load" % id)
		return null
	_cache[id] = item
	return item


static func exists(id: StringName) -> bool:
	return id != &"" and ResourceLoader.exists(ITEM_PATH % id)


## Every item, in the order [constant ITEMS] lists them.
static func all() -> Array[Item]:
	if _all.is_empty():
		for id in ITEMS:
			var item := get_item(StringName(id))
			if item != null:
				_all.append(item)
	return _all
