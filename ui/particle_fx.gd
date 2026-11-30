class_name ParticleFx
extends RefCounted
## The pack's particle sheets ([code]FX/Particle/[/code]) as bursts and steady
## emitters: sparks off a blow, chips off a cracked wall, embers off a fire, a
## glitter where a chest opens or a waystone wakes. A view only, like
## [ScreenShake]: nothing reads what it puts up. A burst frees itself once its
## last particle is gone; a steady one lives as long as what it was put on.
##
## Every sheet is a strip of frames played over a particle's life (a flame burning
## down to an ember, a spark twinkling out) -- or, for the rock chips, one of five
## drawings picked at random and held. Drawn at whole texels with nearest filtering,
## like everything else on the map.

enum Kind { SPARK, GLINT, EMBER, ROCK, LEAF, PETAL, SNOW, DUST, FIREFLY }

const ROOT := "res://assets/ninja_adventure/FX/Particle/"
## Kind -> [sheet, frames, whether the frames play (or one is picked and held), tint].
const SHEETS := {
	Kind.SPARK: ["Spark.png", 7, true, Color.WHITE],
	Kind.GLINT: ["Spark.png", 7, true, Color(1.0, 0.86, 0.4)],
	# A spark burning orange: the pack's fire strip is whole flames, too big for a mote.
	Kind.EMBER: ["Spark.png", 7, true, Color(1.0, 0.55, 0.2)],
	Kind.ROCK: ["Rock.png", 5, false, Color.WHITE],
	Kind.LEAF: ["Leaf.png", 6, true, Color.WHITE],
	Kind.PETAL: ["LeafPink.png", 6, true, Color.WHITE],
	# A shade of blue, or it vanishes against the snow it falls on.
	Kind.SNOW: ["Snow.png", 7, false, Color(0.76, 0.84, 1.0)],
	Kind.DUST: ["Snow.png", 7, false, Color(1.0, 0.95, 0.82, 0.85)],
	Kind.FIREFLY: ["Spark.png", 7, true, Color(0.75, 1.0, 0.3)],
}


## [param amount] of [param kind] thrown out from [param at] (in [param parent]'s
## space), the way a blow, a break or a glitter throws them. [param power] scales
## how far they fly: 1 a blow, 2 a crit or a stagger. [param rising] sends them up
## and away instead of out -- a level gained; embers always rise. Nothing if
## [param parent] is not in the tree, so a test or a tool building a map never pays.
static func burst(parent: Node, at: Vector2, kind: Kind, amount: int, power := 1.0,
		rising := false) -> CPUParticles2D:
	if parent == null or not parent.is_inside_tree() or amount <= 0:
		return null
	var particles := make(kind)
	particles.position = at
	particles.one_shot = true
	particles.explosiveness = 1.0
	particles.amount = amount
	if kind == Kind.EMBER:
		rising = true
	match kind if not rising else Kind.EMBER:
		Kind.ROCK:
			# Chips knocked up and falling back.
			particles.lifetime = 0.7
			particles.direction = Vector2.UP
			particles.spread = 55.0
			particles.gravity = Vector2(0, 320)
			particles.initial_velocity_min = 50.0 * power
			particles.initial_velocity_max = 90.0 * power
		Kind.EMBER:
			# Rising and going out: a level gained, a fire stirred.
			particles.lifetime = 1.0
			particles.direction = Vector2.UP
			particles.spread = 25.0
			particles.gravity = Vector2(0, -20)
			particles.initial_velocity_min = 12.0 * power
			particles.initial_velocity_max = 28.0 * power
			particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
			particles.emission_rect_extents = Vector2(7, 4)
		_:
			# Sparks out in every direction, slowing.
			particles.lifetime = 0.45
			particles.direction = Vector2.UP
			particles.spread = 180.0
			particles.gravity = Vector2.ZERO
			particles.damping_min = 80.0 * power
			particles.damping_max = 120.0 * power
			particles.initial_velocity_min = 35.0 * power
			particles.initial_velocity_max = 70.0 * power
	particles.finished.connect(particles.queue_free)
	parent.add_child(particles)
	particles.emitting = true
	return particles


## A steady trickle of [param kind] from a [param extents]-sized patch at [param at]:
## the embers over a campfire or a lit brazier. Lives as long as [param parent].
static func steady(parent: Node, at: Vector2, kind: Kind, amount: int, extents: Vector2) -> CPUParticles2D:
	var particles := make(kind)
	particles.name = "Embers"
	particles.position = at
	particles.amount = amount
	particles.lifetime = 1.1
	particles.direction = Vector2.UP
	particles.spread = 20.0
	particles.gravity = Vector2(0, -18)
	particles.initial_velocity_min = 6.0
	particles.initial_velocity_max = 16.0
	particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	particles.emission_rect_extents = extents
	parent.add_child(particles)
	return particles


## A bare emitter drawing [param kind]: its sheet, its frames, nearest filtering, a
## fade in and out over each particle's life. The caller sets how it moves.
static func make(kind: Kind) -> CPUParticles2D:
	var sheet: Array = SHEETS[kind]
	var particles := CPUParticles2D.new()
	particles.texture = load(ROOT + str(sheet[0])) as Texture2D
	var material := CanvasItemMaterial.new()
	material.particles_animation = true
	material.particles_anim_h_frames = sheet[1]
	material.particles_anim_v_frames = 1
	material.particles_anim_loop = false
	particles.material = material
	if sheet[2]:
		particles.anim_speed_min = 1.0
		particles.anim_speed_max = 1.0
	else:
		particles.anim_offset_max = 1.0
	particles.color = sheet[3]
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.1, Color.WHITE)
	fade.add_point(0.75, Color.WHITE)
	particles.color_ramp = fade
	particles.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return particles
