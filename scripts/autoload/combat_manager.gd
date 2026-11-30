extends Node
## Runs a battle. Owns the turn loop, never a pixel of it.
##
## The same split as [DialogueRunner]: this decides who acts, what it costs and
## who wins; [code]ui/battle_hud.tscn[/code] and the [BattleStage] it puts on the
## map listen to the signals below, and the menu calls [method submit] back with
## the player's choice. Nothing here touches a node of either, which is why [code]test/combat_test.tscn[/code]
## can fight a hundred battles with no UI loaded at all.
##
## Typical use, from the labyrinth door:
##     var result := await CombatManager.start(Bestiary.boss_encounter(3))
##     if result.victory:
##         GameState.clear_floor(3)
##
## The caller is responsible for what a defeat means -- this reports it and
## writes the player's HP back to [GameState], but it does not decide whether
## you respawn, reload or die for real.

## The fight is set up and about to begin. Both arrays are live [Combatant]s;
## a view may hold on to them until [signal combat_finished].
signal combat_began(encounter: Encounter, party: Array[Combatant], enemies: Array[Combatant])
signal round_began(round_number: int)
signal turn_began(actor: Combatant)
## The player must choose. Answer with [method submit].
signal command_requested(actor: Combatant)
## Something happened: a swing, a poison tick, a death. One per resolved step,
## in the order they occurred.
signal action_resolved(report: CombatReport)
signal combat_finished(result: CombatResult)
## A strike the player is part of is about to land: a view that will show the
## cue claims [param window] during this signal and reports the press to it
## ([TimingWindow]). Unclaimed, the blow lands untimed at once.
signal timing_requested(window: TimingWindow)

## A fight that has gone this long is not going to resolve itself.
const MAX_ROUNDS := 50
## A held change ([member BossPhase.hold]): the broken shape flickers this share
## of the hold in silence before anything is said.
const HELD_BREAK := 0.5
## A multi-hit skill's blows land this share of [member step_delay] apart.
const HIT_BEAT_SHARE := 0.2

## Seconds the loop waits after each step so a view can animate it. Tests set
## this to 0; the runner then yields a frame instead, keeping the loop async
## without spending real time.
var step_delay := 0.55

var _encounter: Encounter = null
var _party: Array[Combatant] = []
var _enemies: Array[Combatant] = []
var _actor: Combatant = null
var _round := 0
var _running := false
var _awaiting := false
## The action [method submit] accepted, held until [method _decide] picks it up.
## Kept as state rather than passed by signal alone so a caller that answers
## *during* [signal command_requested] -- an auto-battler, a replay, a test --
## is not answering before the loop is listening.
var _pending: CombatAction = null
var _rng := RandomNumberGenerator.new()
## What falls when a fight is won. Dice of its own, so tuning a drop rate never
## moves a measured win rate: the fight's rolls are the same whatever the loot
## table says.
var _loot_rng := RandomNumberGenerator.new()
## A first-strike duel still being fought as one ([member Encounter.first_strike]),
## and the HP each side yields at: half of what it came in with.
var _duel := false
var _yield_at: Dictionary[Combatant, int] = {}
## The ring open now, while the runner waits on it.
var _ring: TimingWindow = null
var _betrayed := false
## Whether the action being resolved staggered anyone: a follow-up is owed
## ([method _follow_up]).
var _broke_poise := false

## Parked on while the player decides. Private for the same reason
## [DialogueRunner]'s are: input must go through [method submit], which is the
## one place that refuses an illegal move.
signal _command_submitted(action: CombatAction)


# --- public state ----------------------------------------------------------

func is_running() -> bool:
	return _running


func is_awaiting_command() -> bool:
	return _awaiting


func current_actor() -> Combatant:
	return _actor


func current_encounter() -> Encounter:
	return _encounter


func party() -> Array[Combatant]:
	return _party


func enemies() -> Array[Combatant]:
	return _enemies


func living_enemies() -> Array[Combatant]:
	return _living(_enemies)


func round_number() -> int:
	return _round


