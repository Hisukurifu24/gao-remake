// The screen closing and opening in diamonds, in the direction of travel: the
// cells behind the player go first and the wave runs on ahead of them, then the
// next map opens the same way round. Drawn on SceneRouter's fade, whose colour
// it keeps. See SceneRouter.Style.WIPE.
shader_type canvas_item;

// 0 nothing covered (or, revealing, all of it still covered) .. 1 the other end.
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform bool revealing = false;
// A unit vector along the way the player is going.
uniform vec2 direction = vec2(1.0, 0.0);
// How many diamonds across and down the rect.
uniform vec2 cells = vec2(40.0, 22.5);
// How long the wave is, against the time one diamond takes to fill.
uniform float spread = 1.5;

void fragment() {
	vec2 grid = UV * cells;
	vec2 inside = fract(grid) - 0.5;
	// 0 at a diamond's middle, 1 in its cell's corners.
	float from_middle = abs(inside.x) + abs(inside.y);
	vec2 centre = (floor(grid) + 0.5) / cells;
	// How far along the way of travel the cell is: 0 the trailing edge, 1 the leading.
	float along = clamp(dot(centre - 0.5, direction) + 0.5, 0.0, 1.0);
	float filled = clamp(progress * (1.0 + spread) - along * spread, 0.0, 1.0);
	float size = revealing ? 1.0 - filled : filled;
	COLOR.a = from_middle < size * 1.001 ? COLOR.a : 0.0;
}
