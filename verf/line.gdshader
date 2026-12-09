// verf line v80 · floor ridge ribbons restored (in-plane, px width, graze fade), detail grid procedural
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
uniform float lift_base = 0.02;
uniform float min_core_px = 1.0;
uniform float width_scale = 1.0;
uniform float gain = 1.0;
uniform float col_ceil = 0.35;
uniform float depth_pull = 0.02;
uniform float depth_graze = 0.03;
uniform float hw_cap = 0.05;
uniform float debug_view = 0.0;

varying float v_side;
varying float v_core_px;
varying float v_real_px;
varying float v_hw;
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
	vec3 pv = unit_or(cross(d, nrm), unit_or(cross(d, up), right));

	vec3 W = P + nrm * lift_base;
	vec3 to_cam = W - CAMERA_POSITION_WORLD;
	float r = max(length(to_cam), 0.15);
	vec3 f = unit_or(to_cam, vec3(0.0, 0.0, 1.0));
	float graze = 1.0 - abs(dot(nrm, f));
	W -= f * (r * (depth_pull + depth_graze * graze) + lift_base * 2.0);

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

	float focal = max(res.y, 1.0) * 0.5 * abs(PROJECTION_MATRIX[1][1]);

	bool floor_lvl = (P.y < 0.06 && abs(d.y) < 0.1);
	vec3 dir;
	float den;
	float fade = 1.0;
	float hw;

	float span = max(fog_span, 1.0);
	float dep = clamp(z / 18.0, 0.0, 1.0);
	float taper = 0.94 - 0.10 * dep;
	float k = 0.8;
	float wB = width_px * k * taper * width_scale;
	float gk = 1.2;
	float core_px = max(wB * 0.5, min_core_px);
	float quad_px = max(wB * (1.0 + glow_amount * gk) * 0.5 + 0.75, core_px + 0.9);

	if (floor_lvl && kind < 0.5) {
		dir = ns;
		den = focal / r;
		hw = 0.0;
		fade = 0.0;
	} else if (floor_lvl) {
		dir = pv;
		float cp = abs(dot(pv, ns));
		den = (focal / r) * max(cp, 0.35);
		hw = min(quad_px / den, hw_cap);
		fade = smoothstep(0.10, 0.35, cp);
	} else {
		dir = ns;
		den = (focal / r) * max(dot(dir, ns), 0.05);
		hw = quad_px / den;
	}
	if (debug_flat > 0.5) { hw = 0.02; }

	v_real_px = max(hw * den, 1e-3);
	v_hw = hw;
	v_core_px = min(core_px, v_real_px * 0.8);
	v_side = side;
	v_cc = mix(core_col, hot_col, (1.0 - dep) * 0.4);
	v_a = (1.0 - cue * 0.6 * clamp(z / span, 0.0, 1.0)) * fade;
	v_halo = glow_amount * 0.04;
	if (kind > 0.5) { v_halo = glow_amount * 0.10; }
	if (kind < 0.5) { v_a = v_a * inner * 0.85; }

	VERTEX = W + dir * (side * hw);
	NORMAL = nrm;
}

void fragment() {
	if (debug_view > 0.5) {
		float val = (debug_view < 1.5) ? clamp(v_real_px / 8.0, 0.0, 1.0) : clamp(v_hw / 0.1, 0.0, 1.0);
		ALBEDO = vec3(val);
		ALPHA = 1.0;
	} else if (debug_flat > 0.5) {
		ALBEDO = vec3(0.0, 3.0, 0.0);
		ALPHA = 1.0;
	} else {
		float s_px = abs(v_side) * v_real_px;
		float aa = max(fwidth(s_px), 0.35);
		float cov = clamp((v_core_px + aa * 0.5 - s_px) / aa, 0.0, 1.0);
		float h = pow(clamp(1.0 - abs(v_side), 0.0, 1.0), 2.0) * (1.0 - cov);
		vec3 col = v_cc * (cov * v_a) + glow_col * (h * v_halo * v_a);
		col = min(col * gain, vec3(col_ceil));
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
