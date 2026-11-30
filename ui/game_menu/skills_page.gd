extends MenuPage
## Skills: every sword skill there is to learn, by weapon style -- what each does,
## what it costs, and how far off the ones not learned yet are.
##
## Purely a view: it reads [SkillLibrary] and [GameState] (mastery, level, the
## style in hand) and decides nothing. A skill is shown as learned by the same
## test [method SkillLibrary.known] makes -- its style's mastery, or the level for
## a general one -- asked of every style, not only the one in hand, so a player
## can see what a mace would give them before picking one up.
##
## Three columns: the styles, each with its mastery; the selected style's skills
## in the order they unlock; and the skill under the cursor, in full. The cursor
## is in one of the first two at a time, and up and down move it there: it opens
## on the styles, at the one in hand, with that style's skills listed beside it;
## right (or confirm) steps into the skills, left (or Esc) back out. Clicking a
## style or moving the mouse over a skill puts the cursor there.

## The general skills' column: anything in hand, unlocked by level.
const GENERAL := Skill.Style.NONE
## The column order: every style with skills, then the general ones.
const COLUMNS: Array[Skill.Style] = [Skill.Style.ONE_HANDED, Skill.Style.RAPIER,
		Skill.Style.CURVED, Skill.Style.MACE, Skill.Style.NONE]
const TARGETS := {
	Skill.Target.ONE_ENEMY: "one foe",
	Skill.Target.ALL_ENEMIES: "every foe",
	Skill.Target.SELF: "yourself",
	Skill.Target.ONE_ALLY: "an ally",
	Skill.Target.ALL_ALLIES: "your side",
}
## A skill icon is the pack's 24 px drawn halved in a row, whole in the detail.
const ROW_ICON := Vector2(12, 12)
const DETAIL_ICON := Vector2(24, 24)

var _style_index := 0
var _skill_index := 0
var _skills: Array[Skill] = []
## Whether the cursor is in the skills, not the styles.
var _in_skills := false

var _style_rows: Array[Control] = []
var _style_names: Array[Label] = []
var _style_bars: Array[ProgressBar] = []
var _style_amounts: Array[Label] = []
var _style_hands: Array[Label] = []

var _list_title: Label
var _list: VBoxContainer
## As many rows as the longest style has skills, built once and shown or hidden:
## a row rebuilt under a resting pointer counts as hovered again, and would snatch
## the cursor every time the style changed.
var _rows: Array[HBoxContainer] = []

var _icon: TextureRect
var _name: Label
var _tags: Label
var _description: Label
var _numbers: GridContainer
var _state: Label


func title() -> String:
	return "Skills"


func _init() -> void:
	var row := box(false, 8, self)
	row.set_anchors_preset(Control.PRESET_FULL_RECT)

	# The styles, each with how far it is trained.
	var left := panel(&"InsetPanel", row)
	left.custom_minimum_size = Vector2(150, 0)
	var styles := box(true, 6, left)
	for i in COLUMNS.size():
		var entry := box(true, 1, styles)
		entry.mouse_filter = Control.MOUSE_FILTER_STOP
		entry.gui_input.connect(_on_style_input.bind(i))
		var heading := box(false, 2, entry)
		var cursor := icon_rect(MenuList.pointer(), Vector2(13, 15), heading)
		cursor.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		var name_label := label(_style_title(COLUMNS[i]), &"", heading)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var hand := label("in hand", &"HintLabel", heading)
		hand.visible = false
		_style_hands.append(hand)
		var line := box(false, 6, entry)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 6)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(bar)
		UiPalette.paint_bar(bar, UiPalette.XP)
		var amount := label("", &"HintLabel", line)
		amount.custom_minimum_size = Vector2(56, 0)
		amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		if COLUMNS[i] == GENERAL:
			amount.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_style_rows.append(entry)
		_style_names.append(name_label)
		_style_bars.append(bar)
		_style_amounts.append(amount)
	spacer(styles)

	# The selected style's skills, in the order they unlock.
	var middle := panel(&"InsetPanel", row)
	# Wide enough for the longest title, which never widens it: a column that grew
	# with its title would shift the detail sideways at every change of style.
	middle.custom_minimum_size = Vector2(196, 0)
	var column := box(true, 4, middle)
	_list_title = label("", &"HintLabel", column)
	_list_title.clip_text = true
	_list = box(true, 2, column) as VBoxContainer
	_build_rows()
	spacer(column)
	# Whether the skill under the cursor is learned: the list has the room for it.
	_state = label("", &"", column)
	_state.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	# The skill under the cursor.
	var right := panel(&"InsetPanel", row)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var detail := box(true, 4, right)
	var heading := box(false, 6, detail)
	_icon = icon_rect(null, DETAIL_ICON, heading)
	var named := box(true, 0, heading)
	named.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name = label("", &"HeaderLabel", named)
	_tags = label("", &"HintLabel", named)
	_tags.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_description = label("", &"", detail)
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_numbers = GridContainer.new()
	_numbers.columns = 2
	_numbers.add_theme_constant_override(&"h_separation", 10)
	_numbers.add_theme_constant_override(&"v_separation", 0)
	_numbers.mouse_filter = Control.MOUSE_FILTER_IGNORE
	detail.add_child(_numbers)


