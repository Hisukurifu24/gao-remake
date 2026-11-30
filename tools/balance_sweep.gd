extends Node
## The climb measured floor by floor, where the combat test's balance section fights
## nine floors. A player who killed every floor's [method FloorTuning.monster_count]
## and its boss on the way up -- each kill paying what [method CombatMath.xp_share]
## lets it at the level they were then, and the mastery the kills give -- fights
## each floor's boss, bare-handed as the balance section does and again in the best
## gear the shops sell by then. Prints a table; checks nothing.
##
##     "$GODOT" --headless --path . res://tools/balance_sweep.tscn
##     "$GODOT" --headless --path . res://tools/balance_sweep.tscn -- --from=40 --to=60 --trials=12
##     "$GODOT" --headless --path . res://tools/balance_sweep.tscn -- --curve
##
## [code]--curve[/code] prints only the levels, with no fights: seconds, not minutes.
## Run it as a scene: the autoloads it reads don't exist under --script.

var _trials := 8
var _from := 1
var _to := FloorTuning.TOP_FLOOR
var _curve_only := false
## Only every this many floors (and the top) are fought; the climb still counts them all.
var _every := 1
## Every item a shelf sells, read once.
var _wares: Array[Item] = []
## The climb so far: the level reached and the XP into it.
var _level := 1
var _xp := 0


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--trials="):
			_trials = int(arg.get_slice("=", 1))
		elif arg.begins_with("--from="):
			_from = int(arg.get_slice("=", 1))
		elif arg.begins_with("--to="):
			_to = int(arg.get_slice("=", 1))
		elif arg == "--curve":
			_curve_only = true
		elif arg.begins_with("--every="):
			_every = int(arg.get_slice("=", 1))
	CombatManager.step_delay = 0.0
	CombatManager.command_requested.connect(_on_command_requested)
	CombatManager.action_resolved.connect(_on_action_resolved)
	for id in ItemLibrary.ITEMS:
		var item: Item = ItemLibrary.get_item(id)
		if item != null and item.shop_floor > 0 and not item.slot().is_empty():
			_wares.append(item)

	if _curve_only:
		print("floor | arrive (monsters) | at boss (boss) | over boss")
	else:
		print("floor | lv  boss | trash lv: wins hp-lost | bare: wins hp-left | geared: wins hp-left (atk/def/hp from gear)")
	for n in range(1, _to + 1):
		var arrival := _level
		_kill_monsters(n)
		var at_boss := _level
		if n >= _from and (n % _every == 0 or n == 1 or n == _to):
			if _curve_only:
				print("%5d | %3d (%3d) | %3d (%3d) | %+d" % [n, arrival, FloorTuning.enemy_level(n),
						at_boss, FloorTuning.boss_level(n), at_boss - FloorTuning.boss_level(n)])
			else:
				var trash := await _trash(n, arrival)
				var bare := await _boss(n, at_boss, false)
				var geared := await _boss(n, at_boss, true)
				print("%5d | %3d %4d | %3d: %d/%d  %3d%% | %s  | %s  %s" % [
						n, at_boss, FloorTuning.boss_level(n), arrival, trash[0], _trials,
						trash[1], bare, geared, _gear_line()])
		_kill_boss(n)
	get_tree().quit(0)


# --- the curve -------------------------------------------------------------

## Floor [param n]'s monsters, all killed once, each paying the pool's average.
func _kill_monsters(n: int) -> void:
	var pool := Bestiary.pool_for_floor(n)
	var level := FloorTuning.enemy_level(n)
	var each := 0.0
	for type in pool:
		each += type.xp_at(level)
	each /= pool.size()
	for kill in FloorTuning.monster_count(n):
		_gain(roundi(each * CombatMath.xp_share(_level, level)))


func _kill_boss(n: int) -> void:
	var encounter := Bestiary.boss_encounter(n)
	var total := 0.0
	for i in encounter.enemies.size():
		var type: EnemyType = encounter.enemies[i]
		var xp := Bestiary.build_boss(type, encounter.level, "boss").xp_reward if i == 0 \
				else type.xp_at(encounter.level)
		total += xp * CombatMath.xp_share(_level, encounter.level)
	_gain(roundi(total))


## [param amount] XP, levelling as [method GameState.grant_xp] does.
func _gain(amount: int) -> void:
	_xp += amount
	while _xp >= GameState.XP_BASE + GameState.XP_STEP * (_level - 1):
		_xp -= GameState.XP_BASE + GameState.XP_STEP * (_level - 1)
		_level += 1


# --- the player ------------------------------------------------------------

