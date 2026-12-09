// verf line v71 · alpha composite (no additive blowout), GPU-only via guard
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, world_vertex_coords;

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
uniform float lift_base = 0.006;
uniform float min_core_px = 1.0;
uniform float width_scale = 1.0;
uniform float gain = 1.0;
uniform float col_ceil = 0.50;
uniform float depth_pull = 0.002;

varying float v_side;
varying float v_core_px;
varying float v_real_px;
varying float v_a;
varying float v_halo;
varying vec3 v_cc;

vec3 to_lin(vec3 c) {
	vec3 lo = c / 12.92;
	vec3 hi = pow(max(c + 0.055, 0.0) / 1.055, vec3(2.4));
	return mix(lo, hi, step(vec3(0.04045), c));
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

	vec3 W = P + nrm * lift_base;
	vec3 to_cam = W - CAMERA_POSITION_WORLD;
	float r = max(length(to_cam), 0.15);
	vec3 f = unit_or(to_cam, vec3(0.0, 0.0, 1.0));
	W -= f * (r * depth_pull + lift_base * 2.0);

	vec4 vv = VIEW_MATRIX * vec4(W, 1.0);
	float z = max(-vv.z, 0.15);

	vec3 dperp = d - f * dot(d, f);
	float dpl = length(dperp);
	vec3 ns;
	if (dpl > 1e-4) {
		ns = cross(f, dperp / dpl);
	} else {
		ns = unit_or(cross(f, up), unit_or(cross(f, right), right));
	}
	vec3 dir = ns;

	float focal = max(res.y, 1.0) * 0.5 * abs(PROJECTION_MATRIX[1][1]);
	float den = (focal / r) * max(dot(dir, ns), 0.05);

	float span = max(fog_span, 1.0);
	float dep = clamp(z / 18.0, 0.0, 1.0);
	float taper = 0.94 - 0.10 * dep;
	float k = 0.8;
	float wB = width_px * k * taper * width_scale;
	float gk = 1.2;
	float core_px = max(wB * 0.5, min_core_px);
	float quad_px = max(wB * (1.0 + glow_amount * gk) * 0.5 + 0.75, core_px + 0.9);

	float hw = quad_px / den;
	if (debug_flat > 0.5) { hw = 0.02; }

	v_real_px = max(hw * den, 1e-3);
	v_core_px = min(core_px, v_real_px * 0.8);
	v_side = side;
	v_cc = mix(core_col, hot_col, (1.0 - dep) * 0.4);
	v_a = 1.0 - cue * 0.6 * clamp(z / span, 0.0, 1.0);
	v_halo = glow_amount * 0.04;
	if (kind > 0.5) { v_halo = glow_amount * 0.10; }
	if (kind < 0.5) { v_a = v_a * inner * 0.85; }

	VERTEX = W + dir * (side * hw);
	NORMAL = nrm;
}

void fragment() {
	if (debug_flat > 0.5) {
		ALBEDO = vec3(0.0, 3.0, 0.0);
		ALPHA = 1.0;
	} else {
		float s_px = abs(v_side) * v_real_px;
		float aa = max(fwidth(s_px), 0.35);
		float cov = clamp((v_core_px + aa * 0.5 - s_px) / aa, 0.0, 1.0);
		float h = pow(clamp(1.0 - abs(v_side), 0.0, 1.0), 2.0) * (1.0 - cov);
		float a = clamp(cov * v_a + h * v_halo * v_a, 0.0, 1.0);
		vec3 col = mix(v_cc, glow_col, clamp(h * v_halo * 2.0, 0.0, 1.0));
		col = min(col * gain, vec3(col_ceil));
		ALBEDO = to_lin(col);
		ALPHA = a;
	}
}