## Whether the player may run from this fight now: the encounter's rule, or a duel
## that has stopped being one -- a betrayed duellist is just an orange player.
func can_flee() -> bool:
	return _encounter != null and (_encounter.can_flee or _betrayed)


## Fixes the dice. Combat is random by default; tests and (later) replays seed it
## so the same fight plays out the same way twice.
func set_seed(value: int) -> void:
	_rng.seed = value
	_loot_rng.seed = hash([value, &"loot"])


# --- running a fight -------------------------------------------------------

## Fights [param encounter] to a conclusion and returns how it went. Awaitable:
## callers get control back only once the battle is over.
func start(encounter: Encounter) -> CombatResult:
	if _running:
		push_warning("CombatManager: a battle is already running.")
		return null
	if encounter == null or encounter.enemies.is_empty():
		push_error("CombatManager: refusing to start an empty encounter.")
		return null

	_begin(encounter)
	var result := await _fight()
	_end(result)
	return result


## The player's answer to [signal command_requested]. Returns false and changes
## nothing if the move is illegal -- an out-of-range target, a skill still on
## cooldown, fleeing a boss. The UI checks too; this is the check that counts.
func submit(action: CombatAction) -> bool:
	if not _awaiting or action == null or _actor == null:
		return false
	match action.kind:
		CombatAction.Kind.SKILL:
			if action.skill == null or not _actor.is_ready(action.skill):
				return false
			if action.skill not in _actor.usable_skills():
				return false
		CombatAction.Kind.FLEE:
			if not can_flee():
				return false
		CombatAction.Kind.FORFEIT:
			return false
		CombatAction.Kind.ITEM:
			# Checked here and not only in the menu: the bag can empty between
			# the menu being drawn and the answer arriving.
			if action.item == null or not action.item.usable_in_battle:
				return false
			if not action.item.has_effect() or not Inventory.has(action.item.id):
				return false
	_awaiting = false
	_pending = action
	_command_submitted.emit(action)
	return true


## Answers the command being waited on for a player who isn't there: they fall
## where they stand, saying [param text], and the fight is lost. [IdleWatch] is
## the one caller -- a marathon left at the command menu would otherwise wait on
## it forever. False, and nothing changes, unless the player's command is being
## waited on.
func forfeit(text: String) -> bool:
	# A lesson's ring waits for a press nobody will make: let it go, and the
	# player's turn comes round to be forfeited.
	if _ring != null and not _ring.answered:
		_ring.close()
	if not _awaiting or _actor == null or not _actor.is_player:
		return false
	_awaiting = false
	_pending = CombatAction.forfeit(text)
	_command_submitted.emit(_pending)
	return true


func _begin(encounter: Encounter) -> void:
	_running = true
	_encounter = encounter
	_round = 0
	_actor = null

	_party = [Combatant.from_player()]
	_enemies = []
	for index in encounter.enemies.size():
		var type := encounter.enemies[index]
		var enemy_name := encounter.name_for(index)
		if encounter.is_boss and index == 0:
			_enemies.append(Bestiary.build_boss(type, encounter.level, enemy_name, encounter.boss_might))
		else:
			_enemies.append(Combatant.from_enemy(type, encounter.level, enemy_name))
	_duel = encounter.first_strike
	_betrayed = false
	_yield_at.clear()
	for each in _party + _enemies:
		_yield_at[each] = each.hp / 2

	GameState.push_input_lock()
	EventBus.combat_started.emit(encounter.id)
	combat_began.emit(encounter, _party, _enemies)


func _fight() -> CombatResult:
	var result := CombatResult.new()
	await _pause()

	while _round < MAX_ROUNDS:
		_round += 1
		round_began.emit(_round)
		if _round == 1:
			await _announce_opening()
		for actor in _turn_order():
			if not actor.is_alive():
				continue  # felled earlier this round
			var over := await _take_turn(actor, result)
			if over:
				result.rounds = _round
				return result
	result.rounds = _round
	result.stalemate = true
	return result