func shown() -> void:
	var in_hand := COLUMNS.find(GameState.weapon_style())
	_style_index = in_hand if in_hand >= 0 else COLUMNS.find(GENERAL)
	_skill_index = 0
	_in_skills = false
	_refresh()
	hints_changed.emit()


func handle(event: InputEvent) -> bool:
	if is_up(event) or is_down(event):
		var by := -1 if is_up(event) else 1
		if _in_skills:
			_select_skill(_skill_index + by)
		else:
			_select_style(clampi(_style_index + by, 0, COLUMNS.size() - 1))
	elif is_right(event) or (is_confirm(event) and not _in_skills):
		_enter_skills(true)
	elif is_left(event):
		_enter_skills(false)
	else:
		return false
	return true


## Esc steps out of the skills before it closes the menu.
func back() -> bool:
	if not _in_skills:
		return false
	_enter_skills(false, false)
	return true


func hints() -> Array:
	if _in_skills:
		return [[["Up", "Down"], "skill"], [["Left"], "styles"]]
	return [[["Up", "Down"], "style"], [["Right"], "skills"]]


# --- for tests and tools ---------------------------------------------------

## The style whose skills are listed.
func style() -> Skill.Style:
	return COLUMNS[_style_index]


## The skill under the cursor.
func selected() -> Skill:
	return _skills[_skill_index] if _skill_index < _skills.size() else null


## Whether the cursor is in the skills column rather than the styles.
func in_skills() -> bool:
	return _in_skills


## Puts the cursor on [param style_of]'s [param skill_index]th skill, quietly.
func select(style_of: Skill.Style, skill_index := 0) -> void:
	_style_index = maxi(0, COLUMNS.find(style_of))
	_skill_index = 0
	_refresh()
	_enter_skills(true, false)
	_select_skill(skill_index, false)


## Draws [param skill]'s detail whatever the cursor is on, for tests -- measure it
## with [method fits] once it has been laid out.
func show_skill(skill: Skill) -> void:
	_draw_detail(skill)


## Whether the page is no bigger than the window either way, every column whole.
func fits() -> bool:
	var row := get_child(0) as Control
	var needs := row.get_combined_minimum_size()
	return needs.x <= size.x and needs.y <= size.y


# --- moving ----------------------------------------------------------------

func _select_style(index: int) -> void:
	if index == _style_index:
		return
	Audio.play(&"move")
	_style_index = index
	_skill_index = 0
	_refresh()


func _select_skill(index: int, sound := true) -> void:
	if _skills.is_empty():
		return
	index = clampi(index, 0, _skills.size() - 1)
	if index == _skill_index:
		return
	if sound:
		Audio.play(&"move")
	_skill_index = index
	_paint_rows()
	_draw_detail(selected())


## Moves the cursor into the skills ([param into]) or back out to the styles.
func _enter_skills(into: bool, sound := true) -> void:
	if into == _in_skills or (into and _skills.is_empty()):
		return
	if sound:
		Audio.play(&"move")
	_in_skills = into
	_paint_styles()
	_paint_rows()
	hints_changed.emit()


# --- drawing ---------------------------------------------------------------

func _refresh() -> void:
	_paint_styles()
	var listed := style()
	_skills = SkillLibrary.of_style(listed)
	_skill_index = clampi(_skill_index, 0, maxi(0, _skills.size() - 1))
	_list_title.text = "Any weapon, by level" if listed == GENERAL \
			else "%s, by mastery" % Skill.style_name(listed)
	_paint_rows()
	_draw_detail(selected())


