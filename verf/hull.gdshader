// verf hull v1 · fresnel + glow
shader_type spatial;
render_mode cull_disabled, specular_disabled, ambient_light_disabled, shadows_disabled;

uniform vec3 core_col = vec3(1.0, 0.188, 0.275);
uniform vec3 bg_col = vec3(0.027, 0.008, 0.035);
uniform vec3 glow_col = vec3(1.0, 0.0, 0.2);
uniform float glow_amount = 0.68;
uniform float shell = 0.8;

varying float v_tone;
varying vec3 v_nw;
varying vec3 v_pw;

void vertex() {
	v_tone = COLOR.a;
	v_nw = NORMAL;
	v_pw = VERTEX;
}

void fragment() {
	vec3 n = normalize(v_nw);
	vec3 vdir = normalize(CAMERA_POSITION_WORLD - v_pw);
	float fd = dot(n, vdir);
	if (fd < 0.0) { n = -n; fd = -fd; }
	float fr = pow(1.0 - clamp(fd, 0.0, 1.0), 2.4);
	float tone = clamp(v_tone, 0.0, 0.96);
	ALBEDO = mix(bg_col, core_col, tone * (0.45 + 0.55 * shell));
	EMISSION = glow_col * ((0.03 + 0.24 * fr) * glow_amount);
	ROUGHNESS = 0.62;
	METALLIC = 0.0;
}
