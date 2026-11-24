shader_type canvas_item;
// The Smoother's corruption: the world is smeared and drained of colour
// except near the player, whose pixels keep it crisp. The edge of the
// crisp zone is an ordered dither, so even the transition is made of pixels.

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform vec2 player_pos = vec2(160.0, 90.0);
uniform float radius = 60.0;
uniform float clear_amount = 0.0;
uniform float time = 0.0;
uniform vec2 screen_px = vec2(320.0, 180.0);

float bayer4(vec2 p) {
	int x = int(mod(p.x, 4.0));
	int y = int(mod(p.y, 4.0));
	int idx = x + y * 4;
	float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0,
		3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[idx] + 0.5) / 16.0;
}

void fragment() {
	vec2 p = floor(SCREEN_UV * screen_px);
	vec2 uv = (p + 0.5) / screen_px;
	vec4 c = texture(screen_tex, uv);
	float d = distance(p, player_pos);
	float wave = clear_amount * 420.0;
	float amt = smoothstep(radius, radius + 46.0, d - wave);
	amt *= (1.0 - clear_amount * clear_amount);
	if (amt > bayer4(p)) {
		vec2 px = 1.0 / screen_px;
		float r = 1.0 + floor(amt * 2.0);
		float wob = floor(sin(p.y * 0.35 + time * 2.0) * 1.0 + 0.5);
		vec4 acc = texture(screen_tex, uv + vec2(-r + wob, 0.0) * px)
			+ texture(screen_tex, uv + vec2(r + wob, 0.0) * px)
			+ texture(screen_tex, uv + vec2(wob, -r) * px)
			+ texture(screen_tex, uv + vec2(wob, r) * px)
			+ c;
		acc /= 5.0;
		float g = dot(acc.rgb, vec3(0.3, 0.59, 0.11));
		vec3 tint = vec3(g * 0.85, g * 0.8, g * 1.05);
		c.rgb = mix(acc.rgb, tint, 0.55 * amt + 0.2);
	}
	COLOR = c;
}
