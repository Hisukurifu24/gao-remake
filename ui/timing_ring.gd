class_name TimingRing
extends Node2D
## The cue for a [TimingWindow]: a ring closing on a still one round whoever the
## blow lands on, and the key to press beside it. Press as they meet.
##
## Pure view. It reads the window's clock to draw and is told the grade when the
## window answers ([method finish]); the press itself is read by [BattleStage].
##
## Drawn as pixel art on the world's own grid -- every ring a run of whole texels
## in an ink rim, as the sprites are outlined -- rather than as a smooth line,
## which read as a vector overlay on the map. So it must stand on a whole texel.

## The closing ring starts this many times the still one's radius away.
const START := 2.4
## [constant Skill.Rhythm.BEATS]: this many hops, each over the last this share of
## its beat.
const BEATS := 4.0
const HOP := 0.3
## A timed press: both rings run outward this many texels as they go.
const FLARE := 6.0
const FADE_TIME := 0.3
## The still ring is the closing one's colour this much paler -- the mark to hit, read
## apart from what moves -- and opaque, so its
## rim and its sights never show through it.
const STILL_PALE := 0.55
## The rim either side of a ring, so it reads on snow and grass alike.
const INK := Color(UiPalette.SHADOW, 0.55)
## The sights on the still ring, this many texels long, pointing out.
const TICK := 3
## The key, in 640x360 units a pixel of its art: a hint's cap twice over.
const CAP_SCALE := 2.0
## The key sits off the ring's top right, this many texels clear of it.
const CAP_GAP := 3.0
## Pressed: the key goes down a pixel of its art and darkens.
const CAP_PRESSED := Color(0.7, 0.7, 0.7)

## Radius -> [runs of the ring, runs of its rim], as [Rect2]s in texels.
static var _rings := {}

var window: TimingWindow
var radius := 11
var tint := Color.WHITE
## The closing ring's radius when the window answered, held there.
var _held := -1
## How far a timed press has run both rings out.
var _flare := 0.0
var _cap: Sprite2D


## [param cap] is the key to press; [param units] how many 640x360 units a texel of
## the world is drawn at now, so the key is the same size at any zoom.
func _init(for_window: TimingWindow, at_radius: int, color: Color, cap: Texture2D,
		units: float) -> void:
	window = for_window
	radius = at_radius
	tint = color
	name = "TimingRing"
	if cap != null:
		_cap = Sprite2D.new()
		_cap.texture = cap
		_cap.scale = Vector2.ONE * CAP_SCALE / units
		var size := cap.get_size() * _cap.scale
		var corner := Vector2(1, -1).normalized() * (radius + CAP_GAP)
		_cap.position = corner + Vector2(size.x, -size.y) / 2.0
		add_child(_cap)


func _process(_delta: float) -> void:
	if _held < 0 or _flare > 0.0:
		queue_redraw()


func _draw() -> void:
	var out := roundi(_flare)
	var closing := (_held if _held >= 0 else _closing()) + out
	var still := radius + out
	_ring(still, tint.lightened(STILL_PALE), true)
	_ring(closing, tint, false)


## The closing ring's radius now: from [constant START] times out down to the
## still one by [member TimingWindow.lead], in the blow's own rhythm, then sitting
## on it until the window closes.
func _closing() -> int:
	var t := clampf(window.elapsed() / window.lead, 0.0, 1.0)
	return roundi(lerpf(radius * START, radius, closing(window.rhythm, t)))


