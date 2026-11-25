class_name QuestLibrary
## Every [Quest] in the game, by id.
##
## The bridge between the quest ids that float around content -- a
## [DialogueEffect]'s START_QUEST, a reward that chains into the next job -- and
## the resources they name. Nothing outside this file should build a path to a
## .tres; ask here, and a renamed file breaks in one place.
##
## Listed explicitly rather than scanned from the directory, for the same reason
## [ItemLibrary], [SkillLibrary] and [constant FloorRegistry.AUTHORED] are:
## [code]res://[/code] directory listing is unreliable in exported builds.
##
## Adding a quest is a .tres in [code]resources/quests/[/code], an entry in
## [constant QUESTS], and a dialogue branch that offers it. The quest test fails
## if an objective in one names an enemy, item or conversation that isn't there.
##
## A settled floor's jobs are the exception: they are named, not stored --
## [code]local_<floor>_<kind>[/code] -- and built by [LocalQuests] from the floor
## they belong to. So is a floor event's escort job ([code]event_<floor>_escort[/code],
## [FloorEvents]). Neither is in [method all], which is the shipped content.

const QUEST_PATH := "res://resources/quests/%s.tres"

const QUESTS: PackedStringArray = [
	# The main line: the climb, milestone to milestone
	"main_ashlow",
	"main_lanternfall",
	"main_brackwater",
	"main_meridian",
	"main_tarnwick",
	"main_slagford",
	"main_halcyon",
	"main_vigil",
	"main_summit",
	# Floor 1, Town of Beginnings
	"argo_first_errand",
	"nezha_first_blade",
	"argo_illfang",
	# Floor 10, Ashlow
	"ashlow_wolves",
	"ashlow_warden",
	# Floor 25, Lanternfall
	"lanternfall_tags",
	"lanternfall_breach",
	# Floor 40, Brackwater
	"brackwater_letter",
	"brackwater_mire",
	# Floor 50, Meridian
	"meridian_sluice",
	"meridian_caravan",
	# Floor 60, Tarnwick
	"tarnwick_rope",
	"tarnwick_hearth",
	# Floor 74, Slagford
	"slagford_raid",
	"slagford_temper",
	# Floor 80, Halcyon
	"halcyon_bridge",
	"halcyon_rookery",
	# Floor 90, the Vigil
	"vigil_garnet_guard",
	"vigil_regent",
]

## The climb, milestone to milestone, in order. Nobody hands these out: [QuestLog]
## starts the first once Illfang falls, and each the moment the one before it is
## done ([method QuestLog.resume_main_line]) -- a player already past a milestone
## runs straight through it. Each one's prerequisite is the last one done.
const MAIN_LINE: Array[StringName] = [
	&"main_ashlow", &"main_lanternfall", &"main_brackwater", &"main_meridian",
	&"main_tarnwick", &"main_slagford", &"main_halcyon", &"main_vigil", &"main_summit",
]

static var _cache: Dictionary[StringName, Quest] = {}
static var _all: Array[Quest] = []


## The quest [param id] names, or null (with an error) if there is no such thing.
## A null return is always a content bug -- a START_QUEST effect pointing at a
## quest that never got a resource -- so it is loud rather than silent.
static func get_quest(id: StringName) -> Quest:
	if id == &"":
		return null
	if _cache.has(id):
		return _cache[id]
	if String(id).begins_with("local_"):
		# Built afresh, not cached: the same id names a different job in another save.
		var local := LocalQuests.build(id)
		if local == null:
			push_error("QuestLibrary: no such local quest '%s'" % id)
		return local
	if String(id).begins_with("event_"):
		# A floor event's job ([FloorEvents]): named, not stored, like a local one.
		var event := FloorEvents.build(id)
		if event == null:
			push_error("QuestLibrary: no such event quest '%s'" % id)
		return event
	var path := QUEST_PATH % id
	if not ResourceLoader.exists(path):
		push_error("QuestLibrary: no such quest '%s'" % id)
		return null
	var quest: Quest = load(path)
	if quest == null:
		push_error("QuestLibrary: '%s' failed to load" % id)
		return null
	_cache[id] = quest
	return quest


static func exists(id: StringName) -> bool:
	if String(id).begins_with("local_"):
		return LocalQuests.owns(id)
	if String(id).begins_with("event_"):
		return FloorEvents.owns(id)
	return id != &"" and ResourceLoader.exists(QUEST_PATH % id)


## Every quest, in the order [constant QUESTS] lists them.
static func all() -> Array[Quest]:
	if _all.is_empty():
		for id in QUESTS:
			var quest := get_quest(StringName(id))
			if quest != null:
				_all.append(quest)
	return _all
