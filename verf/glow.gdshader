// verf glow v1 · emissive faces with fog
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled;

uniform vec3 core_col = vec3(1.0, 0.188, 0.275);
uniform vec3 hot_col = vec3(1.0, 0.886, 0.902);
uniform vec3 glow_col = vec3(1.0, 0.0, 0.2);
uniform float strength = 0.55;
uniform float glow_amount = 0.68;
uniform float cue = 0.52;
uniform float fog_span = 18.0;

varying float v_fog;

float ch2l(float x) {
	float lo = x / 12.92;
	float hi = pow(max(x + 0.055, 0.0) / 1.055, 2.4);
	return mix(lo, hi, step(0.04045, x));
}

vec3 to_lin(vec3 c) {
	return vec3(ch2l(c.r), ch2l(c.g), ch2l(c.b));
}

void vertex() {
	vec3 vd = CAMERA_POSITION_WORLD - VERTEX;
	float dist = length(vd);
	v_fog = 1.0 - cue * 0.6 * clamp(dist / max(fog_span, 1.0), 0.0, 1.0);
}

void fragment() {
	vec3 col = mix(core_col, hot_col, 0.5) * (strength * v_fog);
	col += glow_col * (0.2 * glow_amount * v_fog);
	ALBEDO = to_lin(col);
	ALPHA = 1.0;
}