## Speed decides the order, recomputed every round so a slow debuff bites
## immediately. Ties go to the player: being outsped should cost a stat, not a
## coin flip. The first round belongs to whichever side struck first, if either did.
func _turn_order() -> Array[Combatant]:
	var opening := _opening_this_round()
	var order: Array[Combatant] = []
	if opening != Encounter.Opening.ENEMIES_FIRST:
		order.append_array(_living(_party))
	if opening != Encounter.Opening.PARTY_FIRST:
		order.append_array(_living(_enemies))
	order.sort_custom(func(a: Combatant, b: Combatant) -> bool:
		if a.effective_speed() != b.effective_speed():
			return a.effective_speed() > b.effective_speed()
		return a.is_player and not b.is_player)
	return order


func _opening_this_round() -> Encounter.Opening:
	if _round != 1 or _encounter == null:
		return Encounter.Opening.NORMAL
	return _encounter.opening


func _announce_opening() -> void:
	match _opening_this_round():
		Encounter.Opening.PARTY_FIRST:
			await _report(CombatReport.make(CombatReport.Kind.OPENING, _party[0],
					"You catch %s off guard!" % _encounter.label()))
		Encounter.Opening.ENEMIES_FIRST:
			await _report(CombatReport.make(CombatReport.Kind.OPENING, _enemies[0],
					"%s catches you from behind!" % _encounter.label()))


## Runs one combatant's turn. Returns true when the battle ended during it.
func _take_turn(actor: Combatant, result: CombatResult) -> bool:
	_actor = actor
	actor.defending = false
	actor.tick_cooldowns()
	actor.post_motion = maxi(0, actor.post_motion - 1)
	turn_began.emit(actor)
	EventBus.turn_started.emit(actor.display_name)

	# Whether the turn can be taken is decided before the statuses age, or a
	# one-turn daze would expire on the very turn it was meant to cost.
	var incapacitated := actor.is_incapacitated()
	var was_staggered := actor.staggered

	if await _tick_statuses(actor):
		return await _settle(result)

	if incapacitated:
		# A charge drawn back is the first thing a lost turn costs.
		if actor.charging != null:
			var lost := CombatReport.make(CombatReport.Kind.CHARGE_LOST, actor,
					"%s loses the charge on %s!" % [actor.display_name, actor.charging.label()])
			lost.skill = actor.charging
			actor.charging = null
			actor.charge_target = null
			await _report(lost)
		actor.last_skill = &""
		var reason := "reels, off balance" if was_staggered else "cannot move"
		var skipped := CombatReport.make(CombatReport.Kind.SKIPPED, actor,
				"%s %s." % [actor.display_name, reason])
		actor.recover_from_stagger()
		await _report(skipped)
		EventBus.turn_ended.emit(actor.display_name)
		return await _settle(result)

	_broke_poise = false
	var action: CombatAction = null
	if actor.charging != null:
		# A charge drawn back lands now, nobody asked.
		action = CombatAction.use(actor.charging, actor.charge_target)
	else:
		action = await _decide(actor)
	await _resolve(actor, action, result)
	# Read before settling: a bar breaking there may strike out of turn (a
	# parting, an opener), and its stagger is the boss's, not this actor's.
	var owed := _broke_poise
	if await _settle(result):
		EventBus.turn_ended.emit(actor.display_name)
		return true
	if owed and actor.is_player and actor.is_alive() and not actor.is_incapacitated():
		return await _follow_up(actor, result)
	EventBus.turn_ended.emit(actor.display_name)
	return false


## A stagger pays the one who broke it: a second action at once, inside the same
## turn -- so nothing ages for it, no cooldown, no post-motion, no status -- and
## the reeling target is still reeling when it lands. One a turn: the follow-up
## breaking someone else earns nothing more, or Horizontal Arc through a pack
## would be a turn that never ends.
##
## The player's alone (decided 2026-11-26): it pays the planning a weakness asks
## for, which only the player does. Monsters' staggers still cost the player a
## turn, as they always have -- paid out to them too, a level-3 player beat
## Illfang 2 times in 12 instead of 11.
func _follow_up(actor: Combatant, result: CombatResult) -> bool:
	await _report(CombatReport.make(CombatReport.Kind.FOLLOW_UP, actor,
			"%s presses the opening!" % actor.display_name))
	var action := await _decide(actor)
	await _resolve(actor, action, result)
	EventBus.turn_ended.emit(actor.display_name)
	return await _settle(result)


