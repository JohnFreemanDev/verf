// verf hull v41 · grid fade along line length (kills grazing double-stripe)
shader_type spatial;
render_mode unshaded, cull_disabled, specular_disabled, ambient_light_disabled, shadows_disabled, world_vertex_coords;
uniform vec3 core_col = vec3(1.0, 0.188, 0.275);
uniform vec3 bg_col = vec3(0.027, 0.008, 0.035);
uniform vec3 glow_col = vec3(1.0, 0.0, 0.2);
uniform vec3 hot_col = vec3(1.0, 0.886, 0.902);
uniform float glow_amount = 0.68;
uniform float shell = 0.8;
uniform float cue = 0.52;
uniform float fog_span = 18.0;
uniform float tone_gain = 1.0;
uniform float tone_lift = 0.0;
uniform float gamma_out = 1.0;
uniform float ridge_gain = 1.7;
uniform float ridge_y0 = 0.015;
uniform float ridge_y1 = 0.06;
uniform float tex_on = 1.0;
uniform float tex_step = 0.6;
uniform float grid_px = 1.2;
uniform float grid_gain = 1.0;
varying vec3 v_nw;
varying vec3 v_pw;
varying float v_z;
float ch2l(float x) {
	float lo = x / 12.92;
	float hi = pow((x + 0.055) / 1.055, 2.4);
	return mix(lo, hi, step(0.04045, x));
}
vec3 to_lin(vec3 c) { return vec3(ch2l(c.r), ch2l(c.g), ch2l(c.b)); }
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
	float fog = 1.0 - cue * 0.6 * clamp(v_z / max(fog_span, 2.0), 0.0, 1.0);
	float tone = clamp((0.30 + 0.30 * lam + 0.20 * fr) * back * fog * tone_gain + tone_lift, 0.0, 0.96);
	vec3 col = mix(bg_col, core_col, tone * (0.45 + 0.55 * shell));
	col += glow_col * ((0.03 + 0.24 * fr) * glow_amount * fog);
	float upface = smoothstep(0.8, 0.95, n.y);
	float ridge = upface * smoothstep(ridge_y0 - 0.004, ridge_y0 + 0.004, v_pw.y) * (1.0 - smoothstep(ridge_y1 - 0.004, ridge_y1 + 0.004, v_pw.y));
	vec3 rc = core_col * ridge_gain * fog;
	col += rc * ridge;
	col += glow_col * (ridge * ridge_gain * 0.25 * fog);
	if (tex_on > 0.5 && upface > 0.5 && v_pw.y < ridge_y0) {
		float st = max(tex_step, 0.01);
		vec2 g2 = v_pw.xz / st;
		vec2 fwg = max(fwidth(g2), vec2(1e-5));
		float dx = abs(fract(g2.x) - 0.5) * st;
		float dz = abs(fract(g2.y) - 0.5) * st;
		float fx = fwg.x * st;
		float fz = fwg.y * st;
		// fade by derivative ALONG the line's length, not across it
		float fade_x = 1.0 - smoothstep(0.25, 0.7, fwg.y * 1.0);
		float fade_z = 1.0 - smoothstep(0.25, 0.7, fwg.x * 1.0);
		float lx = (1.0 - min(dx / (max(grid_px, 0.1) * fx), 1.0)) * fade_x;
		float lz = (1.0 - min(dz / (max(grid_px, 0.1) * fz), 1.0)) * fade_z;
		float grid = max(lx, lz);
		col = mix(col, core_col * grid_gain * fog, grid * 0.85);
	}
	col = pow(max(col, vec3(0.0)), vec3(max(gamma_out, 0.05)));
	ALBEDO = to_lin(col);
}