func _paint_styles() -> void:
	var in_hand := GameState.weapon_style()
	for i in COLUMNS.size():
		var of := COLUMNS[i]
		var on := i == _style_index
		var cursor := _style_rows[i].get_child(0).get_child(0) as CanvasItem
		cursor.modulate.a = 1.0 if on and not _in_skills else 0.0
		var color := UiPalette.HEADER if on else UiPalette.TEXT
		_style_names[i].add_theme_color_override(&"font_color", color)
		_style_hands[i].visible = of == in_hand and of != GENERAL
		if of == GENERAL:
			_style_bars[i].visible = false
			_style_amounts[i].text = "Level %d" % GameState.level
			continue
		var trained := GameState.mastery(of)
		_style_bars[i].max_value = FloorTuning.MASTERY_MAX
		_style_bars[i].value = trained
		_style_amounts[i].text = "%d / %d" % [trained, FloorTuning.MASTERY_MAX]


func _build_rows() -> void:
	var most := 0
	for of in COLUMNS:
		most = maxi(most, SkillLibrary.of_style(of).size())
	for i in most:
		var row := box(false, 3, _list) as HBoxContainer
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		row.gui_input.connect(_on_row_input.bind(i))
		var cursor := icon_rect(MenuList.pointer(), Vector2(13, 15), row)
		cursor.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		var icon := icon_rect(null, ROW_ICON, row)
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var name_label := label("", &"", row)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.clip_text = true
		var at := label("", &"HintLabel", row)
		at.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_rows.append(row)


func _paint_rows() -> void:
	for i in _rows.size():
		var row := _rows[i]
		row.visible = i < _skills.size()
		if not row.visible:
			continue
		var skill := _skills[i]
		var learned := is_learned(skill)
		(row.get_child(0) as CanvasItem).modulate.a = 1.0 if i == _skill_index and _in_skills else 0.0
		(row.get_child(1) as TextureRect).texture = skill.icon if learned else skill.icon_disabled
		var name_label := row.get_child(2) as Label
		name_label.text = skill.label()
		name_label.add_theme_color_override(&"font_color",
				(UiPalette.HEADER if i == _skill_index else UiPalette.TEXT) if learned else UiPalette.LOCKED)
		(row.get_child(3) as Label).text = _threshold(skill)


func _draw_detail(skill: Skill) -> void:
	for child in _numbers.get_children():
		_numbers.remove_child(child)
		child.queue_free()
	if skill == null:
		_icon.texture = null
		_name.text = ""
		_tags.text = ""
		_description.text = ""
		_state.text = ""
		return
	var learned := is_learned(skill)
	_icon.texture = skill.icon if learned else skill.icon_disabled
	_name.text = skill.label()
	_name.add_theme_color_override(&"font_color", UiPalette.HEADER if learned else UiPalette.LOCKED)
	_tags.text = tag_line(skill)
	_description.text = skill.description
	for pair in numbers(skill):
		var what := label(pair[0], &"HintLabel", _numbers)
		what.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		var value := label(pair[1], &"", _numbers)
		value.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_state.text = state_line(skill)
	_state.add_theme_color_override(&"font_color", UiPalette.DONE if learned else UiPalette.DIM)


# --- what a skill says ------------------------------------------------------

## Whether the player has learned [param skill] -- reached its mastery or level,
## whatever is in their hand now.
static func is_learned(skill: Skill) -> bool:
	if skill.style == GENERAL:
		return GameState.level >= skill.unlock_level
	return GameState.mastery(skill.style) >= skill.unlock_mastery


## "Rapier, Pierce, one foe" -- what it is swung with, made of and aimed at.
static func tag_line(skill: Skill) -> String:
	var tags := PackedStringArray()
	tags.append("Any weapon" if skill.style == GENERAL else Skill.style_name(skill.style))
	if skill.kind == Skill.Kind.STRIKE:
		tags.append(Skill.damage_name(skill.damage) if skill.damage != Skill.Damage.NONE
				else "the weapon's damage")
	tags.append(TARGETS.get(skill.target, ""))
	return ", ".join(tags)


