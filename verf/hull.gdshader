// verf hull v8 · рычаги тона и гаммы, дефолт = прежнее поведение
shader_type spatial;
render_mode unshaded, cull_disabled, specular_disabled, ambient_light_disabled, shadows_disabled, world_vertex_coords;

uniform vec3 core_col = vec3(1.0, 0.188, 0.275);
uniform vec3 bg_col = vec3(0.027, 0.008, 0.035);
uniform vec3 glow_col = vec3(1.0, 0.0, 0.2);
uniform float glow_amount = 0.68;
uniform float shell = 0.8;
uniform float cue = 0.52;
uniform float fog_span = 18.0;
uniform float tone_gain = 1.0;
uniform float tone_lift = 0.0;
uniform float gamma_out = 1.0;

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
	vec3 n = v_nw;
	float nl = length(n);
	if (nl > 1e-4) { n = n / nl; } else { n = vec3(0.0, 1.0, 0.0); }
	vec3 vd = CAMERA_POSITION_WORLD - v_pw;
	float dist = length(vd);
	vec3 vdir = vec3(0.0, 0.0, 1.0);
	if (dist > 1e-5) { vdir = vd / dist; }
	float fd = dot(n, vdir);
	float back = 1.0;
	if (fd < 0.0) { n = -n; fd = -fd; back = 0.78; }
	fd = clamp(fd, 0.0, 1.0);
	float fr = pow(1.0 - fd, 2.4);
	float lam = clamp(dot(n, normalize(vec3(-0.42, 0.78, -0.46))) * 0.5 + 0.5, 0.0, 1.0);
	float fog = 1.0 - cue * 0.6 * clamp(v_z / max(fog_span, 1.0), 0.0, 1.0);
	float tone = clamp((0.30 + 0.30 * lam + 0.20 * fr) * back * fog * tone_gain + tone_lift, 0.0, 0.96);
	vec3 col = mix(bg_col, core_col, tone * (0.45 + 0.55 * shell));
	col += glow_col * ((0.03 + 0.24 * fr) * glow_amount * fog);
	col = pow(max(col, vec3(0.0)), vec3(max(gamma_out, 0.05)));
	ALBEDO = to_lin(col);
}
