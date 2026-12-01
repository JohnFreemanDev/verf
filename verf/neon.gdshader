shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, world_vertex_coords;

uniform vec3 core = vec3(1.0, 0.188, 0.275);
uniform vec3 hot = vec3(1.0, 0.886, 0.902);
uniform vec3 glow = vec3(1.0, 0.0, 0.2);
uniform float strength = 1.15;
uniform float halo = 0.26;
uniform float cue = 0.52;
uniform float fog_span = 18.0;
uniform float hot_mix = 0.40;
uniform float profile = 0.0;
uniform float core_ratio = 0.27;
uniform float width_scale = 1.0;

varying vec3 wpos;
varying vec2 vuv;

vec3 s2l(vec3 c) {
	vec3 lo = c / 12.92;
	vec3 hi = pow((c + 0.055) / 1.055, vec3(2.4));
	return mix(lo, hi, step(vec3(0.04045), c));
}

void vertex() {
	VERTEX += NORMAL * (width_scale - 1.0) * UV.y;
	wpos = VERTEX;
	vuv = UV;
}

void fragment() {
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	float dist = length(eye - wpos);
	float tn = clamp(dist / max(fog_span, 0.5), 0.0, 1.0);
	float br = 1.0 - cue * 0.8 * tn;
	vec3 cc = mix(core, hot, (1.0 - tn) * hot_mix);
	vec3 col;
	if (profile > 0.5) {
		float s = abs(vuv.y);
		float aa = fwidth(s) * 1.4 + 0.02;
		float cm = 1.0 - smoothstep(core_ratio - aa, core_ratio + aa, s);
		float hm = pow(max(0.0, 1.0 - s), 2.0) * (1.0 - cm);
		col = cc * cm * br + glow * hm * halo * br;
	} else {
		col = cc * br;
	}
	ALBEDO = vec3(0.0);
	EMISSION = s2l(clamp(col, vec3(0.0), vec3(1.0))) * strength;
}