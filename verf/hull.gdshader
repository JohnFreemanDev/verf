shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, world_vertex_coords;

uniform vec3 core = vec3(1.0, 0.188, 0.275);
uniform vec3 bg = vec3(0.027, 0.008, 0.035);
uniform vec3 glow = vec3(1.0, 0.0, 0.2);
uniform vec3 light_dir = vec3(-0.42, 0.78, -0.46);
uniform float shell = 0.72;
uniform float glow_amount = 0.68;
uniform float cue = 0.52;
uniform float fog_span = 18.0;
uniform float back_dim = 0.78;
uniform vec3 flash_pos = vec3(0.0);
uniform float flash_power = 0.0;
uniform vec3 flash_color = vec3(1.0, 0.886, 0.902);

varying vec3 wpos;
varying vec3 wnrm;

vec3 s2l(vec3 c) {
	vec3 lo = c / 12.92;
	vec3 hi = pow((c + 0.055) / 1.055, vec3(2.4));
	return mix(lo, hi, step(vec3(0.04045), c));
}

void vertex() {
	wpos = VERTEX;
	wnrm = NORMAL;
}

void fragment() {
	vec3 n = normalize(wnrm);
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	vec3 d = eye - wpos;
	float dist = length(d);
	vec3 v = d / max(dist, 1e-5);
	float fd = dot(n, v);
	bool back = fd < 0.0;
	if (back) { n = -n; }
	float lam = clamp(dot(n, normalize(light_dir)) * 0.5 + 0.5, 0.0, 1.0);
	float fres = pow(1.0 - abs(fd), 2.4);
	float tn = clamp(dist / max(fog_span, 0.5), 0.0, 1.0);
	float fog = 1.0 - cue * 0.6 * tn;
	float tone = clamp((0.30 + 0.30 * lam + 0.20 * fres) * (back ? back_dim : 1.0) * fog, 0.0, 0.96);
	vec3 col = mix(bg, core, tone * (0.45 + 0.55 * shell));
	col += glow * ((0.03 + 0.24 * fres) * glow_amount * fog);
	if (flash_power > 0.001) {
		vec3 fd2 = flash_pos - wpos;
		float fl = length(fd2);
		float att = flash_power / (1.0 + fl * fl * 1.7);
		float nl = clamp(dot(n, fd2 / max(fl, 1e-5)) * 0.6 + 0.4, 0.0, 1.0);
		col += flash_color * att * nl * 0.45;
	}
	ALBEDO = s2l(clamp(col, vec3(0.0), vec3(1.0)));
}