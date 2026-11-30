class_name Ambience
extends Node2D
## What drifts in a band's air when no storm is blowing ([Weather] is the storm):
## leaves over the meadows and the woods, dust in the caves, the desert and the
## palace, fireflies over the swamp, snow on the ice, embers over the ash, petals
## on the sky's lawns. A few at a time -- a mood, not a weather. A view only, put up
## by [GameMap] on any map with a band and nothing else in its air; it follows
## whichever camera is current, as [Weather] does, and sits under the [Darkness],
## so a labyrinth's dark hides it with everything else.

const Z := 9
## How far past the view it reaches, so a moving camera never outruns it.
const MARGIN := 48.0

## Band -> how its air moves. [code]drift[/code] is the way things travel,
## [code]speed[/code] how fast (min, max), [code]gravity[/code] what pulls on them.
const LOOKS := {
	# Pink petals over the meadow: a green leaf is lost against green grass.
	&"meadow": {"kind": ParticleFx.Kind.PETAL, "amount": 6, "life": 9.0, "drift": Vector2(1, 0.35),
			"speed": Vector2(6, 14), "gravity": Vector2(0, 5)},
	# The same leaf turned: autumn in the dark wood, gold in the ruins.
	&"forest": {"kind": ParticleFx.Kind.PETAL, "amount": 12, "life": 9.0, "drift": Vector2(1, 0.4),
			"speed": Vector2(5, 12), "gravity": Vector2(0, 5), "colour": Color(1.0, 0.72, 0.42)},
	&"cave": {"kind": ParticleFx.Kind.DUST, "amount": 16, "life": 8.0, "drift": Vector2(0.3, 1),
			"speed": Vector2(1, 4), "gravity": Vector2(0, 1), "colour": Color(0.8, 0.8, 0.88, 0.7)},
	&"ruins": {"kind": ParticleFx.Kind.PETAL, "amount": 8, "life": 9.0, "drift": Vector2(1, 0.35),
			"speed": Vector2(5, 12), "gravity": Vector2(0, 5), "colour": Color(1.0, 0.88, 0.5)},
	&"swamp": {"kind": ParticleFx.Kind.FIREFLY, "amount": 16, "life": 4.0, "drift": Vector2(0, -1),
			"speed": Vector2(2, 6), "gravity": Vector2.ZERO, "spread": 180.0},
	&"desert": {"kind": ParticleFx.Kind.DUST, "amount": 26, "life": 6.0, "drift": Vector2(1, 0.1),
			"speed": Vector2(14, 26), "gravity": Vector2.ZERO},
	&"ice": {"kind": ParticleFx.Kind.SNOW, "amount": 44, "life": 10.0, "drift": Vector2(0.25, 1),
			"speed": Vector2(6, 12), "gravity": Vector2(0, 2)},
	&"volcanic": {"kind": ParticleFx.Kind.EMBER, "amount": 20, "life": 5.0, "drift": Vector2(0.2, -1),
			"speed": Vector2(6, 14), "gravity": Vector2(0, -3)},
	&"sky": {"kind": ParticleFx.Kind.PETAL, "amount": 9, "life": 9.0, "drift": Vector2(1, 0.25),
			"speed": Vector2(8, 16), "gravity": Vector2(0, 3)},
	&"castle": {"kind": ParticleFx.Kind.DUST, "amount": 12, "life": 8.0, "drift": Vector2(0.2, 1),
			"speed": Vector2(1, 4), "gravity": Vector2(0, 1), "colour": Color(1.0, 0.85, 0.78, 0.65)},
}

var band: StringName = &""
var _air: CPUParticles2D = null


## Builds the band's air, or nothing for a band with none. Needs no tree.
func setup(biome_id: StringName) -> bool:
	if not LOOKS.has(biome_id):
		return false
	band = biome_id
	name = "Ambience"
	z_index = Z
	var look: Dictionary = LOOKS[biome_id]
	_air = ParticleFx.make(look["kind"])
	_air.name = "Air"
	_air.amount = look["amount"]
	_air.lifetime = look["life"]
	_air.preprocess = look["life"]
	_air.direction = look["drift"]
	_air.spread = look.get("spread", 12.0)
	_air.gravity = look["gravity"]
	_air.initial_velocity_min = look["speed"].x
	_air.initial_velocity_max = look["speed"].y
	if look.has("colour"):
		_air.color = look["colour"]
	# What drifted stays where it is in the world as the view moves on.
	_air.local_coords = false
	_air.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	add_child(_air)
	return true


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_2d()
	if camera == null or _air == null:
		return
	var view := get_viewport_rect().size / camera.zoom
	_air.position = to_local(camera.get_screen_center_position())
	_air.emission_rect_extents = view / 2.0 + Vector2(MARGIN, MARGIN)