## Ages [param actor]'s statuses. Returns true if it died to one of them.
func _tick_statuses(actor: Combatant) -> bool:
	if actor.statuses.is_empty():
		return false
	var delta := actor.tick_statuses()
	if delta != 0:
		var verb := "takes %d damage" % -delta if delta < 0 else "recovers %d HP" % delta
		var report := CombatReport.make(CombatReport.Kind.STATUS, actor,
				"%s %s." % [actor.display_name, verb])
		var hit := CombatReport.Hit.new(actor)
		hit.amount = delta
		report.add_hit(hit)
		await _report(report)
	if not actor.is_alive():
		await _announce_defeat(actor)
		return true
	return false


func _decide(actor: Combatant) -> CombatAction:
	if not actor.is_player:
		return _ai_choose(actor)
	_pending = null
	_awaiting = true
	command_requested.emit(actor)
	if _pending == null:
		await _command_submitted
	var action := _pending
	_pending = null
	return action


func _resolve(actor: Combatant, action: CombatAction, result: CombatResult) -> void:
	# Anything but a skill breaks a chain; a skill sets its own link as it resolves.
	if action.kind != CombatAction.Kind.SKILL:
		actor.last_skill = &""
	match action.kind:
		CombatAction.Kind.DEFEND:
			actor.defending = true
			actor.post_motion = 0  # bracing is the opposite of over-committing
			actor.poise = mini(actor.max_poise,
					actor.poise + roundi(actor.max_poise * CombatMath.DEFEND_POISE_RECOVERY))
			await _report(CombatReport.make(CombatReport.Kind.DEFEND, actor,
					"%s takes a guard stance." % actor.display_name))
		CombatAction.Kind.FLEE:
			await _resolve_flee(actor, result)
		CombatAction.Kind.SKILL:
			await _resolve_skill(actor, action)
		CombatAction.Kind.ITEM:
			await _resolve_item(actor, action)
		CombatAction.Kind.FORFEIT:
			actor.take_damage(actor.hp)
			await _report(CombatReport.make(CombatReport.Kind.DEFEAT, actor, action.text))


## Spending an item costs the turn but no cooldown and no post-motion: reaching
## for a bottle is the cheap, safe, always-available answer to a bad round, and
## it is limited by how many you brought rather than by a timer.
func _resolve_item(actor: Combatant, action: CombatAction) -> void:
	var item := action.item
	# Emptied first. An item is spent whether or not it healed for its full
	# value -- a potion drunk at 90% HP is a wasted potion, not a free one.
	if not Inventory.consume(item.id):
		return

	# Items only ever land on your own side, and only on someone still standing.
	var allies := _living(_party if actor.is_player else _enemies)
	var target := action.target
	if target == null or not target.is_alive() or target not in allies:
		target = actor

	var hit := CombatReport.Hit.new(target)
	hit.amount = target.heal(item.heal_amount(target.max_hp))
	# What it did, said: a potion that worked reads as one.
	var said := "%s uses %s." % [actor.display_name, item.label()]
	if hit.amount > 0:
		said = "%s uses %s: +%d HP." % [actor.display_name, item.label(), hit.amount]
	elif item.heal_amount(target.max_hp) > 0:
		said = "%s uses %s, but HP was already full." % [actor.display_name, item.label()]
	var report := CombatReport.make(CombatReport.Kind.ITEM, actor, said)
	report.item = item

	if item.cures_debuffs:
		target.clear_debuffs()
	if item.applies != null:
		target.apply_status(item.applies)
	report.add_hit(hit)
	await _report(report)