## The player at [param level], by [method GameState._level_up]'s growth, holding
## a bare sword or the best the shelves of floor [param n] sell.
func _set_player(n: int, level: int, geared: bool) -> void:
	Inventory.clear()
	GameState.level = level
	GameState.max_hp = 60 + 6 * (level - 1)
	GameState.attack = 8 + 2 * (level - 1)
	GameState.defense = 4 + (level - 1)
	GameState.speed = 10 + (level / 2)
	GameState.xp = 0
	if geared:
		var best := {}
		for item in _wares:
			if item.shop_floor > n:
				continue
			var slot := item.slot()
			if not best.has(slot) or _worth(item) > _worth(best[slot]):
				best[slot] = item
		for slot in best:
			Inventory.add(best[slot])
			Inventory.equip(best[slot])
	if GameState.weapon_style() == Skill.Style.NONE:
		var sword := Item.new()
		sword.id = &"sweep_sword"
		sword.kind = Item.Kind.WEAPON
		sword.style = Skill.Style.ONE_HANDED
		sword.damage = Skill.Damage.SLASH
		Inventory.add(sword)
		Inventory.equip(sword)
	GameState.set_mastery(GameState.weapon_style(), FloorTuning.mastery_for_level(level))
	GameState.hp = GameState.total_max_hp()


func _worth(item: Item) -> float:
	return item.attack_bonus * 2.0 + item.defense_bonus * 2.0 + item.max_hp_bonus * 0.5 + item.speed_bonus * 3.0


func _gear_line() -> String:
	return "%+d/%+d/%+d" % [GameState.total_attack() - GameState.attack,
			GameState.total_defense() - GameState.defense,
			GameState.total_max_hp() - GameState.max_hp]


# --- the fights ------------------------------------------------------------

func _boss(n: int, level: int, geared: bool) -> String:
	var wins := 0
	var left := 0.0
	var taken := 0.0
	for trial in _trials:
		_set_player(n, level, geared)
		CombatManager.set_seed(n * 1000 + trial)
		_taken = 0
		var result: CombatResult = await CombatManager.start(Bestiary.boss_encounter(n))
		taken += float(_taken) / GameState.total_max_hp()
		if result != null and result.victory:
			wins += 1
			left += float(GameState.hp) / GameState.total_max_hp()
	# Wins, the share of max HP the wins were won with on average -- a fight won every
	# time on a sliver is not the fight one won with most of the bar is -- and every
	# blow the player took, healed or not, in max HPs: what the auto-player's heal at
	# 45% hides from the HP left.
	return "%d/%d %3d%% %4.1fx" % [wins, _trials, roundi(left / maxi(1, wins) * 100.0),
			taken / _trials]


## Damage the player has taken this fight ([method _on_action_resolved]).
var _taken := 0


func _on_action_resolved(report: CombatReport) -> void:
	for hit in report.hits:
		if hit.target != null and hit.target.is_player and hit.amount < 0:
			_taken -= hit.amount


## [wins, average share of max HP lost] over the floor's roaming fights, bare.
func _trash(n: int, level: int) -> Array:
	var wins := 0
	var lost := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = n * 7919
	for trial in _trials:
		_set_player(n, level, false)
		CombatManager.set_seed(n * 1000 + trial + 500)
		var result: CombatResult = await CombatManager.start(Bestiary.random_encounter(n, rng))
		if result != null and result.victory:
			wins += 1
		lost += 1.0 - float(GameState.hp) / GameState.total_max_hp()
	return [wins, roundi(lost / _trials * 100.0)]


## The combat test's auto-player: heal when low, biggest thing off cooldown
## otherwise, weakest enemy first.
func _on_command_requested(actor: Combatant) -> void:
	var enemies := CombatManager.living_enemies()
	if enemies.is_empty():
		return
	var target: Combatant = enemies[0]
	for enemy in enemies:
		if enemy.max_hp * enemy.bars < target.max_hp * target.bars:
			target = enemy
	var best: Skill = SkillLibrary.basic_attack()
	var best_worth := _skill_worth(actor, target, best)
	for skill in actor.usable_skills():
		if skill.kind == Skill.Kind.HEAL:
			if actor.hp_ratio() < 0.45 and CombatManager.submit(CombatAction.use(skill, actor)):
				return
			continue
		var worth := _skill_worth(actor, target, skill)
		if worth > best_worth:
			best = skill
			best_worth = worth
	if not CombatManager.submit(CombatAction.use(best, target)):
		CombatManager.submit(CombatAction.use(SkillLibrary.basic_attack(), target))


func _skill_worth(actor: Combatant, target: Combatant, skill: Skill) -> float:
	var worth := skill.power * skill.hits * CombatMath.affinity_taken(target.affinity_to(actor.damage_of(skill)))
	if skill.connects_after(actor.last_skill):
		worth *= CombatMath.CONNECT_TAKEN
	return worth / (1.0 + skill.charge)
