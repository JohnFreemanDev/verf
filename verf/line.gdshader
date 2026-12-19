// verf line v44 · v30 geometry + ridge mute + deck-detail mute + sum ceiling
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, world_vertex_coords;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float gamma_add = 1.0;
uniform float sum_ceil = 1.35;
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

varying float v_side;
varying float v_core_px;
varying float v_real_px;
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

vec3 to_lin(vec3 c) { return vec3(ch2l(c.r), ch2l(c.g), ch2l(c.b)); }
vec3 to_gam(vec3 c) { return vec3(l2ch(c.r), l2ch(c.g), l2ch(c.b)); }

void vertex() {
	vec3 P = VERTEX;
	vec3 nrm = NORMAL;
	float nl = length(nrm);
	if (nl > 1e-6) { nrm = nrm / nl; } else { nrm = vec3(0.0, 1.0, 0.0); }
	if (dot(nrm, CAMERA_POSITION_WORLD - P) < 0.0) { nrm = -nrm; }

	float mag = abs(UV.y);
	float side = UV.y >= 0.0 ? 1.0 : -1.0;
	float kind = mag > 0.75 ? 1.0 : 0.0;

	vec3 d = TANGENT.xyz;
	float dl = length(d);
	if (dl > 1e-6) { d = d / dl; } else { d = vec3(1.0, 0.0, 0.0); }

	if (abs(d.y) < 0.5 && P.y < 0.08) {
		nrm = vec3(0.0, 1.0, 0.0);
		if (dot(nrm, CAMERA_POSITION_WORLD - P) < 0.0) { nrm = -nrm; }
	}
	vec3 to_cam = CAMERA_POSITION_WORLD - P;
	vec3 fwd = -to_cam;
	float fl = length(fwd);
	if (fl > 1e-6) { fwd = fwd / fl; } else { fwd = vec3(0.0, 0.0, 1.0); }

	vec3 pv = cross(d, nrm);
	float pl = length(pv);
	if (pl < 1e-5) { pv = cross(d, vec3(0.0, 1.0, 0.0)); pl = length(pv); }
	if (pl < 1e-5) { pv = cross(d, vec3(1.0, 0.0, 0.0)); pl = length(pv); }
	if (pl > 1e-6) { pv = pv / pl; } else { pv = vec3(1.0, 0.0, 0.0); }

	vec4 vp = VIEW_MATRIX * vec4(P, 1.0);
	float z = max(-vp.z, 0.15);
	float span = max(fog_span, 1.0);
	float dep = clamp(z / 18.0, 0.0, 1.0);

	float taper = 0.72 - 0.28 * dep;
	if (kind > 0.5) { taper = 0.85 - 0.30 * dep; }
	float k = detail_k;
	if (kind > 0.5) { k = 1.0; }

	float wB = width_px * k * taper;
	float gk = 1.2;
	if (kind > 0.5) { gk = 2.6; }
	float core_px = wB * 0.5;
	float quad_px = wB * (1.0 + glow_amount * gk) * 0.5 + 0.75;

	mat4 VP = PROJECTION_MATRIX * VIEW_MATRIX;
	vec4 c0 = VP * vec4(P, 1.0);
	vec4 c1 = VP * vec4(P + pv * 0.02, 1.0);
	vec4 e1 = VP * vec4(P + d * 0.5, 1.0);
	float w0 = max(abs(c0.w), 1e-4);
	float w1 = max(abs(c1.w), 1e-4);
	float w2 = max(abs(e1.w), 1e-4);
	vec2 sd = (c1.xy / w1 - c0.xy / w0) * res * 0.5 / 0.02;
	vec2 dr = (e1.xy / w2 - c0.xy / w0) * res * 0.5;
	float dL = length(dr);
	if (dL > 1e-3) { dr = dr / dL; } else { dr = vec2(1.0, 0.0); }
	float den = abs(dot(sd, vec2(-dr.y, dr.x)));
	float lz = abs(dot(pv, fwd));
	float kcap = 1.0;
	if (lz > 1e-3) { kcap = 0.012 / lz; }
	float hw = clamp(min(quad_px / max(den, 1e-3), kcap), 0.00005, 0.06);
	if (debug_flat > 0.5) { hw = 0.02; }

	v_real_px = hw * den;
	v_core_px = core_px;
	v_side = side;
	v_cc = mix(core_col, hot_col, (1.0 - dep) * 0.4);
	v_a = 1.0 - cue * 0.8 * clamp(z / span, 0.0, 1.0);
	v_halo = glow_amount * 0.10;
	if (kind > 0.5) { v_halo = glow_amount * 0.30; }
	if (kind < 0.5) { v_a = v_a * inner * 0.85; }
	if (abs(d.y) < 0.5 && P.y > 0.010 && P.y < 0.075) { v_a = 0.0; }
	if (kind < 0.5 && abs(d.y) < 0.5 && P.y < 0.08) { v_a = 0.0; }

	VERTEX = P + pv * (side * hw) + nrm * 0.006;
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
		vec3 col = v_cc * (cov * v_a) + glow_col * (h * v_halo * v_a);
		if (gamma_add > 0.5) {
			vec3 dl = texture(screen_tex, SCREEN_UV).rgb;
			vec3 dg = to_gam(dl);
			vec3 sum = min(dg + col, vec3(max(sum_ceil, 1.0)));
			ALBEDO = max(to_lin(sum) - dl, vec3(0.0));
		} else {
			ALBEDO = to_lin(col);
		}
		ALPHA = 1.0;
	}
}