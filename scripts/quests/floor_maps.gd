class_name FloorMaps
## Argo's trade: the whole map of a floor you have cleared, for Col.
##
## A cleared floor is still worth going back to -- the chests you walked past, a
## puzzle left unsolved, a cracked wall, a village's jobs -- and her map is how
## you find them without walking every corridor again. Buying one sets
## [code]argo_map_<n>[/code], and from then on every map of that floor charts
## itself on arrival ([method chart]): every open cell and the rock round it, as
## seen but not walked, the labyrinth's passages dimly in its dark too. The
## monsters are still there.
##
## [b]Only cleared floors.[/b] The front line is yours to find; she sells what the
## clearers already know. [b]The price is half a floor's hunting[/b] ([method
## price]): cheap low down, and never more than going back for it would earn.
##
## Bought from a list, not a conversation: there can be ninety floors to choose
## from. Her menu's [code]SELL_MAPS[/code] effect asks for it
## ([signal EventBus.maps_requested]), and the teleport gate's list
## ([code]ui/gate_menu.gd[/code]) opens in her shop's mode once the box closes.
## This file owns the rules: what is on offer, what it costs, buying it.

## What a floor's map is, as a flag.
const FLAG_FORMAT := "argo_map_%d"


static func flag(floor_number: int) -> StringName:
	return StringName(FLAG_FORMAT % floor_number)


## What floor [param floor_number]'s map costs: half the Col its monsters carry.
static func price(floor_number: int) -> int:
	return maxi(1, FloorTuning.kill_col(floor_number) * FloorTuning.monster_count(floor_number) / 2)


## Whether she will sell [param floor_number]'s map right now: cleared, and not
## already yours.
static func on_offer(floor_number: int) -> bool:
	return floor_number >= 1 and floor_number <= FloorTuning.TOP_FLOOR \
			and GameState.is_floor_cleared(floor_number) and not is_owned(floor_number)


static func is_owned(floor_number: int) -> bool:
	return GameState.has_flag(flag(floor_number))


## Every floor whose map is on offer, lowest first.
static func offers() -> Array[int]:
	var floors: Array[int] = []
	for n in range(1, FloorTuning.TOP_FLOOR + 1):
		if on_offer(n):
			floors.append(n)
	return floors


## Why [param floor_number]'s map can't be bought now, or empty if it can.
static func refusal(floor_number: int) -> String:
	if is_owned(floor_number):
		return "Already yours."
	if not on_offer(floor_number):
		return "Not until it's cleared."
	if not GameState.can_afford(price(floor_number)):
		return "Not enough col."
	return ""


## Buys [param floor_number]'s map: all or nothing, refused for any [method
## refusal]. Returns whether it was bought.
static func buy(floor_number: int) -> bool:
	if not refusal(floor_number).is_empty():
		return false
	if not GameState.spend_col(price(floor_number)):
		return false
	GameState.set_flag(flag(floor_number))
	return true


## Charts [param map] whole if its floor's map is bought: every cell a body can
## stand on and everything beside it, as explored. Returns how many cells were
## new. What a cracked wall hides is rock, and stays rock on the map.
static func chart(map: GameMap) -> int:
	if map.floor_number <= 0 or map.map_id == &"" or not is_owned(map.floor_number):
		return 0
	var walls := map.get_node_or_null("Walls") as TileMapLayer
	var ground := map.get_node_or_null("Ground") as TileMapLayer
	if walls == null or ground == null:
		return 0
	var seen: Dictionary[Vector2i, bool] = {}
	var area := walls.get_used_rect().merge(ground.get_used_rect())
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var cell := Vector2i(x, y)
			if walls.get_cell_source_id(cell) != -1 or ground.get_cell_source_id(cell) == -1:
				continue
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					seen[cell + Vector2i(dx, dy)] = true
	var cells: Array[Vector2i] = []
	cells.assign(seen.keys())
	return GameState.explore(map.map_id, cells)