func _resolve_flee(actor: Combatant, result: CombatResult) -> void:
	var success := _rng.randf() < CombatMath.flee_chance(actor, _enemies)
	var report := CombatReport.make(CombatReport.Kind.FLEE, actor,
			"%s breaks away!" % actor.display_name if success
			else "%s cannot break away!" % actor.display_name)
	report.success = success
	result.fled = success
	await _report(report)


func _resolve_skill(actor: Combatant, action: CombatAction) -> void:
	var skill := action.skill
	# A charge-up chosen is a turn spent drawing it back ([member Skill.charge]);
	# the turn loop releases it on the next one, as this same call.
	if skill.charge > 0 and actor.charging != skill:
		actor.charging = skill
		actor.charge_target = action.target
		actor.last_skill = &""
		var drawn := CombatReport.make(CombatReport.Kind.CHARGE, actor,
				"%s draws back for %s..." % [actor.display_name, skill.label()])
		drawn.skill = skill
		await _report(drawn)
		return
	var released := actor.charging == skill
	actor.charging = null
	actor.charge_target = null

	var report := CombatReport.make(CombatReport.Kind.SKILL, actor, skill.announcement(actor.display_name))
	report.skill = skill
	# Skill Connect: straight out of a skill it connects from, it lands harder and
	# the earlier skill's recovery is cancelled. A charge released connects from
	# nothing -- the turn spent drawing it back was the break.
	report.connected = not released and skill.connects_after(actor.last_skill)
	if report.connected:
		actor.post_motion = 0
		report.text = "Skill Connect! " + report.text
	actor.last_skill = skill.id

	var targets := _targets_for(actor, skill, action.target)
	report.timed = await _time(actor, skill, targets)
	for target in targets:
		match skill.kind:
			Skill.Kind.STRIKE:
				for hit in _apply_strikes(actor, target, skill, report.timed, report.connected):
					report.add_hit(hit)
			Skill.Kind.HEAL:
				var hit := CombatReport.Hit.new(target)
				hit.amount = target.heal(CombatMath.healing(actor, skill))
				if CombatMath.rolls_status(skill, _rng):
					target.apply_status(skill.applies)
				report.add_hit(hit)
			Skill.Kind.STATUS:
				if CombatMath.rolls_status(skill, _rng):
					target.apply_status(skill.applies)
				report.add_hit(CombatReport.Hit.new(target))

	actor.start_cooldown(skill)
	actor.post_motion = maxi(actor.post_motion, skill.post_motion)
	await _report(report)

	for hit in report.hits:
		if not hit.target.is_alive():
			await _announce_defeat(hit.target)


## Asks for the player's press on [param skill], swung by [param actor] at
## [param targets], if it is a strike the player is part of, and waits for it.
## Returns whether they timed it. A press is asked once an action, however many
## it lands on, and never rolls a die: a fight nobody presses in -- no view
## claimed the window -- is the fight it was before timed hits.
func _time(actor: Combatant, skill: Skill, targets: Array[Combatant]) -> bool:
	if skill.kind != Skill.Kind.STRIKE or targets.is_empty():
		return false
	# A monster's blow is the player's to block only if it is coming at them.
	if not actor.is_player and not targets.any(func(t: Combatant) -> bool: return t.is_player):
		return false
	var window := TimingWindow.new(actor, skill, targets)
	timing_requested.emit(window)
	if not window.claimed:
		return false
	# A view that answered during the signal was answering before this was
	# listening -- [method _decide]'s worked example.
	if not window.answered:
		# The runner's own clock closes it, so a view that goes away mid-press
		# can never park the fight -- unless it is a lesson's, which waits for the
		# press ([member TimingWindow.patient]); [method forfeit] still closes that.
		if not window.patient:
			get_tree().create_timer(window.lead + TimingWindow.REACH).timeout.connect(window.close)
		_ring = window
		await window.closed
		_ring = null
	return window.is_timed()


