shader_type canvas_item;
// The title's logo: a band of light sweeping across it now and then, stepped on
// the logo's own texels so it stays pixel art. Lights the metal and the gold, not
// the ink line or the shadow.

uniform float period = 6.0;
uniform float sweep = 0.9;
uniform float slant = 0.6;
uniform float width = 0.05;
uniform float strength = 0.65;

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec2 px = floor(UV / TEXTURE_PIXEL_SIZE) * TEXTURE_PIXEL_SIZE;
	float t = mod(TIME, period) / sweep;
	// From off the left edge to off the right, then still till the next.
	float at = mix(-0.2 - slant, 1.2, t);
	// A texel down leans the band `slant` texels to the right.
	float d = abs(px.x + px.y * slant * TEXTURE_PIXEL_SIZE.x / TEXTURE_PIXEL_SIZE.y - at);
	float lit = step(d, width) * step(t, 1.0);
	float metal = step(0.35, dot(c.rgb, vec3(0.3, 0.59, 0.11))) * step(0.99, c.a);
	c.rgb = mix(c.rgb, vec3(1.0), lit * metal * strength);
	COLOR = c;
}
