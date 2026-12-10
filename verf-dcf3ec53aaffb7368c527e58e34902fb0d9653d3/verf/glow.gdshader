// verf glow v5 · world coords
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled, world_vertex_coords;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float gamma_add = 1.0;
uniform int kind = 0;
uniform vec3 core_col = vec3(1.0, 0.188, 0.275);
uniform vec3 hot_col = vec3(1.0, 0.886, 0.902);
uniform vec3 glow_col = vec3(1.0, 0.0, 0.2);
uniform float strength = 0.55;
uniform float glow_amount = 0.68;
uniform float glass_amount = 0.45;
uniform float field_pow = 0.84;
uniform float cue = 0.52;
uniform float fog_span = 18.0;

varying float v_fog;
varying float v_dep;
varying vec3 v_pw;
varying float v_ny;

float ch2l(float x) {
	float lo = x / 12.92;
	float hi = pow(max(x + 0.055, 0.0) / 1.055, 2.4);
	return mix(lo, hi, step(0.04045, x));
}

float l2ch(float x) {
	float lo = x * 12.92;
	float hi = 1.055 * pow(max(x, 0.0), 1.0 / 2.4) - 0.055;
	return mix(lo, hi, step(0.0031308, x));
}

vec3 to_lin(vec3 c) {
	return vec3(ch2l(c.r), ch2l(c.g), ch2l(c.b));
}

vec3 to_gam(vec3 c) {
	return vec3(l2ch(c.r), l2ch(c.g), l2ch(c.b));
}

void vertex() {
	v_pw = VERTEX;
	v_ny = NORMAL.y;
	float dist = length(CAMERA_POSITION_WORLD - VERTEX);
	v_dep = clamp(dist / 18.0, 0.0, 1.0);
	v_fog = 1.0 - cue * 0.6 * clamp(dist / max(fog_span, 1.0), 0.0, 1.0);
}

void fragment() {
	vec3 col = vec3(0.0);
	if (kind == 1) {
		col = hot_col * (0.10 * glass_amount * (1.0 - v_dep * 0.5));
	} else if (kind == 2) {
		float w = sin(v_pw.y * 7.0 - TIME * 2.0) * 0.5 + 0.5;
		float n = sin(v_pw.x * 13.0 + v_pw.z * 11.0 + TIME * 1.3) * 0.5 + 0.5;
		float body = 0.13 + 0.20 * n + 0.22 * w;
		col = mix(core_col, hot_col, 0.20 + 0.30 * w) * (body * v_fog * field_pow);
		col += glow_col * (0.03 * v_fog);
	} else {
		float lv = 1.0;
		if (v_ny > 0.5 && v_pw.y < 0.05) { lv = 0.42; }
		col = mix(core_col, hot_col, 0.5) * ((0.10 + 0.45 * lv) * v_fog) * strength;
		col += glow_col * (0.2 * glow_amount * lv) * strength;
	}
	if (gamma_add > 0.5) {
		vec3 dl = texture(screen_tex, SCREEN_UV).rgb;
		vec3 dg = to_gam(dl);
		ALBEDO = max(to_lin(dg + col) - dl, vec3(0.0));
	} else {
		ALBEDO = to_lin(col);
	}
	ALPHA = 1.0;
}