## The skill's numbers as [label, value] pairs, only the ones that say something.
static func numbers(skill: Skill) -> Array:
	var said: Array = []
	match skill.kind:
		Skill.Kind.STRIKE:
			# A percentage of attack: 100 is a plain swing.
			said.append(["Power", "%d%% x %d hits" % [skill.power, skill.hits] if skill.hits > 1
					else "%d%%" % skill.power])
			said.append(["Accuracy", "%d%%" % skill.accuracy])
			said.append(["Critical", "%d%%" % skill.crit_chance])
			said.append(["Poise", "%d%s" % [skill.stagger, " a hit" if skill.hits > 1 else ""]])
		Skill.Kind.HEAL:
			said.append(["Heals", "%d%% of attack" % skill.power])
	said.append(["Cooldown", _turns(skill.cooldown) if skill.cooldown > 0 else "none"])
	if skill.post_motion > 0:
		said.append(["Post-motion", _turns(skill.post_motion)])
	if skill.charge > 0:
		said.append(["Charge", "%s to draw back" % _turns(skill.charge)])
	if not skill.connects_from.is_empty():
		var names := PackedStringArray()
		for id in skill.connects_from:
			var from := SkillLibrary.get_skill(id)
			names.append(from.label() if from != null else String(id))
		said.append(["Connects from", ", ".join(names)])
	if skill.applies != null:
		var chance := "" if skill.apply_chance >= 100 else " (%d%%)" % skill.apply_chance
		said.append(["Inflicts" if skill.applies.is_debuff and skill.is_offensive() else "Grants",
				status_line(skill.applies) + chance])
	return said


## "Bleed: 4% of max HP a turn, 3 turns" -- what a status does, in a line.
static func status_line(status: StatusEffect) -> String:
	var what := ""
	match status.kind:
		StatusEffect.Kind.DAMAGE_OVER_TIME:
			what = "%d%% of max HP lost a turn" % absi(status.magnitude)
		StatusEffect.Kind.HEAL_OVER_TIME:
			what = "%d%% of max HP back a turn" % absi(status.magnitude)
		StatusEffect.Kind.ATTACK_MOD:
			what = "attack %+d%%" % status.magnitude
		StatusEffect.Kind.DEFENSE_MOD:
			what = "defence %+d%%" % status.magnitude
		StatusEffect.Kind.SPEED_MOD:
			what = "speed %+d%%" % status.magnitude
		StatusEffect.Kind.STUN:
			what = "loses a turn"
		StatusEffect.Kind.DAMAGE_TAKEN_MOD:
			what = "damage taken %+d%%" % status.magnitude
		StatusEffect.Kind.POISE_TAKEN_MOD:
			what = "poise taken %+d%%" % status.magnitude
	if status.kind == StatusEffect.Kind.STUN:
		return "%s: %s" % [status.label(), what]
	return "%s: %s, %s" % [status.label(), what, _turns(status.duration)]


## Whether it is learned, and if not how far off it is.
static func state_line(skill: Skill) -> String:
	if skill.style == GENERAL:
		if is_learned(skill):
			return "Learned. Usable with any weapon, or none."
		return "Learned at level %d -- %d to go." % [skill.unlock_level, skill.unlock_level - GameState.level]
	var trained := GameState.mastery(skill.style)
	if is_learned(skill):
		if GameState.weapon_style() == skill.style:
			return "Learned, and in hand."
		return "Learned. Wear a %s to use it." % Skill.style_name(skill.style).to_lower()
	return "Learned at %s mastery %d -- %d to go." % [Skill.style_name(skill.style),
			skill.unlock_mastery, skill.unlock_mastery - trained]


static func _style_title(of: Skill.Style) -> String:
	return "Any weapon" if of == GENERAL else Skill.style_name(of)


## What the list writes beside a skill: where it unlocks.
static func _threshold(skill: Skill) -> String:
	if skill.style == GENERAL:
		return "Lv %d" % skill.unlock_level
	return str(skill.unlock_mastery)


static func _turns(count: int) -> String:
	return "1 turn" if count == 1 else "%d turns" % count


# --- the mouse ---------------------------------------------------------------

## Clicking a style lists it, the cursor in the styles.
func _on_style_input(event: InputEvent, index: int) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		_enter_skills(false, false)
		_select_style(index)


## The pointer moving over a skill (or clicking it) puts the cursor on it. Motion,
## not [signal Control.mouse_entered]: a row shown under a resting pointer is
## entered without the mouse having moved at all.
func _on_row_input(event: InputEvent, index: int) -> void:
	var click := event as InputEventMouseButton
	var moved := event is InputEventMouseMotion \
			or (click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT)
	if not moved or index >= _skills.size():
		return
	var was := [_in_skills, _skill_index]
	_enter_skills(true, false)
	_select_skill(index, false)
	if was != [_in_skills, _skill_index]:
		Audio.play(&"move")
