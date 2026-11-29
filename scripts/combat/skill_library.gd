class_name SkillLibrary
## The player's sword skills, and the plain attack everyone shares.
##
## Listed explicitly rather than scanned from the directory: res:// listing is
## unreliable in exported builds, same reason [constant FloorRegistry.AUTHORED]
## is a dictionary. Adding a skill is a .tres plus one line here.
##
## Which skills the player knows is a pure function of three things: the style of
## the weapon in hand, that style's mastery, and their level (for the general
## skills, [constant Skill.Style.NONE]). [GameState] holds all three and asks
## [method known]; nothing here is saved.

const BASIC_ATTACK := "res://resources/skills/strike.tres"

const PLAYER_SKILLS: PackedStringArray = [
	# Any hand: unlocked by level.
	"res://resources/skills/second_wind.tres",
	"res://resources/skills/flash_hit.tres",
	# One-Handed Sword.
	"res://resources/skills/slant.tres",
	"res://resources/skills/horizontal_arc.tres",
	"res://resources/skills/sonic_leap.tres",
	"res://resources/skills/vorpal_strike.tres",
	"res://resources/skills/vertical_square.tres",
	"res://resources/skills/rage_spike.tres",
	"res://resources/skills/howling_octave.tres",
	"res://resources/skills/nova_ascension.tres",
	# Rapier.
	"res://resources/skills/linear.tres",
	"res://resources/skills/parallel_sting.tres",
	"res://resources/skills/shooting_star.tres",
	"res://resources/skills/triangular.tres",
	"res://resources/skills/flashing_penetrator.tres",
	"res://resources/skills/star_splash.tres",
	"res://resources/skills/pinpoint_lance.tres",
	"res://resources/skills/mothers_rosario.tres",
	# Curved Blade.
	"res://resources/skills/reaver.tres",
	"res://resources/skills/tsumujiguruma.tres",
	"res://resources/skills/fell_crescent.tres",
	"res://resources/skills/ukifune.tres",
	"res://resources/skills/gengetsu.tres",
	"res://resources/skills/hiougi.tres",
	"res://resources/skills/tsujikaze.tres",
	"res://resources/skills/zekkuu.tres",
	# Mace.
	"res://resources/skills/power_strike.tres",
	"res://resources/skills/quake_breaker.tres",
	"res://resources/skills/mighty_strike.tres",
	"res://resources/skills/bastion_break.tres",
	"res://resources/skills/smash_rise.tres",
	"res://resources/skills/grand_slam.tres",
	"res://resources/skills/hammerfall.tres",
	"res://resources/skills/titans_wrath.tres",
]

## The weapon styles that have skills, in the order a screen lists them.
const STYLES: Array[Skill.Style] = [Skill.Style.ONE_HANDED, Skill.Style.RAPIER,
		Skill.Style.CURVED, Skill.Style.MACE]

static var _basic: Skill = null
static var _all: Array[Skill] = []


## The swing available to everyone, every turn, forever. Enemies with no skills
## of their own fight entirely with this.
static func basic_attack() -> Skill:
	if _basic == null:
		_basic = load(BASIC_ATTACK)
	return _basic


## Every player skill: the general ones by level, then each style's by mastery.
static func all() -> Array[Skill]:
	if _all.is_empty():
		for path in PLAYER_SKILLS:
			var skill: Skill = load(path)
			if skill == null:
				push_error("SkillLibrary: missing skill at %s" % path)
				continue
			_all.append(skill)
		_all.sort_custom(func(a: Skill, b: Skill) -> bool:
			if a.style != b.style:
				return a.style < b.style
			if a.style == Skill.Style.NONE:
				return a.unlock_level < b.unlock_level
			return a.unlock_mastery < b.unlock_mastery)
	return _all


## Every skill of [param style], in the order they unlock. NONE is the general ones.
static func of_style(style: Skill.Style) -> Array[Skill]:
	return all().filter(func(s: Skill) -> bool: return s.style == style)


## What a player of [param level] knows holding a [param style] weapon with
## [param mastery] of it: that style's skills up to their mastery, then the
## general ones up to their level -- the style's first, since they are the reason
## the weapon is in hand. Excludes the plain attack, which is not a choice (see
## [method Combatant.usable_skills]).
static func known(style: Skill.Style, mastery: int, level: int) -> Array[Skill]:
	var skills: Array[Skill] = []
	if style != Skill.Style.NONE:
		for skill in of_style(style):
			if skill.unlock_mastery <= mastery:
				skills.append(skill)
	for skill in of_style(Skill.Style.NONE):
		if skill.unlock_level <= level:
			skills.append(skill)
	return skills


## The next skill [param style] teaches past [param mastery], or null once it has
## taught everything.
static func next_of(style: Skill.Style, mastery: int) -> Skill:
	if style == Skill.Style.NONE:
		return null
	for skill in of_style(style):
		if skill.unlock_mastery > mastery:
			return skill
	return null


## The skills of [param style] whose threshold lies past [param before] and no
## further than [param after]: what was just learned.
static func learned_between(style: Skill.Style, before: int, after: int) -> Array[Skill]:
	if style == Skill.Style.NONE:
		return [] as Array[Skill]
	return of_style(style).filter(func(s: Skill) -> bool:
		return s.unlock_mastery > before and s.unlock_mastery <= after)


static func get_skill(id: StringName) -> Skill:
	if basic_attack().id == id:
		return basic_attack()
	for skill in all():
		if skill.id == id:
			return skill
	return null