## Every blow [param skill] lands on [param target] ([member Skill.hits]), each
## rolled on its own, then its status once if any of them landed. A target that
## falls or breaks a bar takes no more of them: what was left is lost, as a bar's
## overflow is. With one hit the dice are asked what they always were.
func _apply_strikes(actor: Combatant, target: Combatant, skill: Skill, timed := false,
		connected := false) -> Array[CombatReport.Hit]:
	var hits: Array[CombatReport.Hit] = []
	var landed := false
	for beat in maxi(1, skill.hits):
		if not target.is_alive() or target.breaking:
			break
		var hit := _apply_strike(actor, target, skill, timed, connected)
		hit.beat = beat
		hits.append(hit)
		landed = landed or not hit.missed
	# A bar just broken starts its phase clean; nothing rides over into it.
	if landed and target.is_alive() and not target.breaking and CombatMath.rolls_status(skill, _rng):
		target.apply_status(skill.applies)
	return hits


func _apply_strike(actor: Combatant, target: Combatant, skill: Skill, timed := false,
		connected := false) -> CombatReport.Hit:
	var hit := CombatReport.Hit.new(target)
	var roll := CombatMath.strike(actor, target, skill, _rng, timed, connected)
	if roll["missed"]:
		hit.missed = true
		return hit
	hit.crit = roll["crit"]
	hit.affinity = roll["affinity"]
	var amount: int = roll["amount"]
	if _duel:
		# A duel is decided at half; nobody goes down in one.
		amount = mini(amount, target.hp - 1)
	hit.amount = -target.take_damage(amount)
	hit.staggered = target.take_stagger(CombatMath.poise_damage(actor, skill, hit.affinity, timed, target))
	_broke_poise = _broke_poise or hit.staggered
	return hit


## Who a skill actually lands on. A chosen target that has since died (or was
## never on the right side) falls back to the first living candidate, so a
## queued command can never fizzle into nothing.
func _targets_for(actor: Combatant, skill: Skill, chosen: Combatant) -> Array[Combatant]:
	var opposition := _living(_enemies if actor.is_player else _party)
	var allies := _living(_party if actor.is_player else _enemies)

	match skill.target:
		Skill.Target.SELF:
			return [actor]
		Skill.Target.ALL_ENEMIES:
			return opposition
		Skill.Target.ALL_ALLIES:
			return allies
		Skill.Target.ONE_ALLY:
			if chosen != null and chosen.is_alive() and chosen in allies:
				return [chosen]
			return [allies[0]] if not allies.is_empty() else [actor]
		_:
			if chosen != null and chosen.is_alive() and chosen in opposition:
				return [chosen]
			return [opposition[0]] if not opposition.is_empty() else [] as Array[Combatant]


func _announce_defeat(fallen: Combatant) -> void:
	await _report(CombatReport.make(CombatReport.Kind.DEFEAT, fallen,
			"%s is defeated." % fallen.display_name))
	if not fallen.is_player and fallen.source != null:
		EventBus.enemy_defeated.emit(fallen.source.id)


## Checks whether the battle is over and fills in [param result] if it is.
func _settle(result: CombatResult) -> bool:
	if result.fled:
		return true
	await _break_bars()
	if _duel:
		var beaten := _yielding()
		if beaten != null:
			if _encounter.betrayal == null:
				return await _yield(beaten, result)
			await _betray(result)
	if _living(_enemies).is_empty():
		result.victory = true
		return true
	if _living(_party).is_empty():
		return true
	return false


## Starts the next phase of everyone whose bar a blow or a tick has just emptied.
## Here, at the end of a step, rather than mid-blow: the blow that broke it has
## been drawn by then, and the phase that follows gets a beat of its own.
func _break_bars() -> void:
	for each in _enemies + _party:
		while each.breaking and each.is_alive():
			await _enter_phase(each)


