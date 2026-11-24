shader_type canvas_item;
// Low-res zone: everything inside is resampled at half resolution,
// so each pixel becomes a 2x2 block. A faint scanline marks the area.

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform vec2 screen_px = vec2(320.0, 180.0);
uniform float cell = 2.0;

void fragment() {
	vec2 p = floor(SCREEN_UV * screen_px);
	vec2 q = floor(p / cell) * cell;
	vec4 c = texture(screen_tex, (q + 0.5) / screen_px);
	c.rgb = floor(c.rgb * 6.0 + 0.5) / 6.0;
	if (mod(p.y, 4.0) == 0.0) {
		c.rgb *= 0.88;
	}
	COLOR = vec4(c.rgb, 1.0);
}
