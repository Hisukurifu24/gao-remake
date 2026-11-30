extends Node
## Exercises the whole combat system with no UI loaded.
##
##     "$GODOT" --headless --path . res://test/combat_test.tscn
##
## Run as a *scene*, not with --script: autoloads are registered after a script
## main loop is compiled, so CombatManager & co. wouldn't resolve.
##
## Three things this is really here to catch:
##   * the data not loading -- a skill or enemy .tres that silently became null;
##   * the turn loop hanging, which a view would hide behind an animation;
##   * the balance drifting until the tower stops being climbable. The last
##     section fights real bosses and asserts win rates, so a stat edit that
##     makes floor 50 impossible fails here instead of in a playthrough.

var _failures: PackedStringArray = PackedStringArray()
var _checks := 0

## Signal spies. Members, not captured locals: GDScript lambdas capture by value.
var _reports: Array[CombatReport] = []
## [round, is_player] for every turn taken while [method _spy_turns] is on.
var _turns: Array = []
## [&"fight"|&"turn"|&"report", what] in the order they happened, for the follow-up checks.
var _log: Array = []
var _defeated: Array[StringName] = []
var _items: Array[StringName] = []
## What the auto-player does when asked for a command.
var _policy := &"attack"
var _policy_skill: Skill = null
## What the &"sequence" policy does, one entry a command (null is Defend), and how
## far into it the fight is.
var _sequence: Array[Skill] = []
var _sequence_at := 0
## Sword skills learned, by id, while [method _spy_learning] listens.
var _learned: Array[StringName] = []
## Staggers the player the moment they draw a charge back, to show it lost.
var _break_charges := false
## What the auto-player does with a [TimingWindow]: &"none" leaves it unclaimed (as
## every fight before timed hits), &"timed" presses on the mark, &"early" mashes,
## &"idle" claims it and never presses.
var _timing := &"none"
var _windows: Array[TimingWindow] = []
## The fake clock the auto-player winds a window's press on.
var _now := 0.0


func _ready() -> void:
	CombatManager.step_delay = 0.0
	await _run()
	print("")
	if _failures.is_empty():
		print("combat test: %d checks passed" % _checks)
		get_tree().quit(0)
		return
	printerr("combat test: %d of %d checks FAILED" % [_failures.size(), _checks])
	for failure in _failures:
		printerr("  - ", failure)
	get_tree().quit(1)


func _run() -> void:
	# Connected for the whole run: every fight below needs somebody to answer
	# the player's turn, or the loop parks forever and the suite hangs.
	CombatManager.command_requested.connect(_on_command_requested)
	CombatManager.timing_requested.connect(_on_timing_requested)
	_test_content()
	_test_scaling()
	_test_math()
	_test_affinities()
	_test_statuses()
	_test_cooldowns_and_stagger()
	_test_menu_grid()
	await _test_one_fight()
	await _test_rules()
	await _test_opening()
	await _test_follow_up()
	_test_mastery()
	await _test_sword_skills()
	await _test_timing()
	await _test_duels()
	await _test_phases()
	await _test_determinism()
	await _test_balance()


# --- the battle menu's grid ------------------------------------------------

