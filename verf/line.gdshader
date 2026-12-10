// verf line v131 · gamma clamp restored (no overbright), halo band 1.5/0.6, tighter fwidth clamp (door flicker)
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, world_vertex_coords;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float gamma_add = 1.0;
uniform vec2 res = vec2(2560.0, 1440.0);
uniform float width_px = 3.2;
uniform float detail_k = 0.63;
uniform float inner = 0.59;
uniform float cue = 0.52;
uniform float fog_span = 17.0;
uniform float glow_amount = 0.68;
uniform vec3 core_col = vec3(1.0, 0.188, 0.275);
uniform vec3 hot_col = vec3(1.0, 0.886, 0.902);
uniform vec3 glow_col = vec3(1.0, 0.0, 0.2);
uniform float debug_flat = 0.0;
uniform float lift_base = 0.002;
uniform float min_core_px = 1.5;
uniform float width_scale = 1.0;
uniform float gain = 1.0;
uniform float col_ceil = 0.8;
uniform float aa_px = 1.0;
uniform float grid_lattice = 0.6;
uniform float halo_contour = 1.5;
uniform float halo_detail = 0.6;
uniform float halo_gk = 1.6;

varying float v_side;
varying float v_core_px;
varying float v_quad_px;
varying float v_ongrid;
varying float v_a;
varying float v_halo;
varying vec3 v_cc;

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

vec3 unit_or(vec3 v, vec3 fb) {
	float l = length(v);
	if (l > 1e-6) { return v / l; }
	return fb;
}

void vertex() {
	vec3 P = VERTEX;
	vec3 nrm = unit_or(NORMAL, vec3(0.0, 1.0, 0.0));
	vec3 an = abs(nrm);
	if (an.y >= an.x && an.y >= an.z) { nrm = vec3(0.0, nrm.y >= 0.0 ? 1.0 : -1.0, 0.0); }
	else if (an.x >= an.z) { nrm = vec3(nrm.x >= 0.0 ? 1.0 : -1.0, 0.0, 0.0); }
	else { nrm = vec3(0.0, 0.0, nrm.z >= 0.0 ? 1.0 : -1.0); }

	float mag = abs(UV.y);
	float side = UV.y >= 0.0 ? 1.0 : -1.0;
	float kind = mag > 0.75 ? 1.0 : 0.0;

	vec3 d = unit_or(TANGENT.xyz, vec3(1.0, 0.0, 0.0));
	vec3 up = vec3(0.0, 1.0, 0.0);
	vec3 right = vec3(1.0, 0.0, 0.0);

	vec4 vv0 = VIEW_MATRIX * vec4(P, 1.0);
	float z0 = max(-vv0.z, 0.15);
	vec3 to_cam = P - CAMERA_POSITION_WORLD;
	float r = max(length(to_cam), 0.15);
	vec3 f = unit_or(to_cam, vec3(0.0, 0.0, 1.0));

	vec3 dperp = d - f * dot(d, f);
	float dpl = length(dperp);
	vec3 ns;
	if (dpl > 1e-4) { ns = cross(f, dperp / dpl); }
	else { ns = nrm; }
	vec3 dir = ns;

	float focal = max(res.y, 1.0) * 0.5 * abs(PROJECTION_MATRIX[1][1]);
	float den = (focal / z0) * max(dot(dir, ns), 0.05);

	float span = max(fog_span, 1.0);
	float dep = clamp(z0 / 18.0, 0.0, 1.0);
	float taper = (kind > 0.5) ? (1.10 - 0.14 * dep) : (0.94 - 0.10 * dep);
	float k = (kind > 0.5) ? 1.0 : detail_k;
	float wB = width_px * k * taper * width_scale;
	float core_px = max(wB * 0.5, min_core_px);
	float quad_px = max(wB * (1.0 + glow_amount * halo_gk) * 0.5 + 0.75, core_px + 0.9);

	float hw = quad_px / den;
	if (debug_flat > 0.5) { hw = 0.02; }

	float lat = max(grid_lattice, 0.01);
	float gx = abs(fract(P.x / lat) - 0.5) * lat;
	float gz = abs(fract(P.z / lat) - 0.5) * lat;
	v_ongrid = (P.y < 0.06 && abs(d.y) < 0.1 && min(gx, gz) < 0.002) ? 1.0 : 0.0;

	bool floor_contour = (P.y < 0.06 && abs(d.y) < 0.1 && kind > 0.5);
	if (floor_contour) { hw = 0.0; }
	float lift = lift_base + hw * abs(dot(dir, nrm));

	v_core_px = core_px;
	v_quad_px = quad_px;
	v_side = side;
	v_cc = mix(core_col, hot_col, (1.0 - dep) * 0.4);
	v_a = 1.0 - cue * 0.6 * clamp(z0 / span, 0.0, 1.0);
	if (floor_contour) { v_a = 0.0; }
	v_halo = glow_amount * (kind > 0.5 ? halo_contour : halo_detail);
	if (kind < 0.5) { v_a = v_a * inner * 0.85; }

	VERTEX = P + nrm * lift + dir * (side * hw);
	NORMAL = nrm;
}

void fragment() {
	if (debug_flat > 0.5) {
		ALBEDO = vec3(0.0, 3.0, 0.0);
		ALPHA = 1.0;
	} else if (v_ongrid > 0.99) {
		ALBEDO = vec3(0.0);
		ALPHA = 0.0;
	} else {
		float vs = abs(v_side);
		float expect = 1.0 / max(v_quad_px, 1e-3);
		float dv = clamp(fwidth(vs), expect * 0.75, expect * 1.5);
		float s_px = vs / dv;
		float cov = 1.0 - smoothstep(v_core_px - aa_px * 0.5, v_core_px + aa_px * 0.5, s_px);
		float h = pow(clamp(1.0 - vs, 0.0, 1.0), 2.0) * (1.0 - cov);
		vec3 col_core = min(v_cc * (cov * v_a) * gain, vec3(col_ceil));
		vec3 col_halo = glow_col * (h * v_halo * v_a);
		vec3 col = col_core + col_halo;
		if (gamma_add > 0.5) {
			vec3 dl = texture(screen_tex, SCREEN_UV).rgb;
			vec3 dg = to_gam(dl);
			ALBEDO = max(to_lin(min(dg + col, vec3(1.0))) - dl, vec3(0.0));
		} else {
			ALBEDO = to_lin(col);
		}
		ALPHA = 1.0;
	}
}
