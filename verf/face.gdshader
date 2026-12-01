shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled;

uniform vec3 core = vec3(1.0, 0.188, 0.275);
uniform vec3 hot = vec3(1.0, 0.886, 0.902);
uniform float strength = 0.55;
uniform float cue = 0.52;
uniform float fog_span = 18.0;

varying float v_dep;

vec3 s2l(vec3 c) {
	vec3 lo = c / 12.92;
	vec3 hi = pow((c + 0.055) / 1.055, vec3(2.4));
	return mix(lo, hi, step(vec3(0.04045), c));
}

void vertex() {
	vec4 vv = VIEW_MATRIX * vec4(VERTEX, 1.0);
	v_dep = clamp(-vv.z / max(fog_span, 0.5), 0.0, 1.0);
}

void fragment() {
	float br = 1.0 - cue * 0.6 * v_dep;
	vec3 col = mix(core, hot, 0.5) * strength * br;
	ALBEDO = vec3(0.0);
	EMISSION = s2l(clamp(col, vec3(0.0), vec3(1.0)));
}