## The cursor round a disabled row: an empty bag greys Item, cooldowns grey skills.
func _test_menu_grid() -> void:
	print("
-- the battle menu grid --")
	# Attack Skills / Item(locked) Defend / Flee
	var root: Array[bool] = [false, false, true, false, false]
	_check(BattleHud.open_cell(root, 0, 2, 2) == 3, "down from Attack past a locked Item lands on Defend, the line's open cell")
	_check(BattleHud.open_cell(root, 3, -1, 2) == -1, "left from Defend past a locked Item goes nowhere, never up a line")
	_check(BattleHud.open_cell(root, 4, -2, 2) == 3, "up from Flee past a locked Item lands on Defend")
	_check(BattleHud.open_cell(root, 1, 1, 2) == -1, "right from Skills does not wrap onto the next line")
	_check(BattleHud.open_cell(root, 3, 2, 2) == 4, "down from Defend lands on Flee, the only cell below")
	var skills: Array[bool] = [false, true, true, true, false, false]
	_check(BattleHud.open_cell(skills, 0, 2, 2) == 4, "down through a fully locked line keeps to the column")
	_check(BattleHud.open_cell(skills, 5, -2, 2) == 0, "up through a fully locked line takes the nearest open cell")


# --- content ---------------------------------------------------------------

func _test_content() -> void:
	print("\n-- content --")
	_check(SkillLibrary.basic_attack() != null, "the basic attack resource loads")
	_check(SkillLibrary.basic_attack().cooldown == 0, "the basic attack has no cooldown")
	_check(SkillLibrary.all().size() == SkillLibrary.PLAYER_SKILLS.size(),
			"every listed player skill loads (%d of %d)" % [
				SkillLibrary.all().size(), SkillLibrary.PLAYER_SKILLS.size()])

	var novice := SkillLibrary.known(Skill.Style.ONE_HANDED, 0, 1)
	var master := SkillLibrary.known(Skill.Style.ONE_HANDED, FloorTuning.MASTERY_MAX, 20)
	_check(novice.size() < master.size(), "skills unlock with mastery (%d at none, %d mastered)" % [
			novice.size(), master.size()])
	_check(SkillLibrary.get_skill(&"vorpal_strike") != null, "a skill can be found by id")
	_check(SkillLibrary.get_skill(&"nonsense") == null, "an unknown skill id finds nothing")

	# Every style a ladder of eight, first at no mastery and the last before the top,
	# each its own -- and every general skill for any hand.
	for style in SkillLibrary.STYLES:
		var ladder := SkillLibrary.of_style(style)
		var climbing := true
		for i in range(1, ladder.size()):
			climbing = climbing and ladder[i].unlock_mastery > ladder[i - 1].unlock_mastery
		_check(ladder.size() == 8 and ladder[0].unlock_mastery == 0 and climbing
				and ladder[-1].unlock_mastery < FloorTuning.MASTERY_MAX,
				"%s teaches eight skills, the first at once, each further on (%s)" % [
					Skill.style_name(style), ladder.map(func(s: Skill) -> int: return s.unlock_mastery)])
		_check(ladder.any(func(s: Skill) -> bool: return s.hits > 1)
				and ladder.any(func(s: Skill) -> bool: return s.charge > 0)
				and ladder.any(func(s: Skill) -> bool: return not s.connects_from.is_empty())
				and ladder.any(func(s: Skill) -> bool: return s.applies != null),
				"and has a multi-hit, a charge, a connect and a status among them")
		# What a skill connects from must be in the same hand, or it never connects.
		var strays := PackedStringArray()
		for skill in ladder:
			for from in skill.connects_from:
				var source := SkillLibrary.get_skill(from)
				if source == null or source.style != style or source.unlock_mastery > skill.unlock_mastery:
					strays.append("%s<-%s" % [skill.id, from])
		_check(strays.is_empty(), "and each connects only from a skill of its style learned first (%s)" % strays)
	var general := SkillLibrary.of_style(Skill.Style.NONE)
	_check(not general.is_empty() and SkillLibrary.known(Skill.Style.NONE, 1000, 99) == general,
			"bare hands know the general skills and nothing more")
	# The early climb is the climb it was: the sword's first four at the levels
	# they used to unlock at.
	var at_level := {}
	for level in [1, 3, 4, 6, 7, 9, 10]:
		at_level[level] = SkillLibrary.known(Skill.Style.ONE_HANDED,
				FloorTuning.mastery_for_level(level), level).filter(
				func(s: Skill) -> bool: return s.style != Skill.Style.NONE).size()
	_check(at_level == {1: 1, 3: 1, 4: 2, 6: 2, 7: 3, 9: 3, 10: 4},
			"the sword's first four come at levels 1, 4, 7 and 10, as they always did (%s)" % at_level)
	_check(FloorTuning.expected_mastery(1) == 0 and FloorTuning.expected_mastery(80) < FloorTuning.MASTERY_MAX
			and FloorTuning.expected_mastery(82) == FloorTuning.MASTERY_MAX,
			"mastery tops out around floor 80 (%d at 50, %d at 80)" % [
				FloorTuning.expected_mastery(50), FloorTuning.expected_mastery(80)])

	var missing := PackedStringArray()
	for id in Bestiary.ENEMIES:
		var type := Bestiary.get_enemy(StringName(id))
		if type == null or type.battler == null or type.id == &"":
			missing.append(id)
	_check(missing.is_empty(), "every enemy loads with a sprite and an id (%s)" % missing)

	var orphans := PackedStringArray()
	for archetype in FloorTuning.BOSS_ARCHETYPES:
		if not Bestiary.BOSS_TEMPLATES.has(archetype):
			orphans.append(archetype)
	_check(orphans.is_empty(), "every boss archetype maps to a template (%s)" % orphans)

	var poolless := PackedStringArray()
	for band in FloorRegistry.BIOME_BANDS:
		if not Bestiary.BIOME_POOLS.has(StringName(band["biome"])):
			poolless.append(band["biome"])
	_check(poolless.is_empty(), "every biome band has a monster pool (%s)" % poolless)

	# The look is data like the numbers, so a skill with none lands as a bare
	# flash and nothing else says so. Every skill anyone can swing has an effect,
	# every one in the player's menu an icon in both states, and every status any
	# of them (or an item) can put on someone a bubble to show it.
	var skills: Array[Skill] = [SkillLibrary.basic_attack(), load(Bestiary.BOSS_SKILL),
			load(Bestiary.BETRAYAL_SKILL)]
	skills.append_array(SkillLibrary.all())
	var formless := PackedStringArray()
	for id in Bestiary.ENEMIES:
		var type := Bestiary.get_enemy(StringName(id))
		skills.append_array(type.skills)
		for phase in type.phases:
			skills.append_array(phase.skills)
			for extra: Skill in [phase.opens_with]:
				if extra != null:
					skills.append(extra)
			if phase.form != null and phase.form.battler == null:
				formless.append(id)
	_check(formless.is_empty(), "every form a boss takes has a sprite (%s)" % formless)
	var unseen := PackedStringArray()
	var unmarked := PackedStringArray()
	var statuses: Array[StatusEffect] = []
	for skill in skills:
		if skill.fx == null or skill.fx.sheet == null:
			unseen.append(skill.id)
		var player_side := skill == SkillLibrary.basic_attack() or skill in SkillLibrary.all()
		if player_side and (skill.icon == null or skill.icon_disabled == null):
			unmarked.append(skill.id)
		if skill.applies != null:
			statuses.append(skill.applies)
	for id in Bestiary.ENEMIES:
		for phase in Bestiary.get_enemy(StringName(id)).phases:
			if phase.buff != null:
				statuses.append(phase.buff)
	for id in ItemLibrary.ITEMS:
		var item := ItemLibrary.get_item(StringName(id))
		if item != null and item.applies != null:
			statuses.append(item.applies)
	_check(unseen.is_empty(), "every skill has an effect to land with (%s)" % unseen)
	_check(unmarked.is_empty(), "every skill in the menu has its icons (%s)" % unmarked)
	var mute := PackedStringArray()
	for status in statuses:
		if status.emote == null and status.id not in mute:
			mute.append(status.id)
	_check(mute.is_empty(), "every status shows a bubble (%s)" % mute)


func _test_scaling() -> void:
	print("\n-- scaling --")
	var boar := Bestiary.get_enemy(&"frenzy_boar")
	_check(boar.hp_at(1) == boar.max_hp, "a level-1 enemy is exactly its base stats")
	_check(boar.hp_at(10) > boar.hp_at(5) and boar.attack_at(10) > boar.attack_at(5),
			"enemy stats grow with level")
	_check(boar.hp_at(0) >= 1, "a nonsense level still yields a live monster")

	var bossless := PackedStringArray()
	for floor_number in [1, 2, 50, 100]:
		var encounter := Bestiary.boss_encounter(floor_number)
		if encounter == null or encounter.enemies.is_empty():
			bossless.append(str(floor_number))
	_check(bossless.is_empty(), "every sampled floor produces a boss encounter (%s)" % bossless)

	var floor_1 := Bestiary.boss_encounter(1)
	_check(floor_1.boss_name == "Illfang the Kobold Lord",
			"an authored floor keeps its authored boss (got '%s')" % floor_1.boss_name)
	_check(not floor_1.can_flee, "a boss fight cannot be fled")
	_check(floor_1.enemies.size() == 2, "Illfang brings an escort")

	var boss := Bestiary.build_boss(floor_1.enemies[0], floor_1.level, floor_1.boss_name)
	var plain := Combatant.from_enemy(floor_1.enemies[0], floor_1.level)
	_check(boss.max_hp > plain.max_hp * 2, "a boss is far tougher than its template")
	_check(boss.skills.size() > plain.skills.size(), "a boss gains the shared rampage skill")

	var deep := Bestiary.boss_encounter(100)
	_check(deep.enemies.size() <= 2, "no boss brings more than one escort")


# --- formulas --------------------------------------------------------------

func _test_math() -> void:
	print("\n-- damage --")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var attacker := _dummy("A", 20, 100, 5)
	var soft := _dummy("Soft", 0, 100, 5)
	var armoured := _dummy("Armoured", 40, 100, 5)
	var strike := SkillLibrary.basic_attack()

	var on_soft := 0
	var on_armoured := 0
	for i in 200:
		on_soft += CombatMath.strike(attacker, soft, strike, rng)["amount"]
		on_armoured += CombatMath.strike(attacker, armoured, strike, rng)["amount"]
	_check(on_soft > on_armoured, "defence reduces damage (%d vs %d over 200 hits)" % [
			on_soft, on_armoured])
	_check(on_armoured > 0, "even heavy armour still takes damage")

	# The whole reason the formula is a ratio rather than a fixed curve: the same
	# attack-to-defence matchup must mitigate the same fraction whether the
	# numbers are floor 1's or floor 100's.
	var low := _ratio(_dummy("l", 0, 100, 5, 8), _dummy("l", 4, 100, 5), strike)
	var high := _ratio(_dummy("h", 0, 100, 5, 240), _dummy("h", 120, 100, 5), strike)
	_check(absf(low - high) < 0.08,
			"mitigation is scale-free (%.2f at 8v4, %.2f at 240v120)" % [low, high])

	var defender := _dummy("D", 5, 100, 5)
	var open := CombatMath.taken_multiplier(defender)
	defender.defending = true
	var guarded := CombatMath.taken_multiplier(defender)
	defender.defending = false
	defender.staggered = true
	var reeling := CombatMath.taken_multiplier(defender)
	_check(guarded < open and reeling > open, "guarding cuts damage, reeling raises it")

	var slow := _dummy("Slow", 0, 100, 1)
	var quick := _dummy("Quick", 0, 100, 40)
	_check(CombatMath.flee_chance(quick, [slow]) > CombatMath.flee_chance(slow, [quick]),
			"the faster combatant escapes more easily")

	# Over-levelled XP: in full up to the margin, then less a level, never nothing.
	_check(CombatMath.xp_share(10, 20) == 1.0 and CombatMath.xp_share(24, 20) == 1.0,
			"a kill at or under the margin pays in full")
	_check(CombatMath.xp_share(25, 20) < 1.0 and CombatMath.xp_share(26, 20) < CombatMath.xp_share(25, 20),
			"past it each level over pays less")
	_check(CombatMath.xp_share(200, 20) == CombatMath.XP_FLOOR and CombatMath.XP_FLOOR > 0.0,
			"and it bottoms out above nothing")


## Slash, pierce and blunt: what a hit is made of against what a monster is made of.
func _test_affinities() -> void:
	print("\n-- damage types --")
	var slant: Skill = SkillLibrary.get_skill(&"slant")
	var strike := SkillLibrary.basic_attack()
	var attacker := _dummy("A", 20, 100, 5)
	var plain := _dummy("Plain", 10, 100, 5)
	var brittle := _dummy("Brittle", 10, 100, 5)
	brittle.weak_to = EnemyType.damage_bit(Skill.Damage.SLASH)
	var scaled := _dummy("Scaled", 10, 100, 5)
	scaled.resists = EnemyType.damage_bit(Skill.Damage.SLASH)

	# Same dice for all three, so the only difference is the affinity.
	var dealt := {}
	for who: Combatant in [plain, brittle, scaled]:
		var rng := RandomNumberGenerator.new()
		rng.seed = 23
		var total := 0
		for i in 200:
			total += CombatMath.strike(attacker, who, slant, rng)["amount"]
		dealt[who.display_name] = total
	_check(absf(dealt["Brittle"] / float(dealt["Plain"]) - CombatMath.WEAK_TAKEN) < 0.02,
			"a weakness takes %.1fx (%d vs %d)" % [CombatMath.WEAK_TAKEN, dealt["Brittle"], dealt["Plain"]])
	_check(absf(dealt["Scaled"] / float(dealt["Plain"]) - CombatMath.RESISTED_TAKEN) < 0.02,
			"a resistance takes %.1fx (%d vs %d)" % [CombatMath.RESISTED_TAKEN, dealt["Scaled"], dealt["Plain"]])
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	_check(CombatMath.strike(attacker, brittle, slant, rng)["affinity"] == 1
			and CombatMath.strike(attacker, scaled, slant, rng)["affinity"] == -1
			and CombatMath.strike(attacker, plain, slant, rng)["affinity"] == 0,
			"a strike reports what the target made of it")
	var at_par := _dummy("Par", 0, 100, 10, roundi(CombatMath.POISE_ATTACK))
	at_par.is_player = true
	_check(CombatMath.poise_damage(at_par, slant, 1) > slant.stagger
			and CombatMath.poise_damage(at_par, slant, -1) < slant.stagger
			and CombatMath.poise_damage(at_par, slant, -1) > 0
			and CombatMath.poise_damage(at_par, slant, 0) == slant.stagger,
			"a weakness breaks a guard sooner, and a resisted blow still rocks it")
	# Poise grows with level, so what the player breaks grows with their arm.
	var strong := _dummy("Strong", 0, 100, 10, roundi(CombatMath.POISE_ATTACK * 4))
	strong.is_player = true
	var feeble := _dummy("Feeble", 0, 100, 10, 3)
	feeble.is_player = true
	var brute := _dummy("Brute", 0, 100, 10, roundi(CombatMath.POISE_ATTACK * 4))
	_check(CombatMath.poise_damage(strong, slant, 0) == slant.stagger * 4,
			"four times the attack breaks four times the poise (%d)" % CombatMath.poise_damage(strong, slant, 0))
	_check(CombatMath.poise_damage(feeble, slant, 0) == slant.stagger,
			"and a weak arm breaks no less than the skill says, so the first floors stay as tuned")
	_check(CombatMath.poise_damage(brute, slant, 0) == slant.stagger,
			"a monster's breaks only what its skill says, however strong it is")

	# The plain attack lands as whatever is in the hand; a monster's hand holds nothing
	# anything is weak to.
	attacker.weapon_damage = Skill.Damage.SLASH
	_check(attacker.damage_of(strike) == Skill.Damage.SLASH and brittle.affinity_to(attacker.damage_of(strike)) == 1,
			"the plain attack lands as the weapon does")
	_check(brittle.affinity_to(Skill.Damage.NONE) == 0, "an untyped blow meets no affinity")
	Inventory.clear()
	_check(GameState.weapon_damage() == Skill.Damage.BLUNT, "bare hands are blunt")

	# Every sword skill says what it is, and the player can reach every weakness.
	var untyped := PackedStringArray()
	var kinds := {}
	for skill in SkillLibrary.all():
		if skill.kind != Skill.Kind.STRIKE:
			continue
		if skill.damage == Skill.Damage.NONE:
			untyped.append(skill.id)
		kinds[skill.damage] = true
	_check(untyped.is_empty(), "every sword skill names its damage (%s)" % untyped)
	_check(strike.damage == Skill.Damage.NONE, "the plain attack leaves it to the weapon")
	_check(kinds.has(Skill.Damage.SLASH) and kinds.has(Skill.Damage.PIERCE) and kinds.has(Skill.Damage.BLUNT),
			"the player has a sword skill of every damage type")

	# Never all three, never both at once: a monster nothing hurts is a wall, and
	# one that is weak to what it resists is a typo.
	var walls := PackedStringArray()
	var muddled := PackedStringArray()
	var aimed := 0
	for id in Bestiary.ENEMIES:
		var type := Bestiary.get_enemy(StringName(id))
		if type.resists & 7 == 7:
			walls.append(id)
		if type.weak_to & type.resists:
			muddled.append(id)
		if type.weak_to or type.resists:
			aimed += 1
	_check(walls.is_empty(), "no monster resists all three (%s)" % walls)
	_check(muddled.is_empty(), "no monster is weak to what it resists (%s)" % muddled)
	_check(aimed >= Bestiary.ENEMIES.size() / 2, "most monsters have an affinity (%d of %d)" % [
			aimed, Bestiary.ENEMIES.size()])


func _ratio(attacker: Combatant, defender: Combatant, skill: Skill) -> float:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var total := 0
	for i in 300:
		total += CombatMath.strike(attacker, defender, skill, rng)["amount"]
	return (total / 300.0) / attacker.effective_attack()


# --- combatant behaviour ---------------------------------------------------

func _test_statuses() -> void:
	print("\n-- statuses --")
	var poison: StatusEffect = load("res://resources/statuses/poison.tres")
	var weakened: StatusEffect = load("res://resources/statuses/weakened.tres")

	var victim := _dummy("Victim", 5, 200, 10)
	victim.apply_status(poison)
	_check(victim.has_status(&"poison"), "a status attaches")
	var first := victim.tick_statuses()
	_check(first < 0, "poison costs HP each turn (%d)" % first)
	_check(victim.hp == victim.max_hp + first, "the HP actually came off")

	# Percent of max HP, so poison is worth casting at every point in the tower.
	var big := _dummy("Big", 5, 2000, 10)
	big.apply_status(poison)
	_check(-big.tick_statuses() > -first * 5, "damage-over-time scales with max HP")

	victim.apply_status(poison)
	_check(victim.statuses.size() == 1, "re-applying refreshes rather than stacks")
	for i in 10:
		victim.tick_statuses()
	_check(not victim.has_status(&"poison"), "a status expires")

	var fighter := _dummy("Fighter", 5, 100, 10)
	var base := fighter.effective_attack()
	fighter.apply_status(weakened)
	_check(fighter.effective_attack() < base, "an attack debuff lowers effective attack")
	_check(fighter.attack == base, "the debuff did not touch the base stat")

	var dying := _dummy("Dying", 0, 10, 10)
	dying.take_damage(9)
	dying.apply_status(poison)
	dying.tick_statuses()
	_check(not dying.is_alive(), "a status can land the killing blow")
	_check(dying.statuses.is_empty(), "death clears the status list")


func _test_cooldowns_and_stagger() -> void:
	print("\n-- cooldowns and stagger --")
	var slant := SkillLibrary.get_skill(&"slant")
	var fighter := _dummy("Fighter", 5, 100, 10)
	fighter.skills = [slant]

	_check(fighter.is_ready(slant), "a fresh skill is ready")
	_check(slant in fighter.usable_skills(), "a ready skill is offered")
	fighter.start_cooldown(slant)
	_check(not fighter.is_ready(slant), "using a skill puts it on cooldown")
	_check(slant not in fighter.usable_skills(), "a skill on cooldown is not offered")
	_check(SkillLibrary.basic_attack() in fighter.usable_skills(),
			"the basic attack is always offered")
	for i in slant.cooldown:
		fighter.tick_cooldowns()
	_check(fighter.is_ready(slant), "a cooldown runs out")

	var target := _dummy("Target", 5, 100, 10)
	target.max_poise = 20
	target.poise = 20
	_check(not target.take_stagger(5), "a light hit does not break poise")
	_check(target.take_stagger(50), "emptying poise staggers")
	_check(target.is_incapacitated(), "a staggered combatant loses its turn")
	_check(not target.take_stagger(50), "an already-staggered combatant cannot be re-staggered")
	target.recover_from_stagger()
	_check(not target.is_incapacitated() and target.poise > 0, "recovering restores some poise")


# --- the turn loop ---------------------------------------------------------

func _test_one_fight() -> void:
	print("\n-- a fight, end to end --")
	_set_player(12)
	_spy(true)
	_policy = &"attack"

	CombatManager.set_seed(4242)
	var xp_before := GameState.xp
	var col_before := GameState.col()
	# Walk in already hurt, so the write-back is observable whether or not the
	# fight lands a single hit on the player.
	GameState.set_hp(GameState.max_hp - 10)
	var result: CombatResult = await CombatManager.start(
			Bestiary.single_encounter(Bestiary.get_enemy(&"little_nepent"), 2))

	_check(result != null and result.victory, "a level-12 player beats a level-2 nepent")
	_check(result.rounds > 0, "the fight took at least one round")
	_check(not CombatManager.is_running(), "the manager is idle afterwards")
	_check(not GameState.is_input_locked(), "combat releases the input lock")
	_check(_defeated.has(&"little_nepent"), "a kill is announced on EventBus")
	_check(result.xp > 0 and GameState.xp > xp_before, "victory pays XP into GameState")
	_check(result.col == Bestiary.get_enemy(&"little_nepent").col_at(2)
			and GameState.col() == col_before + result.col,
			"and the nepent's Col into the purse (%d)" % result.col)
	_check(GameState.hp <= GameState.max_hp - 10,
			"HP carries into the fight and back out of it (%d/%d)" % [
				GameState.hp, GameState.max_hp])
	_check(not _reports.is_empty(), "the fight reported what happened")

	var had_damage := false
	for report in _reports:
		for hit in report.hits:
			if hit.amount < 0:
				had_damage = true
	_check(had_damage, "at least one report carried a damage number")
	_spy(false)


func _test_rules() -> void:
	print("\n-- rules the runner enforces --")
	_set_player(30)
	_spy(true)

	# Fleeing a boss must be refused by the runner, not only greyed out in the UI.
	_policy = &"flee"
	CombatManager.set_seed(99)
	var boss_result: CombatResult = await CombatManager.start(Bestiary.boss_encounter(1))
	_check(not boss_result.fled, "the runner refuses to flee a boss fight")

	# ...but an ordinary monster can be walked away from. A golem is the safe
	# case to assert on: outrunning the slowest thing in the bestiary is the
	# high end of [method CombatMath.flee_chance], not a coin flip.
	_policy = &"flee"
	var escaped := false
	for attempt in 12:
		_set_player(4)
		CombatManager.set_seed(500 + attempt)
		var roam: CombatResult = await CombatManager.start(
				Bestiary.single_encounter(Bestiary.get_enemy(&"stone_golem"), 1))
		if roam.fled:
			escaped = true
			break
	_check(escaped, "an ordinary fight can be fled")

	# A skill on cooldown is refused even if a caller asks for it directly.
	_set_player(30)
	_policy = &"double_slant"
	_policy_skill = SkillLibrary.get_skill(&"slant")
	CombatManager.set_seed(31)
	await CombatManager.start(
			Bestiary.single_encounter(Bestiary.get_enemy(&"stone_golem"), 30))
	_check(true, "a fight with repeated illegal submissions still terminates")

	# Defeat: a level-1 player against a floor-90 boss can only lose.
	_set_player(1)
	_policy = &"attack"
	CombatManager.set_seed(77)
	var lost: CombatResult = await CombatManager.start(Bestiary.boss_encounter(90))
	_check(lost != null and not lost.victory, "an outmatched player loses")
	_check(lost.defeated(), "the result reports a defeat rather than a flight")
	_check(GameState.hp == 0, "defeat writes the player's HP back as 0")
	_check(not GameState.is_input_locked(), "a lost fight also releases the input lock")
	_spy(false)


## Who struck first on the map owns round 1, and nothing after it. The monster
## decides which opening it was; this checks the runner honours whatever it is told.
func _test_opening() -> void:
	print("\n-- who struck first --")
	_policy = &"attack"
	_check(Bestiary.boss_encounter(1).opening == Encounter.Opening.NORMAL,
			"a boss fight has no opening advantage")

	for opening: Encounter.Opening in [Encounter.Opening.NORMAL,
			Encounter.Opening.PARTY_FIRST, Encounter.Opening.ENEMIES_FIRST]:
		_set_player(12)
		_spy(true)
		_turns.clear()
		CombatManager.turn_began.connect(_spy_turn)
		CombatManager.set_seed(808)
		# A golem at the player's own level: sturdy enough that round 1 cannot end
		# the fight before both sides would have had their turn in it.
		var encounter := Bestiary.single_encounter(Bestiary.get_enemy(&"stone_golem"), 12)
		encounter.opening = opening
		var result: CombatResult = await CombatManager.start(encounter)
		CombatManager.turn_began.disconnect(_spy_turn)

		var party_in_1 := false
		var enemy_in_1 := false
		var enemy_later := false
		for turn: Array in _turns:
			if turn[0] == 1:
				party_in_1 = party_in_1 or turn[1]
				enemy_in_1 = enemy_in_1 or not turn[1]
			elif not turn[1]:
				enemy_later = true
		var announced := not _reports.is_empty() \
				and _reports[0].kind == CombatReport.Kind.OPENING
		_spy(false)

		match opening:
			Encounter.Opening.NORMAL:
				_check(party_in_1 and enemy_in_1, "no opening: both sides act in round 1")
				_check(not announced, "and nothing is announced")
			Encounter.Opening.PARTY_FIRST:
				_check(party_in_1 and not enemy_in_1,
						"a pre-emptive strike: only the party acts in round 1")
				_check(announced, "and the log says so first")
			Encounter.Opening.ENEMIES_FIRST:
				_check(enemy_in_1 and not party_in_1,
						"caught from behind: only the enemies act in round 1")
				_check(announced, "and the log says so first")
		_check(result != null and result.rounds > 1 and (enemy_later or result.victory),
				"the opening costs one round, not the fight")


## A stagger pays whoever broke it: one more action at once, inside the same turn
## -- nothing ticks for it -- and never a second one off the back of the first.
func _test_follow_up() -> void:
	print("\n-- a stagger pays the breaker --")
	_policy = &"play"
	_log.clear()
	CombatManager.turn_began.connect(_log_turn)
	CombatManager.action_resolved.connect(_log_report)
	# Sturdy, staggerable things fought by a player who uses their sword skills:
	# plenty of breaks, and fights long enough for a follow-up to be answered.
	# Level 40 swings over twice [constant CombatMath.POISE_ATTACK], so this also
	# shows the scaling at work.
	for trial in 6:
		_set_player(40)
		CombatManager.set_seed(6100 + trial)
		_log.append([&"fight", null])
		await CombatManager.start(Bestiary.single_encounter(Bestiary.get_enemy(&"lizardman_soldier"), 42))
	CombatManager.turn_began.disconnect(_log_turn)
	CombatManager.action_resolved.disconnect(_log_report)

	var follow_ups := 0
	var paid_for := true      # every follow-up comes right after its actor staggered someone
	var same_actor := true    # and the next thing done is done by that actor
	var once := true          # one a turn
	var owed := true          # and every stagger in a turn's own action that didn't end the fight earns one
	var no_cooldown := true   # the skill that broke poise is still cooling in the follow-up
	var turn_follow_ups := 0
	for i in _log.size():
		var entry: Array = _log[i]
		if entry[0] != &"report":
			turn_follow_ups = 0
			continue
		var report: CombatReport = entry[1]
		if report.kind != CombatReport.Kind.FOLLOW_UP:
			continue
		follow_ups += 1
		turn_follow_ups += 1
		once = once and turn_follow_ups == 1
		var broke: CombatReport = _report_before(i)
		paid_for = paid_for and broke != null and broke.actor == report.actor \
				and broke.hits.any(func(hit: CombatReport.Hit) -> bool: return hit.staggered)
		var next: CombatReport = _report_after(i)
		same_actor = same_actor and next != null and next.actor == report.actor
		if broke != null and next != null and broke.skill != null and next.skill != null \
				and broke.skill.cooldown > 0:
			no_cooldown = no_cooldown and next.skill != broke.skill
	# The other way round: a turn's own action that staggered and didn't end the
	# fight is followed by a follow-up before the next turn starts.
	for i in _log.size():
		if _log[i][0] != &"turn":
			continue
		# The first report of the turn is its action, after any status ticks.
		var j := i + 1
		while j < _log.size() and _log[j][0] == &"report" \
				and (_log[j][1] as CombatReport).kind == CombatReport.Kind.STATUS:
			j += 1
		if j >= _log.size() or _log[j][0] != &"report":
			continue
		var acted: CombatReport = _log[j][1]
		if acted.kind != CombatReport.Kind.SKILL or not acted.hits.any(
				func(hit: CombatReport.Hit) -> bool: return hit.staggered):
			continue
		var followed := false
		var ended := true
		for k in range(j + 1, _log.size()):
			if _log[k][0] == &"turn":
				ended = false
				break
			if _log[k][0] == &"fight":
				break
			var later: CombatReport = _log[k][1]
			if later.kind == CombatReport.Kind.FOLLOW_UP:
				followed = true
				break
		owed = owed and (followed or ended)
	_check(follow_ups >= 3, "staggering a foe earns a follow-up (%d in six fights)" % follow_ups)
	_check(paid_for, "each one straight after its actor broke someone's poise")
	_check(same_actor, "and the next action is the breaker's")
	_check(owed, "every stagger in a turn's own action is paid")
	_check(once, "never twice in one turn")
	_check(no_cooldown, "the follow-up ticks no cooldown: the skill that broke poise is still cooling")
	_log.clear()


## Weapon mastery ([GameState]): the weapon in hand decides the skills, kills train
## its style, a trailing style catches up, and crossing a threshold says so.
func _test_mastery() -> void:
	print("\n-- weapon mastery --")
	Inventory.clear()
	_check(GameState.weapon_style() == Skill.Style.NONE
			and GameState.known_skills().all(func(s: Skill) -> bool: return s.style == Skill.Style.NONE),
			"bare hands have no style and only the general skills")
	var rapier := ItemLibrary.get_item(&"duelists_rapier")
	Inventory.add(rapier)
	Inventory.equip(rapier)
	for style in SkillLibrary.STYLES:
		GameState.set_mastery(style, 0)
	GameState.level = 1
	_check(GameState.weapon_style() == Skill.Style.RAPIER
			and GameState.known_skills().map(func(s: Skill) -> StringName: return s.id) == [&"linear"],
			"a rapier in hand at no mastery knows Linear and nothing else (%s)" % [
				GameState.known_skills().map(func(s: Skill) -> StringName: return s.id)])

	EventBus.skill_learned.connect(_spy_learned)
	_learned.clear()
	GameState.set_mastery(Skill.Style.RAPIER, 19)
	GameState.gain_mastery()
	_check(GameState.mastery(Skill.Style.RAPIER) == 20 and _learned == [&"parallel_sting"],
			"a kill trains the style in hand, and crossing a threshold teaches its skill (%s)" % [_learned])
	_check(SkillLibrary.get_skill(&"parallel_sting") in GameState.known_skills(), "which is then known")
	# A style behind the best one learns three times as fast; at the front, once.
	GameState.set_mastery(Skill.Style.MACE, 300)
	GameState.gain_mastery(2)
	_check(GameState.mastery(Skill.Style.RAPIER) == 20 + 2 * FloorTuning.MASTERY_CATCH_UP,
			"a trailing style catches up (%d)" % GameState.mastery(Skill.Style.RAPIER))
	GameState.set_mastery(Skill.Style.RAPIER, FloorTuning.MASTERY_MAX)
	GameState.gain_mastery()
	_check(GameState.mastery(Skill.Style.RAPIER) == FloorTuning.MASTERY_MAX
			and GameState.known_skills().size() == SkillLibrary.of_style(Skill.Style.RAPIER).size()
				+ SkillLibrary.known(Skill.Style.NONE, 0, 1).size(),
			"and mastery tops out with every skill known")
	Inventory.clear()
	var before := GameState.mastery(Skill.Style.MACE)
	GameState.gain_mastery()
	_check(GameState.mastery(Skill.Style.MACE) == before, "bare hands train nothing")
	EventBus.skill_learned.disconnect(_spy_learned)
	for style in SkillLibrary.STYLES:
		GameState.set_mastery(style, 0)


func _spy_learned(skill_id: StringName) -> void:
	_learned.append(skill_id)


## The four new shapes: a multi-hit skill's blows, a charge drawn back and
## released (or lost), Skill Connect, and the two new statuses.
func _test_sword_skills() -> void:
	print("\n-- sword skills --")
	# The statuses first, on bare numbers: Exposed takes more of a blow, Shaken more
	# of its poise.
	var exposed: StatusEffect = load("res://resources/statuses/exposed.tres")
	var shaken: StatusEffect = load("res://resources/statuses/shaken.tres")
	var hero := _dummy("Hero", 10, 500, 10, 60)
	hero.is_player = true
	var mark := _dummy("Mark", 10, 500, 10)
	var plain := CombatMath.taken_multiplier(mark)
	var poise := CombatMath.poise_damage(hero, SkillLibrary.get_skill(&"slant"), 0, false, mark)
	mark.apply_status(exposed)
	mark.apply_status(shaken)
	_check(is_equal_approx(CombatMath.taken_multiplier(mark), plain * 1.25),
			"Exposed takes a quarter more of every blow")
	_check(CombatMath.poise_damage(hero, SkillLibrary.get_skill(&"slant"), 0, false, mark) == roundi(poise * 1.5),
			"Shaken takes half as much poise again")
	_check(mark.effective_attack() == mark.attack and mark.effective_defense() == mark.defense,
			"and neither touches a stat")
	# A connect lands harder, roll for roll.
	var rng_a := RandomNumberGenerator.new()
	var rng_b := RandomNumberGenerator.new()
	rng_a.seed = 77
	rng_b.seed = 77
	var square := SkillLibrary.get_skill(&"vertical_square")
	var loose: Dictionary = CombatMath.strike(hero, _dummy("A", 10, 500, 10), square, rng_a)
	var linked: Dictionary = CombatMath.strike(hero, _dummy("B", 10, 500, 10), square, rng_b, false, true)
	_check(not loose["missed"] and absf(float(linked["amount"]) / loose["amount"] - CombatMath.CONNECT_TAKEN) < 0.05,
			"a Skill Connect lands %.2fx (%d against %d)" % [CombatMath.CONNECT_TAKEN, linked["amount"], loose["amount"]])

	# Fights: a player with every sword skill against a monster sturdy enough to
	# take them all, each check its own small run.
	_policy = &"sequence"
	_spy(true)
	var sturdy := Bestiary.get_enemy(&"lizardman_soldier")

	# Multi-hit: blow by blow, numbered from 0, and all of them on a target that
	# stands through them.
	_sequence = [square]
	await _skill_fight(sturdy, 7100)
	var squared := _reports.filter(func(r: CombatReport) -> bool: return r.skill == square and r.actor.is_player)
	var blows: Array = squared[0].hits if not squared.is_empty() else []
	var numbered := true
	for i in blows.size():
		numbered = numbered and (blows[i] as CombatReport.Hit).beat == i
	_check(blows.size() == square.hits and numbered and squared[0].beats() == square.hits,
			"Vertical Square lands four blows, one after another (%d)" % blows.size())
	_check(blows.filter(func(h: CombatReport.Hit) -> bool: return not h.missed).size() >= 2,
			"each rolled on its own")

	# Connect: Slant then Vertical Square connects; with a Defend between, it doesn't.
	_sequence = [SkillLibrary.get_skill(&"slant"), square]
	await _skill_fight(sturdy, 7200)
	var chained := _reports.filter(func(r: CombatReport) -> bool: return r.skill == square and r.actor.is_player)
	_check(not chained.is_empty() and chained[0].connected and chained[0].text.begins_with("Skill Connect!"),
			"Slant then Vertical Square is a Skill Connect")
	_sequence = [SkillLibrary.get_skill(&"slant"), null, square]
	await _skill_fight(sturdy, 7300)
	var broken := _reports.filter(func(r: CombatReport) -> bool: return r.skill == square and r.actor.is_player)
	_check(not broken.is_empty() and not broken[0].connected, "a Defend between breaks the chain")

	# Charge: drawn back on one turn, released on the next without being asked.
	var nova := SkillLibrary.get_skill(&"nova_ascension")
	_sequence = [nova]
	await _skill_fight(sturdy, 7400)
	var order := _reports.filter(_is_player_action)
	_check(order.size() >= 2 and order[0].kind == CombatReport.Kind.CHARGE and order[0].hits.is_empty()
			and order[1].kind == CombatReport.Kind.SKILL and order[1].skill == nova,
			"Nova Ascension is drawn back on one turn and lands on the next")
	var released: Array = order[1].hits if order.size() >= 2 else []
	_check(released.size() == nova.hits or (not released.is_empty()
			and not (released[-1] as CombatReport.Hit).target.is_alive()),
			"all ten of it, unless the target falls first (%d)" % released.size())
	# And a stagger while it is drawn back loses it.
	_break_charges = true
	await _skill_fight(sturdy, 7500)
	_break_charges = false
	var lost := _reports.filter(func(r: CombatReport) -> bool: return r.kind == CombatReport.Kind.CHARGE_LOST)
	var landed := _reports.filter(func(r: CombatReport) -> bool: return r.skill == nova and r.kind == CombatReport.Kind.SKILL)
	_check(lost.size() == 1 and landed.is_empty(), "a stagger while it is drawn back loses it")

	# A won fight with a sword trains it, a point a kill.
	_sequence = []
	GameState.set_mastery(Skill.Style.ONE_HANDED, 100)
	GameState.set_mastery(Skill.Style.MACE, 0)
	CombatManager.set_seed(7600)
	var result: CombatResult = await CombatManager.start(Bestiary.single_encounter(
			Bestiary.get_enemy(&"frenzy_boar"), 1))
	_check(result.victory and GameState.mastery(Skill.Style.ONE_HANDED) == 101,
			"a kill with a sword in hand is a point of its mastery (%d)" % GameState.mastery(Skill.Style.ONE_HANDED))
	_spy(false)
	_policy = &"attack"


## A report of the player doing something with their turn: a charge, a skill, a guard.
func _is_player_action(report: CombatReport) -> bool:
	return report.actor != null and report.actor.is_player and report.kind in [
			CombatReport.Kind.CHARGE, CombatReport.Kind.SKILL, CombatReport.Kind.DEFEND]


## One fight of the &"sequence" policy against [param type] at the player's level,
## the player at level 70 with every one-handed skill.
func _skill_fight(type: EnemyType, with_seed: int) -> void:
	_set_player(70)
	GameState.set_mastery(Skill.Style.ONE_HANDED, FloorTuning.MASTERY_MAX)
	_sequence_at = 0
	_reports.clear()
	CombatManager.set_seed(with_seed)
	await CombatManager.start(Bestiary.single_encounter(type, 70))


## Timed hits ([TimingWindow]): the grade, what a timed blow is worth, and the
## runner asking for exactly the presses it should and nothing else.
func _test_timing() -> void:
	print("\n-- timed hits --")
	# The grade is the window's, against its own clock.
	var probe := _window_at(TimingWindow.LEAD)
	_check(probe.grade == TimingWindow.Grade.TIMED and probe.answered,
			"a press as the ring closes is timed")
	_check(_window_at(TimingWindow.LEAD - TimingWindow.REACH * 0.5).is_timed()
			and _window_at(TimingWindow.LEAD + TimingWindow.REACH * 0.5).is_timed(),
			"a little either side of it still counts")
	_check(_window_at(TimingWindow.LEAD - TimingWindow.REACH * 1.5).grade == TimingWindow.Grade.EARLY,
			"too soon is early, and earns nothing")
	_check(_window_at(TimingWindow.LEAD + TimingWindow.REACH * 1.5).grade == TimingWindow.Grade.NONE,
			"too late is no press at all")
	var unclaimed := TimingWindow.new(_dummy("P", 0, 10, 5), SkillLibrary.basic_attack(), [] as Array[Combatant])
	unclaimed.press()
	_check(not unclaimed.answered, "a press before the ring is up answers nothing")
	probe.close()
	_now = TimingWindow.LEAD * 3.0
	probe.press()
	_check(probe.is_timed(), "once answered, nothing changes the grade")

	# A lesson's ring waits on the mark for the press.
	var patient := TimingWindow.new(_dummy("P", 0, 10, 5), SkillLibrary.basic_attack(), [] as Array[Combatant])
	patient.clock = _fake_now
	patient.patient = true
	_now = 0.0
	patient.claim()
	_now = TimingWindow.LEAD - TimingWindow.REACH * 3.0
	_check(patient.press() == TimingWindow.Grade.EARLY and not patient.answered,
			"a patient ring lets an early press go and keeps waiting")
	_now = TimingWindow.LEAD * 10.0
	_check(patient.press() == TimingWindow.Grade.TIMED and patient.answered,
			"and any press from the mark on is timed, however long it took")
	var held := _dummy("Boar", 0, 10, 5)
	held.unbeaten = true
	held.take_damage(50)
	_check(held.hp == 1 and held.is_alive(), "an unbeaten combatant is held at 1 HP")
	held.unbeaten = false
	held.take_damage(50)
	_check(not held.is_alive(), "and falls once it is let go")

	# What it is worth: the same dice either way, so the ratio is the timing's.
	var sure := Skill.new()
	sure.id = &"sure"
	sure.kind = Skill.Kind.STRIKE
	sure.power = 100
	sure.accuracy = 100
	sure.stagger = 20
	var hero := _dummy("Hero", 10, 100, 5, 30)
	hero.is_player = true
	var brute := _dummy("Brute", 10, 100, 5, 30)
	var dealt := {}
	for pair: Array in [["hit", hero, brute, false], ["timed hit", hero, brute, true],
			["blow", brute, hero, false], ["blocked", brute, hero, true]]:
		var rng := RandomNumberGenerator.new()
		rng.seed = 31
		var total := 0
		for i in 300:
			total += CombatMath.strike(pair[1], pair[2], sure, rng, pair[3])["amount"]
		dealt[pair[0]] = total
	_check(absf(dealt["timed hit"] / float(dealt["hit"]) - CombatMath.TIMED_TAKEN) < 0.02,
			"a timed hit lands %.2fx (%d vs %d)" % [CombatMath.TIMED_TAKEN, dealt["timed hit"], dealt["hit"]])
	_check(absf(dealt["blocked"] / float(dealt["blow"]) - CombatMath.BLOCKED_TAKEN) < 0.02,
			"a block takes %.2fx (%d vs %d)" % [CombatMath.BLOCKED_TAKEN, dealt["blocked"], dealt["blow"]])
	var wild := sure.duplicate() as Skill
	wild.accuracy = 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	_check(CombatMath.strike(hero, brute, wild, rng)["missed"]
			and not CombatMath.strike(hero, brute, wild, rng, true)["missed"],
			"a timed swing always lands")
	_check(CombatMath.strike(brute, hero, wild, rng, true)["missed"],
			"and a block never makes a monster's miss a hit")
	_check(CombatMath.poise_damage(hero, sure, 0, true) == sure.stagger
			and CombatMath.poise_damage(brute, sure, 0, true) == roundi(sure.stagger * CombatMath.BLOCKED_POISE)
			and CombatMath.poise_damage(hero, sure, 0) == sure.stagger,
			"a block saves the player's guard, and a timed hit breaks no more than the skill says")

	# The runner. A window answered "no press" during the signal is the fight nobody
	# pressed in -- which is every fight before timed hits, roll for roll.
	_timing = &"none"
	var unasked := await _transcript(4321)
	_timing = &"late"
	_windows.clear()
	var unpressed := await _transcript(4321)
	_check(unasked == unpressed, "a fight nobody times is the fight it always was, roll for roll")
	var strikes := 0
	var asked_right := true
	var untimed: Array[CombatReport] = await _reports_of(4321)
	for report in untimed:
		if report.kind == CombatReport.Kind.SKILL and report.skill.kind == Skill.Kind.STRIKE:
			strikes += 1
	for window in _windows:
		asked_right = asked_right and window.skill.kind == Skill.Kind.STRIKE \
				and (window.attacking or window.targets.any(func(t: Combatant) -> bool: return t.is_player))
	_check(_windows.size() == strikes and strikes > 0,
			"one press is asked of every strike, and only of strikes (%d for %d)" % [_windows.size(), strikes])
	_check(asked_right and _windows.any(func(w: TimingWindow) -> bool: return w.attacking)
			and _windows.any(func(w: TimingWindow) -> bool: return not w.attacking),
			"the player's swings and the blows at them, both")

	_timing = &"timed"
	_spy(true)
	_set_player(20)
	_policy = &"attack"
	CombatManager.set_seed(4321)
	await CombatManager.start(Bestiary.single_encounter(Bestiary.get_enemy(&"lizardman_soldier"), 18))
	var timed_reports := _reports.filter(func(r: CombatReport) -> bool:
		return r.kind == CombatReport.Kind.SKILL and r.skill.kind == Skill.Kind.STRIKE)
	_check(not timed_reports.is_empty() and timed_reports.all(func(r: CombatReport) -> bool: return r.timed),
			"a press on the mark is said on the blow it timed")
	_spy(false)

	_timing = &"early"
	_spy(true)
	_set_player(20)
	CombatManager.set_seed(4321)
	await CombatManager.start(Bestiary.single_encounter(Bestiary.get_enemy(&"lizardman_soldier"), 18))
	_check(_reports.all(func(r: CombatReport) -> bool: return not r.timed),
			"mashing times nothing")
	_spy(false)

	# A window claimed and never pressed closes on the runner's clock, not the
	# view's: a stage gone mid-press can't park the fight.
	_timing = &"idle"
	_windows.clear()
	_set_player(60)
	var started := Time.get_ticks_msec()
	var result: CombatResult = await CombatManager.start(
			Bestiary.single_encounter(Bestiary.get_enemy(&"little_nepent"), 1))
	_check(result != null and result.victory and Time.get_ticks_msec() - started
			>= (_windows[0].lead + TimingWindow.REACH) * 1000.0 * 0.9,
			"a ring nobody presses closes itself")
	_timing = &"none"
	_test_cues()


## Every blow its own press ([member Skill.cue_lead], [member Skill.cue_rhythm]):
## so the player reads each swing rather than learning one beat.
func _test_cues() -> void:
	# Every strike in the game names its own -- the player's, every monster's, and
	# every monster's plain attack (a form's too, where it has one).
	var rampage: Skill = load(Bestiary.BOSS_SKILL)
	var strikes: Array[Skill] = [SkillLibrary.basic_attack()]
	for skill in SkillLibrary.all():
		if skill.kind == Skill.Kind.STRIKE:
			strikes.append(skill)
	strikes.append(rampage)
	# The player's hand is a style's: the plain attack, the general skills and that
	# style's ladder -- never two styles at once.
	var kits := {}
	for style in SkillLibrary.STYLES:
		var hand: Array[Skill] = [SkillLibrary.basic_attack()]
		hand.append_array(SkillLibrary.known(style, FloorTuning.MASTERY_MAX, 999))
		kits[StringName("player " + Skill.style_name(style))] = hand.filter(
				func(s: Skill) -> bool: return s.kind == Skill.Kind.STRIKE).map(
				func(s: Skill) -> Array: return [s.cue_lead, s.cue_rhythm])
	var bare: Array[String] = []
	for id in Bestiary.ENEMIES:
		var type := Bestiary.get_enemy(id)
		var forms: Array[EnemyType] = [type]
		for phase in type.phases:
			if phase.form != null:
				forms.append(phase.form)
		var kit: Array = [[rampage.cue_lead, rampage.cue_rhythm]]
		for form in forms:
			if form.strike_lead <= 0.0:
				bare.append(String(form.id))
			kit.append([form.strike_lead, form.strike_rhythm])
		var owned: Array[Skill] = []
		var all_skills: Array[Skill] = type.skills.duplicate()
		for phase in type.phases:
			all_skills.append_array(phase.skills)
		for skill in all_skills:
			if skill.kind == Skill.Kind.STRIKE and skill != rampage and skill not in owned:
				owned.append(skill)
				strikes.append(skill)
				kit.append([skill.cue_lead, skill.cue_rhythm])
		kits[id] = kit
	var unnamed := strikes.filter(func(s: Skill) -> bool: return s.cue_lead <= 0.0) \
			.map(func(s: Skill) -> String: return String(s.id))
	_check(unnamed.is_empty() and bare.is_empty(),
			"every strike and every plain attack has its own timing (unnamed: %s)" % str(unnamed + bare))
	var quick := strikes.filter(func(s: Skill) -> bool: return s.cue_lead > 0.0 and s.cue_lead < TimingWindow.REACH * 3.0)
	_check(quick.is_empty(), "and none comes too fast to see coming")
	# No two blows in one fight are pressed alike: the player's own, and each
	# monster's (a boss's rampage and every shape it takes among them).
	var twins: Array[String] = []
	for id in kits:
		var seen := {}
		for cue: Array in kits[id]:
			var key := "%.2f/%d" % [cue[0], cue[1]]
			if seen.has(key):
				twins.append("%s %s" % [id, key])
			seen[key] = true
	_check(twins.is_empty(), "no two blows in one hand are timed alike (%s)" % ", ".join(twins))

	# The window takes it: the skill's, a monster's plain attack its type's.
	var hero := _dummy("Hero", 10, 100, 5)
	hero.is_player = true
	var vorpal := SkillLibrary.get_skill(&"vorpal_strike")
	var swung := TimingWindow.new(hero, vorpal, [] as Array[Combatant])
	_check(swung.lead == vorpal.cue_lead and swung.rhythm == vorpal.cue_rhythm,
			"a sword skill is pressed on its own beat (%.2fs)" % swung.lead)
	var golem := Combatant.from_enemy(Bestiary.get_enemy(&"stone_golem"), 10)
	var bat := Combatant.from_enemy(Bestiary.get_enemy(&"cave_bat"), 10)
	var slow := TimingWindow.new(golem, SkillLibrary.basic_attack(), [hero] as Array[Combatant])
	var fast := TimingWindow.new(bat, SkillLibrary.basic_attack(), [hero] as Array[Combatant])
	_check(slow.lead == golem.source.strike_lead and fast.lead == bat.source.strike_lead
			and slow.lead > fast.lead,
			"a golem's fist comes slower than a bat's nip (%.2fs, %.2fs)" % [slow.lead, fast.lead])
	# Graded on its own lead, not the default.
	slow.clock = _fake_now
	_now = 0.0
	slow.claim()
	_now = TimingWindow.LEAD
	slow.press()
	_check(slow.grade == TimingWindow.Grade.EARLY, "pressed on another blow's beat, it is early")

	# Every rhythm starts out, meets the still ring at its lead and not before,
	# and stays on it.
	var drawn := true
	for rhythm in Skill.Rhythm.values():
		drawn = drawn and is_zero_approx(TimingRing.closing(rhythm, 0.0)) \
				and is_equal_approx(TimingRing.closing(rhythm, 1.0), 1.0)
		for i in 98:
			var share := TimingRing.closing(rhythm, i / 100.0)
			drawn = drawn and share >= 0.0 and share < 1.0
	_check(drawn, "every rhythm meets the ring on the beat, never before it")


## A window claimed at 0 and pressed at [param at] seconds, on the fake clock.
func _window_at(at: float) -> TimingWindow:
	var window := TimingWindow.new(_dummy("P", 0, 10, 5), SkillLibrary.basic_attack(), [] as Array[Combatant])
	window.clock = _fake_now
	_now = 0.0
	window.claim()
	_now = at
	window.press()
	return window


func _fake_now() -> float:
	return _now


## The reports of [method _transcript]'s fight with [param with_seed], untimed.
func _reports_of(with_seed: int) -> Array[CombatReport]:
	var was := _timing
	_timing = &"none"
	_spy(true)
	_set_player(20)
	_policy = &"attack"
	CombatManager.set_seed(with_seed)
	await CombatManager.start(Bestiary.single_encounter(Bestiary.get_enemy(&"lizardman_soldier"), 18))
	var reports: Array[CombatReport] = []
	reports.assign(_reports)
	_spy(false)
	_timing = was
	return reports


## The auto-player's hand on the press ([member _timing]).
func _on_timing_requested(window: TimingWindow) -> void:
	if _timing == &"none":
		return
	_windows.append(window)
	window.clock = _fake_now
	_now = 0.0
	window.claim()
	match _timing:
		&"timed":
			_now = window.lead
			window.press()
		&"early":
			window.press()
		&"late":
			_now = window.lead + TimingWindow.REACH * 2.0
			window.press()


## The last action logged before [param index] -- a report that isn't a death or
## a bar breaking, which can land between a blow and its follow-up -- or null.
func _report_before(index: int) -> CombatReport:
	for i in range(index - 1, -1, -1):
		if _log[i][0] != &"report":
			return null
		var report: CombatReport = _log[i][1]
		if report.kind not in [CombatReport.Kind.DEFEAT, CombatReport.Kind.PHASE, CombatReport.Kind.CHANGE]:
			return report
	return null


## The first report logged after [param index], or null.
func _report_after(index: int) -> CombatReport:
	for i in range(index + 1, _log.size()):
		if _log[i][0] == &"report":
			return _log[i][1]
	return null


func _log_turn(actor: Combatant) -> void:
	_log.append([&"turn", actor])


func _log_report(report: CombatReport) -> void:
	_log.append([&"report", report])


## A first-strike duel ([Duellist]): over at half the HP each side came in with,
## nobody lower than 1, nothing won -- and a rigged one turning into a real fight
## with the player paralysed, which can then be fled.
func _test_duels() -> void:
	print("\n-- duels --")
	_policy = &"attack"
	var outcomes := {"won": 0, "yielded": 0}
	var lowest := 1 << 30
	var settled := true
	var paid := false
	for trial in 12:
		_set_player(14)
		GameState.hp = GameState.max_hp - trial * 3
		var came_in := GameState.hp
		var xp_before := GameState.xp
		var col_before := GameState.col()
		_spy(true)
		CombatManager.set_seed(4200 + trial)
		var result: CombatResult = await CombatManager.start(Bestiary.duel_encounter(10, "Holt", null, false))
		var duellist: Combatant = null
		for report in _reports:
			for hit in report.hits:
				if not hit.target.is_player:
					duellist = hit.target
		_spy(false)
		if result == null or not result.duel or result.betrayed:
			settled = false
			continue
		lowest = mini(lowest, GameState.hp)
		paid = paid or GameState.xp != xp_before or GameState.col() != col_before
		if result.victory:
			outcomes["won"] += 1
			settled = settled and duellist != null and duellist.hp <= duellist.max_hp / 2 and duellist.hp >= 1
		elif result.yielded:
			outcomes["yielded"] += 1
			settled = settled and GameState.hp <= came_in / 2 and not result.defeated()
		else:
			settled = false
	_check(settled and outcomes["won"] + outcomes["yielded"] == 12,
			"a duel ends with one side at half what it came in with (%d won, %d yielded)" % [
				outcomes["won"], outcomes["yielded"]])
	_check(lowest >= 1, "and nobody goes lower than 1 HP in one (lowest %d)" % lowest)
	_check(not paid, "a duel pays no XP and no Col")

	# Rigged: the duel is decided, the duellist won't have it, and you can't move.
	_set_player(14)
	_spy(true)
	CombatManager.set_seed(4300)
	var rigged: CombatResult = await CombatManager.start(Bestiary.duel_encounter(10, "Holt", null, true))
	var refused := _reports.any(func(report: CombatReport) -> bool:
			return report.kind == CombatReport.Kind.YIELD and not report.success)
	var paralysed := _reports.any(func(report: CombatReport) -> bool:
			return report.skill != null and report.skill.id == &"paralysis_edge" \
					and report.hits.any(func(hit: CombatReport.Hit) -> bool: return hit.target.is_player))
	var lost_turns := _reports.filter(func(report: CombatReport) -> bool:
			return report.kind == CombatReport.Kind.SKIPPED and report.actor.is_player).size()
	_spy(false)
	_check(rigged != null and rigged.betrayed and refused and paralysed and lost_turns >= 1,
			"a rigged duel ends in a refusal and a paralysis pick (%d turns lost)" % lost_turns)
	_check(rigged != null and (rigged.victory or rigged.defeated()),
			"and is then fought to the end")

	# Fled by someone fast enough to get away: the runner refuses it until the duel
	# is off, and the auto-player swings instead.
	_policy = &"flee"
	var fled := false
	for attempt in 8:
		_set_player(40)
		CombatManager.set_seed(4400 + attempt)
		var result: CombatResult = await CombatManager.start(Bestiary.duel_encounter(10, "Holt", null, true))
		if result != null and result.fled:
			fled = result.betrayed
			break
	_check(fled, "a duel can't be fled, but a duellist who turned orange can be")
	_policy = &"attack"


## A boss's HP bars ([BossPhase]): the HP shared between them, a bar emptied
## filling the next and starting its phase -- a clean slate, the phase's moves,
## stats and name -- and the fight only won on the last.
func _test_phases() -> void:
	print("\n-- HP bars and phases --")
	var illfang := Bestiary.get_enemy(&"illfang")
	_check(illfang.bars() == 4, "Illfang fights on four bars (%d)" % illfang.bars())
	var whole := Combatant.from_enemy(illfang, 5)
	_check(absi(whole.max_hp * whole.bars - illfang.hp_at(5)) <= whole.bars,
			"his HP is shared between them, not added to (%d x %d against %d)" % [
				whole.max_hp, whole.bars, illfang.hp_at(5)])
	var nodachi := load("res://resources/skills/enemy/nodachi_flurry.tres") as Skill
	_check(nodachi not in whole.skills, "the nodachi stays sheathed on the first bar")

	# A bar emptied: the next is full at once, and what was left of the blow is lost.
	var boss := Combatant.from_enemy(illfang, 5)
	boss.apply_status(load("res://resources/statuses/poison.tres"))
	boss.poise = 1
	var dealt := boss.take_damage(boss.max_hp + 50)
	_check(dealt == boss.max_hp and boss.hp == boss.max_hp and boss.breaking and boss.is_alive(),
			"a blow that empties a bar takes only that bar, and the next is full")
	_check(not boss.take_stagger(99), "a breaking bar can't be staggered")
	var phase := boss.enter_phase()
	_check(phase != null and not boss.breaking and boss.bars_left() == 3,
			"entering the next phase leaves three bars (%d)" % boss.bars_left())
	_check(boss.statuses.is_empty() and boss.poise == boss.max_poise,
			"a new bar starts clean: no statuses, poise whole")
	boss.take_damage(boss.max_hp)
	boss.enter_phase()
	var attack := boss.attack
	var speed := boss.speed
	boss.take_damage(boss.max_hp)
	boss.enter_phase()
	_check(nodachi in boss.skills and SkillLibrary.basic_attack() in boss.usable_skills(),
			"on his last bar Illfang draws the nodachi")
	_check(boss.attack > attack and boss.speed > speed,
			"and fights harder and faster with it (%d->%d attack, %d->%d speed)" % [
				attack, boss.attack, speed, boss.speed])
	_check(boss.phase.form != null and boss.battler == boss.phase.form.battler,
			"and looks it")
	boss.take_damage(boss.max_hp + 1)
	_check(not boss.is_alive() and not boss.breaking, "the last bar emptied is a death")

	# The runner: a phase is reported, the fight is only won on the last bar, and
	# the kill is announced once.
	_set_player(40)
	_spy(true)
	_policy = &"attack"
	CombatManager.set_seed(100)
	var encounter := Bestiary.boss_encounter(1)
	var result: CombatResult = await CombatManager.start(encounter)
	var phases := _reports.filter(func(r: CombatReport) -> bool:
		return r.kind == CombatReport.Kind.PHASE)
	_check(result.victory, "a level-40 player cuts through all four of Illfang's bars")
	_check(phases.size() == 3, "each bar broken is reported (%d)" % phases.size())
	_check(phases.all(func(r: CombatReport) -> bool: return r.phase != null and r.actor.source == illfang),
			"with the phase it starts")
	_check(_defeated.count(&"illfang") == 1, "and Illfang falls once (%d)" % _defeated.count(&"illfang"))
	_spy(false)

	# The last fight: Hisukurifu's four bars, each another shape of him.
	var final := Bestiary.boss_encounter(FloorTuning.TOP_FLOOR)
	_check(final.boss_name == FloorTuning.FINAL_BOSS and final.enemies.size() == 1,
			"floor 100's boss is %s, alone" % final.boss_name)
	var names := PackedStringArray()
	var him := Bestiary.build_boss(final.enemies[0], final.level, final.boss_name)
	names.append(him.display_name)
	while him.bars_left() > 1:
		him.take_damage(him.max_hp)
		him.enter_phase()
		names.append(him.display_name)
	_check(names.size() == 4 and Array(names).filter(func(n: String) -> bool:
			return names.count(n) == 1).size() == 4,
			"he fights as four different things (%s)" % ", ".join(names))
	var spoken := 0
	for each in final.enemies[0].phases:
		if each.interlude() != null:
			spoken += 1
			for line in each.interlude().lines:
				if "{" in line.text:
					spoken = -100
	_check(spoken == 3, "and has something to say at every bar, every key filled in")

	# The Game Master's bar goes out with a parting shot ([member BossPhase.parting]):
	# Explosion, cast in the shape that is leaving, before the gi takes over.
	_set_player(150)
	_spy(true)
	_policy = &"attack"
	CombatManager.set_seed(100)
	await CombatManager.start(Bestiary.boss_encounter(FloorTuning.TOP_FLOOR))
	var parting := _reports.filter(func(r: CombatReport) -> bool:
		return r.kind == CombatReport.Kind.PHASE or r.skill != null and r.skill.id == &"explosion")
	_check(parting.size() >= 2 and parting[0].kind == CombatReport.Kind.SKILL \
			and parting[1].kind == CombatReport.Kind.PHASE,
			"his first bar breaks with Explosion, before the next shape takes over")
	_check(not parting.is_empty() and parting[0].text.begins_with(FloorTuning.FINAL_BOSS + "'s bar"),
			"cast by the Game Master, not the black belt (%s)" % (parting[0].text if not parting.is_empty() else "none"))
	_spy(false)


func _spy_turn(actor: Combatant) -> void:
	_turns.append([CombatManager.round_number(), actor.is_player])


func _test_determinism() -> void:
	print("\n-- determinism --")
	var first := await _transcript(1234)
	var same := await _transcript(1234)
	var other := await _transcript(9999)
	_check(first == same, "the same seed replays the same fight")
	_check(first != other, "a different seed plays a different fight")
	_check(Bestiary.boss_encounter(63).boss_name == Bestiary.boss_encounter(63).boss_name,
			"a floor's boss is the same boss every time")


## Fights a fixed battle and returns the log, so two runs can be compared.
func _transcript(with_seed: int) -> PackedStringArray:
	_set_player(20)
	_policy = &"attack"
	_spy(true)
	CombatManager.set_seed(with_seed)
	await CombatManager.start(
			Bestiary.single_encounter(Bestiary.get_enemy(&"lizardman_soldier"), 18))
	var lines := PackedStringArray()
	for report in _reports:
		var amounts := PackedStringArray()
		for hit in report.hits:
			amounts.append(str(hit.amount))
		lines.append("%s|%s" % [report.text, ",".join(amounts)])
	_spy(false)
	return lines


# --- balance ---------------------------------------------------------------

## The check that keeps the tower climbable. These numbers were measured, not
## chosen: if a stat edit moves them, the climb has changed shape and somebody
## should decide whether that was intended.
func _test_balance() -> void:
	print("\n-- balance --")
	_policy = &"play"
	# A sword in the hand, with nothing on it: the player swings an edge, and the
	# curve's numbers are the bare ones they were measured on.
	var blade := Item.new()
	blade.id = &"balance_blade"
	blade.kind = Item.Kind.WEAPON
	blade.damage = Skill.Damage.SLASH
	blade.style = Skill.Style.ONE_HANDED
	Inventory.clear()
	Inventory.add(blade)
	Inventory.equip(blade)
	_check(GameState.weapon_damage() == Skill.Damage.SLASH, "the balance is fought with a blade")

	# The levels every check below fights at are only worth measuring if the climb
	# puts players there. A player who kills each floor's monsters and its boss, every
	# kill paying what CombatMath.xp_share lets it, must reach each boss near its
	# level -- not under it, and not drifting away above it, as the climb did before
	# the falloff (2026-11-30: +9 at floor 50, +39 at the top, every boss a walkover).
	var climbed := 1
	var climb_xp := 0
	var worst_over := -1000
	var worst_under := 1000
	for n in range(1, FloorTuning.TOP_FLOOR + 1):
		var pool := Bestiary.pool_for_floor(n)
		var each := 0.0
		for type in pool:
			each += type.xp_at(FloorTuning.enemy_level(n))
		each /= pool.size()
		for kill in FloorTuning.monster_count(n):
			climb_xp += roundi(each * CombatMath.xp_share(climbed, FloorTuning.enemy_level(n)))
			while climb_xp >= GameState.XP_BASE + GameState.XP_STEP * (climbed - 1):
				climb_xp -= GameState.XP_BASE + GameState.XP_STEP * (climbed - 1)
				climbed += 1
		if n >= 3:
			worst_over = maxi(worst_over, climbed - FloorTuning.boss_level(n))
			worst_under = mini(worst_under, climbed - FloorTuning.boss_level(n))
		var boss := Bestiary.build_boss(Bestiary.boss_encounter(n).enemies[0], FloorTuning.boss_level(n), "boss")
		climb_xp += roundi(boss.xp_reward * CombatMath.xp_share(climbed, FloorTuning.boss_level(n)))
		while climb_xp >= GameState.XP_BASE + GameState.XP_STEP * (climbed - 1):
			climb_xp -= GameState.XP_BASE + GameState.XP_STEP * (climbed - 1)
			climbed += 1
	print("       the climb reaches its bosses between %+d and %+d levels of them" % [worst_under, worst_over])
	_check(worst_under >= 0, "the climb never reaches a boss under its level (%+d)" % worst_under)
	_check(worst_over <= 6, "nor drifts more than six over it (%+d)" % worst_over)

	var illfang_at_3 := await _win_rate(1, 3, 12)
	var illfang_at_5 := await _win_rate(1, 5, 12)
	_check(illfang_at_3 < 12, "Illfang is not a walkover at level 3 (%d/12)" % illfang_at_3)
	_check(illfang_at_5 >= 9, "Illfang is beatable at level 5 (%d/12)" % illfang_at_5)

	# Every band's boss, and every authored one past Illfang, fought at the level
	# its floor expects. None of them should be hopeless and none should be free.
	var floors: Array[int] = [10, 30, 50, 70, 90, 100]
	for floor_number in Bestiary.AUTHORED_BOSSES:
		if floor_number > 1 and floor_number not in floors:
			floors.append(floor_number)
	floors.sort()
	# The last fight is fought 24 times, at the same bar of half: it is meant to be
	# near even, and 8 fights of a near-even fight read 3/8 or 5/8 as the dice fall.
	# Measured 2026-11-29 at 14/24 with every sword skill, 13/24 with the six that
	# came by level before -- the 8-fight cell had gone from 5/8 to 3/8 between them.
	for floor_number in floors:
		var level := FloorTuning.enemy_level(floor_number) + 6
		var trials := 24 if floor_number == FloorTuning.TOP_FLOOR else 8
		var wins := await _win_rate(floor_number, level, trials)
		_check(wins * 2 >= trials, "floor %d's boss is beatable at level %d (%d/%d)" % [
				floor_number, level, wins, trials])

	var fair := await _win_rate(50, 12, 4)
	_check(fair == 0, "a badly underlevelled player loses to a floor 50 boss (%d/4)" % fair)
	# The last fight is the hardest in the game: measured over 32 fights at 16/32 at
	# the level its floor expects, 9/32 six short and 3/32 twelve short (the old
	# paladin's four bars: 17, 8 and 2).
	var early := await _win_rate(FloorTuning.TOP_FLOOR, FloorTuning.enemy_level(FloorTuning.TOP_FLOOR) - 6, 8)
	_check(early <= 2, "Hisukurifu is no walkover twelve levels short (%d/8)" % early)

	# Floor events ([FloorEvents]), met partway up their floor: a field boss -- a
	# floor's monster fought as a boss, alone -- and the pair of player killers. The
	# player there is a few levels short of what the floor's boss expects.
	for floor_number: int in [5, 30, 60, 90]:
		var level := FloorTuning.enemy_level(floor_number) + 4
		var keeper := await _event_rate(_field_boss(floor_number), level, 8)
		var killers := await _event_rate(Bestiary.ambush_encounter(floor_number), level, 8)
		print("       floor %d at level %d: field boss %d/8, player killers %d/8" % [
				floor_number, level, keeper, killers])
		_check(keeper >= 4, "floor %d's field boss is beatable at level %d (%d/8)" % [floor_number, level, keeper])
		_check(killers >= 6, "floor %d's player killers are beatable at level %d (%d/8)" % [floor_number, level, killers])
	# A duel, at the same level: a contest, not a formality -- and a rigged one,
	# paralysed partway, something a careful player usually survives.
	for floor_number: int in [5, 30, 60, 90]:
		var level := FloorTuning.enemy_level(floor_number) + 4
		var duels := await _event_rate(Bestiary.duel_encounter(floor_number, "Holt", null, false), level, 12)
		var rigged := await _event_rate(Bestiary.duel_encounter(floor_number, "Holt", null, true), level, 12)
		print("       floor %d at level %d: duel %d/12, rigged duel %d/12" % [
				floor_number, level, duels, rigged])
		_check(duels >= 6, "floor %d's duellist can be beaten at level %d (%d/12)" % [floor_number, level, duels])
		_check(rigged >= 4, "floor %d's rigged duel can be survived at level %d (%d/12)" % [floor_number, level, rigged])
	# Measured: as hard as the floor's own boss for the same player, give or take
	# -- 1/8 at four levels short on floor 60, where the boss (then the Chimera, before
	# Rimefire) was 4/8.
	var reckless := await _event_rate(_field_boss(60), FloorTuning.enemy_level(60) - 8, 6)
	_check(reckless <= 2, "a field boss is no walkover for an underlevelled player (%d/6 on floor 60)" % reckless)

	# Timed hits are on top of the curve, never in it: every number above is a
	# player who never presses. A player who times every press is the ceiling, and
	# it must not flatten the climb -- measured (2026-11-26) at 5/8 against
	# Hisukurifu twelve short, Illfang 0/12 at level 2, floor 50 0/4 at level 12.
	_timing = &"timed"
	var pressed_top := await _win_rate(FloorTuning.TOP_FLOOR, FloorTuning.enemy_level(FloorTuning.TOP_FLOOR) - 6, 8)
	var pressed_early := await _win_rate(1, 2, 12)
	var pressed_fair := await _win_rate(50, 12, 4)
	_timing = &"none"
	_check(pressed_top <= 6, "timing every press, Hisukurifu twelve levels short is still no certainty (%d/8)" % pressed_top)
	_check(pressed_early <= 3, "nor is Illfang at level 2 (%d/12)" % pressed_early)
	_check(pressed_fair == 0, "and a badly underlevelled player still loses to floor 50 (%d/4)" % pressed_fair)


func _win_rate(floor_number: int, level: int, trials: int) -> int:
	var wins := 0
	for trial in trials:
		_set_player(level)
		CombatManager.set_seed(floor_number * 1000 + trial)
		var result: CombatResult = await CombatManager.start(Bestiary.boss_encounter(floor_number))
		if result != null and result.victory:
			wins += 1
	return wins


## How many of [param trials] fights against [param encounter] a player of
## [param level] wins.
func _event_rate(encounter: Encounter, level: int, trials: int) -> int:
	var wins := 0
	for trial in trials:
		_set_player(level)
		CombatManager.set_seed(encounter.floor_number * 1000 + trial + 77)
		var result: CombatResult = await CombatManager.start(encounter)
		if result != null and result.victory:
			wins += 1
	return wins


## Floor [param floor_number]'s field boss: the first of its pool, fought as a boss.
func _field_boss(floor_number: int) -> Encounter:
	var encounter := Bestiary.single_encounter(Bestiary.pool_for_floor(floor_number)[0],
			FloorTuning.field_boss_level(floor_number), floor_number)
	encounter.is_boss = true
	return encounter


# --- helpers ---------------------------------------------------------------

## The auto-player.
##
## Every branch falls back to a plain attack when the runner refuses the move,
## exactly as the battle menu does -- it leaves the menu up rather than
## consuming the turn. A policy that shrugs and returns leaves the turn loop
## parked forever with nobody to answer it, which is a hung suite, not a
## failing one.
func _on_command_requested(actor: Combatant) -> void:
	var enemies := CombatManager.living_enemies()
	if enemies.is_empty():
		return

	var accepted := false
	match _policy:
		&"flee":
			accepted = CombatManager.submit(CombatAction.flee())
		&"double_slant":
			# Illegal from the second use onwards: the runner must refuse it and
			# still take a legal answer for the same turn.
			accepted = CombatManager.submit(CombatAction.use(_policy_skill, enemies[0]))
		&"play":
			accepted = _play_well(actor, enemies)
		&"sequence":
			# One step of [member _sequence] a command, then plain attacks; null is
			# Defend.
			var step: Skill = _sequence[_sequence_at] if _sequence_at < _sequence.size() else SkillLibrary.basic_attack()
			_sequence_at += 1
			accepted = CombatManager.submit(CombatAction.defend() if step == null
					else CombatAction.use(step, enemies[0]))
		_:
			accepted = CombatManager.submit(
					CombatAction.use(SkillLibrary.basic_attack(), enemies[0]))

	if not accepted:
		CombatManager.submit(CombatAction.use(SkillLibrary.basic_attack(), enemies[0]))


## Competent, not optimal: heal when low, biggest thing off cooldown otherwise,
## weakest enemy first. Roughly how an attentive player fights, which is the
## standard the balance checks are written against. "Biggest" counts the target's
## affinities, since the fight says "Weak!" the first time and an attentive player
## remembers it.
func _play_well(actor: Combatant, enemies: Array[Combatant]) -> bool:
	# Weakest by all its HP, not by the bar it is on: a boss's bar is a fraction
	# of it, and the escort beside it is still the one to cut down first.
	var target: Combatant = enemies[0]
	for enemy in enemies:
		if enemy.max_hp * enemy.bars < target.max_hp * target.bars:
			target = enemy

	var best: Skill = SkillLibrary.basic_attack()
	var best_worth := _worth(actor, target, best)
	for skill in actor.usable_skills():
		if skill.kind == Skill.Kind.HEAL:
			if actor.hp_ratio() < 0.45:
				return CombatManager.submit(CombatAction.use(skill, actor))
			continue
		var worth := _worth(actor, target, skill)
		if worth > best_worth:
			best = skill
			best_worth = worth
	return CombatManager.submit(CombatAction.use(best, target))


## What [param skill] is worth against [param target]: its power over all its hits,
## as the target's affinity to it takes it, a Skill Connect's bonus if it would
## connect, and spread over the turn a charge costs.
func _worth(actor: Combatant, target: Combatant, skill: Skill) -> float:
	var worth := skill.power * skill.hits * CombatMath.affinity_taken(target.affinity_to(actor.damage_of(skill)))
	if skill.connects_after(actor.last_skill):
		worth *= CombatMath.CONNECT_TAKEN
	return worth / (1.0 + skill.charge)


## A bare combatant with the stats a check needs and nothing else.
func _dummy(dummy_name: String, defense: int, max_hp: int, speed: int, attack := 20) -> Combatant:
	var c := Combatant.new()
	c.display_name = dummy_name
	c.level = 1
	c.max_hp = max_hp
	c.hp = max_hp
	c.attack = attack
	c.defense = defense
	c.speed = speed
	c.max_poise = 100
	c.poise = 100
	return c


## The player as GameState would have them at [param level], following the curve
## in GameState._level_up() -- a sword in hand, trained as far as that level
## expects ([method FloorTuning.mastery_for_level]). With nothing worn the sword is
## [method _bare_sword]: a one-handed style that lands as bare hands do and adds
## nothing, so every fight here is the fight it was when skills came by level.
func _set_player(level: int) -> void:
	GameState.level = level
	GameState.max_hp = 60 + 6 * (level - 1)
	GameState.attack = 8 + 2 * (level - 1)
	GameState.defense = 4 + (level - 1)
	GameState.speed = 10 + (level / 2)
	GameState.hp = GameState.max_hp
	GameState.xp = 0
	if GameState.weapon_style() == Skill.Style.NONE:
		var sword := _bare_sword()
		Inventory.add(sword)
		Inventory.equip(sword)
	GameState.set_mastery(GameState.weapon_style(), FloorTuning.mastery_for_level(level))


## A one-handed sword with nothing to it: no bonus, no damage of its own (so bare
## hands' blunt). What a fight here holds when the check doesn't care.
func _bare_sword() -> Item:
	var sword := Item.new()
	sword.id = &"test_sword"
	sword.kind = Item.Kind.WEAPON
	sword.style = Skill.Style.ONE_HANDED
	return sword


func _spy(on: bool) -> void:
	_reports.clear()
	_defeated.clear()
	_items.clear()
	if on:
		CombatManager.action_resolved.connect(_spy_report)
		EventBus.enemy_defeated.connect(_spy_defeat)
		EventBus.item_added.connect(_spy_item)
	else:
		CombatManager.action_resolved.disconnect(_spy_report)
		EventBus.enemy_defeated.disconnect(_spy_defeat)
		EventBus.item_added.disconnect(_spy_item)


func _spy_report(report: CombatReport) -> void:
	_reports.append(report)
	if _break_charges and report.kind == CombatReport.Kind.CHARGE and report.actor.is_player:
		report.actor.staggered = true


func _spy_defeat(enemy_id: StringName) -> void:
	_defeated.append(enemy_id)


func _spy_item(item_id: StringName, _amount: int) -> void:
	_items.append(item_id)


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if condition:
		print("  ok   ", description)
	else:
		print("  FAIL ", description)
		_failures.append(description)