## How far in a ring of [param rhythm] is at [param t] of its lead: 0 out at
## [constant START], 1 on the still ring, which every rhythm reaches at 1 and not
## before. Each closes its last stretch at a steady speed, never an ease -- an
## ease makes the moment it meets harder to read; the rhythm is in what comes first.
static func closing(rhythm: Skill.Rhythm, t: float) -> float:
	match rhythm:
		Skill.Rhythm.WINDUP:
			# Barely moves while the arm goes up, then comes down.
			return _legs(t, [[0.55, 0.12], [1.0, 1.0]])
		Skill.Rhythm.RUSH:
			# Most of the way at once, then the last of it slowly.
			return _legs(t, [[0.3, 0.72], [1.0, 1.0]])
		Skill.Rhythm.FEINT:
			# In to a texel or two off, back out, and in.
			return _legs(t, [[0.4, 0.88], [0.6, 0.4], [1.0, 1.0]])
		Skill.Rhythm.BEATS:
			# A hop on each quarter, the fourth onto the ring: each beat held, then
			# crossed in its last [constant HOP].
			var beat := t * BEATS
			var done := floorf(beat)
			return minf(1.0, (done + clampf((beat - done - (1.0 - HOP)) / HOP, 0.0, 1.0)) / BEATS)
	return t


## [param t] along straight legs from 0 at 0, each [code][until, share][/code].
static func _legs(t: float, legs: Array) -> float:
	var from := Vector2.ZERO
	for leg: Array in legs:
		var to := Vector2(leg[0], leg[1])
		if t <= to.x:
			return lerpf(from.y, to.y, (t - from.x) / (to.x - from.x))
		from = to
	return from.y


## The window answered with [param grade]: show it, and go.
func finish(grade: TimingWindow.Grade) -> void:
	_held = _closing()
	queue_redraw()
	var tween := create_tween().set_parallel()
	match grade:
		TimingWindow.Grade.TIMED:
			tint = UiPalette.TIMED if window.attacking else UiPalette.BLOCKED
			modulate = Color(1.6, 1.6, 1.6)
			tween.tween_property(self, "_flare", FLARE, FADE_TIME) \
					.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		TimingWindow.Grade.EARLY:
			tint = UiPalette.MISS
	if _cap != null and grade != TimingWindow.Grade.NONE:
		_cap.position.y += _cap.scale.y
		_cap.self_modulate = CAP_PRESSED
	tween.tween_property(self, "modulate:a", 0.0, FADE_TIME)
	tween.chain().tween_callback(queue_free)


func _ring(at: int, color: Color, ticks: bool) -> void:
	var runs: Array = _runs(at)
	var marks: Array[Rect2] = []
	if ticks:
		marks = _ticks(at)
	var ink := Color(INK, INK.a * color.a)
	for rect: Rect2 in runs[1]:
		draw_rect(rect, ink)
	for rect: Rect2 in marks:
		draw_rect(rect.grow(1.0), ink)
	for rect: Rect2 in runs[0] + marks:
		draw_rect(rect, color)


## The still ring's sights: [constant TICK] texels out from it at each side, two
## wide, straddling the axis as the ring does (it is centred on a texel corner).
static func _ticks(at: int) -> Array[Rect2]:
	return [Rect2(at, -1, TICK, 2), Rect2(-at - TICK, -1, TICK, 2),
			Rect2(-1, at, 2, TICK), Rect2(-1, -at - TICK, 2, TICK)]


## The ring of [param at] texels as runs of whole texels, and its rim a texel
## either side: every texel whose centre lies within half a texel of the circle,
## the rim within a texel and a half less the ring. Centred on a texel corner, so
## it is symmetric both ways.
static func _runs(at: int) -> Array:
	if _rings.has(at):
		return _rings[at]
	var ring: Array[Rect2] = []
	var rim: Array[Rect2] = []
	for y in range(-at - 2, at + 2):
		var in_ring := false
		var in_rim := false
		var ring_from := 0
		var rim_from := 0
		for x in range(-at - 2, at + 3):
			var off := absf(Vector2(x + 0.5, y + 0.5).length() - at)
			var on_ring := x < at + 2 and off < 0.5
			var on_rim := x < at + 2 and not on_ring and off < 1.5
			if on_ring != in_ring:
				if on_ring:
					ring_from = x
				else:
					ring.append(Rect2(ring_from, y, x - ring_from, 1))
				in_ring = on_ring
			if on_rim != in_rim:
				if on_rim:
					rim_from = x
				else:
					rim.append(Rect2(rim_from, y, x - rim_from, 1))
				in_rim = on_rim
	_rings[at] = [ring, rim]
	return _rings[at]
