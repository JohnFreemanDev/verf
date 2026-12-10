shader_type canvas_item;
render_mode blend_mix, unshaded;

uniform float scan_amount = 0.28;
uniform float scan_pitch = 3.0;
uniform float grain_amount = 0.045;
uniform float vignette = 0.55;
uniform float t = 0.0;
uniform float master = 1.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	float pitch = max(scan_pitch, 1.0);
	float ph = fract(FRAGCOORD.y / pitch);
	float line = step(ph, 1.0 / pitch);
	float g = hash(floor(FRAGCOORD.xy) + vec2(floor(t * 24.0) * 17.0));
	vec2 d = UV - 0.5;
	float vig = clamp(vignette * dot(d, d) * 1.9, 0.0, 1.0);
	float a = scan_amount * line + vig + (g - 0.5) * grain_amount;
	COLOR = vec4(0.0, 0.0, 0.0, clamp(a, 0.0, 1.0) * master);
}