## [param boss]'s next bar: the old shape's parting shot, if the phase has one,
## then the phase applied, announced, spoken over the fight and, if it opens with
## a swing, that swing -- all out of turn.
func _enter_phase(boss: Combatant) -> void:
	var was := boss.display_name
	var parting := boss.next_phase().parting if boss.next_phase() != null else null
	var spent := 0
	if parting != null and not _living(_party).is_empty():
		await _resolve_skill(boss, CombatAction.use(parting, _party[0]))
		spent = boss.post_motion
	var phase := boss.enter_phase()
	if phase == null:
		return
	boss.post_motion = maxi(boss.post_motion, spent)
	if _living(_party).is_empty():
		return
	var left := boss.bars_left()
	var report := CombatReport.make(CombatReport.Kind.PHASE, boss,
			"%s's HP bar breaks! %s" % [was,
				"The last bar." if left == 1 else "%d bars left." % left])
	report.phase = phase
	await _report(report)
	# Words, not rules: an unpaced fight -- a test, a tool -- has nobody to read
	# them to, and the box would wait on a press that never comes.
	var paced := step_delay > 0.0
	if phase.hold > 0.0:
		# A change that should land: the blow taken and told, then the new shape
		# arriving in its own beat, then what it has to say.
		if paced:
			await get_tree().create_timer(phase.hold * HELD_BREAK).timeout
		if paced and phase.told() != null:
			await DialogueRunner.start(phase.told())
		var change := CombatReport.make(CombatReport.Kind.CHANGE, boss, boss.display_name)
		change.phase = phase
		action_resolved.emit(change)
		if paced:
			await get_tree().create_timer(phase.hold).timeout
		await _pause()
		if paced and phase.said() != null:
			await DialogueRunner.start(phase.said())
	elif paced and phase.interlude() != null:
		await DialogueRunner.start(phase.interlude())
	if phase.opens_with != null and not _living(_party).is_empty():
		await _resolve_skill(boss, CombatAction.use(phase.opens_with, _party[0]))


## The first of either side down to the HP it yields at, or null.
func _yielding() -> Combatant:
	for each in _party + _enemies:
		if each.hp <= _yield_at.get(each, 0):
			return each
	return null


## An honest duel decided: [param beaten] yields, and that is the end of it.
func _yield(beaten: Combatant, result: CombatResult) -> bool:
	_duel = false
	result.duel = true
	result.victory = not beaten.is_player
	result.yielded = beaten.is_player
	var text := "You lower your blade. %s takes the duel." % _enemies[0].display_name if beaten.is_player \
			else "%s lowers their blade and yields." % beaten.display_name
	await _report(CombatReport.make(CombatReport.Kind.YIELD, beaten, text))
	return true


## A duel decided, and the duellist won't have it: their cursor turns orange and
## they turn [member Encounter.betrayal] on you. From here it is a fight to the end.
func _betray(result: CombatResult) -> void:
	_duel = false
	_betrayed = true
	result.duel = true
	result.betrayed = true
	var traitor := _enemies[0]
	var refusal := CombatReport.make(CombatReport.Kind.YIELD, traitor,
			"%s won't yield. Their cursor turns orange!" % traitor.display_name)
	refusal.success = false
	await _report(refusal)
	await _resolve_skill(traitor, CombatAction.use(_encounter.betrayal, _party[0]))


# --- enemy AI --------------------------------------------------------------

## Deliberately shallow: heal when hurt, otherwise roll against
## [member EnemyType.skill_bias] and pick a skill by weight. Enough to make
## fights feel considered without an AI system to maintain.
func _ai_choose(actor: Combatant) -> CombatAction:
	var ready: Array[Skill] = []
	for skill in actor.skills:
		if actor.is_ready(skill):
			ready.append(skill)

	var wounded := _most_wounded(_living(_enemies if actor.is_player else _party))
	for skill in ready:
		if skill.kind == Skill.Kind.HEAL and wounded != null and wounded.hp_ratio() < 0.5:
			return CombatAction.use(skill, wounded)

	# A guard it isn't already wearing is as good a move as a swing.
	var offensive := ready.filter(func(s: Skill) -> bool:
		return s.is_offensive() or (s.kind == Skill.Kind.STATUS and s.target == Skill.Target.SELF
				and s.applies != null and not actor.has_status(s.applies.id)))
	var bias := actor.skill_bias()
	if offensive.is_empty() or _rng.randf() > bias:
		return CombatAction.use(SkillLibrary.basic_attack(), _pick_target(actor))
	return CombatAction.use(_weighted_pick(offensive), _pick_target(actor))


