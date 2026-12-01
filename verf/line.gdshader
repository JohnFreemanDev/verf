// verf line v9
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled, specular_disabled;

uniform vec2 res = vec2(2560.0, 1440.0);
uniform float width_px = 3.2;
uniform float halo = 0.0;
uniform float inner = 0.59;
uniform float cue = 0.52;
uniform float fog_span = 17.0;
uniform float strength = 1.15;
uniform float detail_k = 0.63;
uniform vec3 core = vec3(1.0, 0.03, 0.06);
uniform vec3 hot = vec3(1.0, 0.76, 0.80);
uniform vec3 glow = vec3(1.0, 0.0, 0.03);
uniform vec3 line_col = vec3(1.0, 0.1, 0.15);
uniform float use_line_col = 0.0;

varying float v_a;

void vertex() {
	vec3 A = VERTEX;
	vec3 B = CUSTOM0.xyz;
	float kind = CUSTOM0.w;
	if (dot(B, B) < 1e-12) {
		B = TANGENT.xyz;
		kind = TANGENT.w;
	}
	float t = UV.x;
	float side = UV.y;

	vec3 wA = (MODEL_MATRIX * vec4(A, 1.0)).xyz;
	vec3 wB = (MODEL_MATRIX * vec4(B, 1.0)).xyz;
	vec3 P = mix(wA, wB, t);
	vec4 vp = VIEW_MATRIX * vec4(P, 1.0);
	float z = max(-vp.z, 0.15);

	vec3 to_cam = CAMERA_POSITION_WORLD - P;
	vec3 dv = wB - wA;
	float dl = length(dv);
	vec3 d = vec3(1.0, 0.0, 0.0);
	if (dl > 1e-7) { d = dv / dl; }

	vec3 lat = cross(d, to_cam);
	float ll = length(lat);
	if (ll < 1e-6) {
		lat = cross(d, vec3(0.0, 1.0, 0.0));
		ll = length(lat);
	}
	if (ll < 1e-6) {
		lat = cross(d, vec3(1.0, 0.0, 0.0));
		ll = length(lat);
	}
	if (ll > 1e-6) {
		lat = lat / ll;
	} else {
		lat = vec3(1.0, 0.0, 0.0);
	}

	vec3 nn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float nl = length(nn);
	if (nl > 1e-6) {
		nn = nn / nl;
	} else {
		nn = vec3(0.0, 1.0, 0.0);
	}
	if (dot(nn, to_cam) < 0.0) { nn = -nn; }

	float focal = max(res.y * 0.5 * PROJECTION_MATRIX[1][1], 1.0);
	float k = detail_k;
	if (kind > 0.5) { k = 1.0; }
	float hw = clamp(width_px * k * 0.5 * z / focal, 0.0002, 0.08);

	vec3 wp = P + nn * (0.003 + hw * 0.85) + lat * (side * hw);
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(wp, 1.0));

	float fade = 1.0 - cue * 0.8 * clamp(z / max(fog_span, 0.5), 0.0, 1.0);
	if (kind > 0.5) {
		v_a = fade;
	} else {
		v_a = fade * inner * 0.9;
	}
}

void fragment() {
	vec3 lc = mix(core, hot, 0.35);
	if (use_line_col > 0.5) { lc = line_col; }
	ALBEDO = vec3(0.0);
	EMISSION = lc * strength * v_a;
	ALPHA = 1.0;
}
