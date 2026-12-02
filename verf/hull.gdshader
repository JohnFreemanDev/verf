// verf hull v4 · world coords, view-depth fog
shader_type spatial;
render_mode unshaded, cull_disabled, specular_disabled, ambient_light_disabled, shadows_disabled, world_vertex_coords;

uniform vec3 core_col = vec3(1.0, 0.188, 0.275);
uniform vec3 bg_col = vec3(0.027, 0.008, 0.035);
uniform vec3 glow_col = vec3(1.0, 0.0, 0.2);
uniform float glow_amount = 0.68;
uniform float shell = 0.8;
uniform float cue = 0.52;
uniform float fog_span = 18.0;

varying vec3 v_nw;
varying vec3 v_pw;
varying float v_z;

float ch2l(float x) {
	float lo = x / 12.92;
	float hi = pow(max(x + 0.055, 0.0) / 1.055, 2.4);
	return mix(lo, hi, step(0.04045, x));
}

vec3 to_lin(vec3 c) {
	return vec3(ch2l(c.r), ch2l(c.g), ch2l(c.b));
}

void vertex() {
	v_nw = NORMAL;
	v_pw = VERTEX;
	v_z = max(-(VIEW_MATRIX * vec4(VERTEX, 1.0)).z, 0.05);
}

void fragment() {
	vec3 n = normalize(v_nw);
	vec3 vd = CAMERA_POSITION_WORLD - v_pw;
	float dist = length(vd);
	vec3 vdir = dist > 1e-5 ? vd / dist : vec3(0.0, 0.0, 1.0);
	float fd = dot(n, vdir);
	float back = 1.0;
	if (fd < 0.0) {
		n = -n;
		fd = -fd;
		back = 0.78;
	}
	float fr = pow(1.0 - clamp(fd, 0.0, 1.0), 2.4);
	float lam = clamp(dot(n, normalize(vec3(-0.42, 0.78, -0.46))) * 0.5 + 0.5, 0.0, 1.0);
	float fog = 1.0 - cue * 0.6 * clamp(v_z / max(fog_span, 1.0), 0.0, 1.0);
	float tone = clamp((0.30 + 0.30 * lam + 0.20 * fr) * back * fog, 0.0, 0.96);
	vec3 col = mix(bg_col, core_col, tone * (0.45 + 0.55 * shell));
	col += glow_col * ((0.03 + 0.24 * fr) * glow_amount * fog);
	ALBEDO = to_lin(col);
}