## Finishes off a nearly-dead target, otherwise picks at random -- an AI that
## always focuses the weakest is both predictable and miserable to play against.
func _pick_target(actor: Combatant) -> Combatant:
	var candidates := _living(_party if not actor.is_player else _enemies)
	if candidates.is_empty():
		return null
	var wounded := _most_wounded(candidates)
	if wounded != null and wounded.hp_ratio() < 0.3:
		return wounded
	return candidates[_rng.randi() % candidates.size()]


func _weighted_pick(skills: Array) -> Skill:
	var total := 0.0
	for skill in skills:
		total += maxf(0.01, skill.ai_weight)
	var roll := _rng.randf() * total
	for skill in skills:
		roll -= maxf(0.01, skill.ai_weight)
		if roll <= 0.0:
			return skill
	return skills[skills.size() - 1]


func _most_wounded(candidates: Array[Combatant]) -> Combatant:
	var worst: Combatant = null
	for candidate in candidates:
		if worst == null or candidate.hp_ratio() < worst.hp_ratio():
			worst = candidate
	return worst


# --- finishing up ----------------------------------------------------------

func _end(result: CombatResult) -> void:
	var player := _party[0]
	# HP first, then XP: a level-up heals to full and that must be the last word.
	player.write_back()

	result.duel = result.duel or (_encounter.first_strike and not _betrayed)
	# A duel pays nothing; a duellist who turned on you is fair game.
	if result.victory and not _encounter.practice and not (result.duel and not result.betrayed):
		for enemy in _enemies:
			result.xp += roundi(enemy.xp_reward * CombatMath.xp_share(player.level, enemy.level))
			result.col += enemy.col_reward
			if not enemy.loot.is_empty() and _loot_rng.randf() < enemy.loot_chance:
				result.loot.append(enemy.loot[_loot_rng.randi() % enemy.loot.size()])
		# A floor boss's trophy is never left to the dice.
		if _encounter.trophy != &"":
			result.loot.append(_encounter.trophy)
		if result.xp > 0:
			GameState.grant_xp(result.xp)
		if result.col > 0:
			EventBus.col_granted.emit(result.col)
		# A monster on the map spills its drops on the ground for the player to pick
		# up ([LootDrop]), and whoever started the fight puts them down. Everything
		# else goes straight into the bag.
		result.dropped = _encounter.loot_on_ground and not result.loot.is_empty()
		if not result.dropped:
			for item_id in result.loot:
				EventBus.item_granted.emit(item_id, 1)

	_actor = null
	_awaiting = false
	_pending = null
	_duel = false
	_betrayed = false
	_yield_at.clear()
	_running = false
	GameState.pop_input_lock()
	combat_finished.emit(result)
	if result.fled:
		EventBus.combat_fled.emit()
	EventBus.combat_ended.emit(result.victory)


# --- plumbing --------------------------------------------------------------

func _report(report: CombatReport) -> void:
	action_resolved.emit(report)
	await _pause(report.beats() - 1)


## The beat between steps, and [param extra_beats] of [method hit_beat] more for
## the blows of a multi-hit skill to land. Yields a frame even at zero delay so the
## loop stays a coroutine and a view always gets a chance to draw.
func _pause(extra_beats := 0) -> void:
	if step_delay > 0.0:
		await get_tree().create_timer(step_delay + maxi(0, extra_beats) * hit_beat()).timeout
	else:
		await get_tree().process_frame


## Seconds between the blows of a multi-hit skill ([member Skill.hits]), for the
## view that lands them one after another: a share of [member step_delay].
func hit_beat() -> float:
	return step_delay * HIT_BEAT_SHARE


func _living(group: Array[Combatant]) -> Array[Combatant]:
	return group.filter(func(c: Combatant) -> bool: return c.is_alive())
