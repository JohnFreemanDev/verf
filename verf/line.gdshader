shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled, specular_disabled;

uniform vec2 res = vec2(2560.0, 1440.0);
uniform float width_px = 3.2;
uniform float halo = 0.0;
uniform float inner = 0.59;
uniform float cue = 0.52;
uniform float fog_span = 17.0;
uniform float strength = 1.15;
uniform vec3 core = vec3(1.0, 0.03, 0.06);
uniform vec3 hot = vec3(1.0, 0.76, 0.80);
uniform vec3 glow = vec3(1.0, 0.0, 0.03);

varying float v_side;
varying float v_core;
varying float v_dep;
varying float v_kind;

void vertex() {
	vec3 A = VERTEX;
	vec3 B = CUSTOM0.xyz;
	float kind = CUSTOM0.w;
	float t = UV.x;
	float side = UV.y;
	vec4 va = MODELVIEW_MATRIX * vec4(A, 1.0);
	vec4 vb = MODELVIEW_MATRIX * vec4(B, 1.0);
	float nz = 0.05;
	if (-va.z < nz && -vb.z < nz) {
		POSITION = vec4(0.0, 0.0, 2.0, 1.0);
		v_side = 0.0;
		v_core = 1.0;
		v_dep = 1.0;
		v_kind = 0.0;
		return;
	}
	if (-va.z < nz) { va = mix(va, vb, (nz + va.z) / (va.z - vb.z)); }
	if (-vb.z < nz) { vb = mix(vb, va, (nz + vb.z) / (vb.z - va.z)); }
	vec4 vm = mix(va, vb, t);
	vec3 dv = vb.xyz - va.xyz;
	float dl = length(dv);
	vec3 ed = dl > 1e-6 ? dv / dl : vec3(1.0, 0.0, 0.0);
	vec3 nv = (MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float nl = length(nv);
	nv = nl > 1e-5 ? nv / nl : vec3(0.0, 1.0, 0.0);
	vec3 pv = cross(ed, nv);
	float pl = length(pv);
	if (pl < 1e-3) {
		vec3 rf = abs(ed.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
		pv = cross(ed, rf);
		pl = length(pv);
	}
	pv = pl > 1e-6 ? pv / pl : vec3(0.0, 1.0, 0.0);
	float dep = clamp(-vm.z / max(fog_span, 0.5), 0.0, 1.0);
	float wB = width_px * (kind > 0.5 ? (1.15 - 0.45 * dep) : (0.72 - 0.28 * dep));
	float halfW = wB * (1.0 + halo * (kind > 0.5 ? 2.6 : 1.2)) * 0.5 + 0.75;
	vec4 c0 = PROJECTION_MATRIX * vm;
	vec4 c1 = PROJECTION_MATRIX * vec4(vm.xyz + pv * 0.02, 1.0);
	vec2 sd = (c1.xy / c1.w - c0.xy / c0.w) * res * 0.5 / 0.02;
	vec4 e0 = PROJECTION_MATRIX * va;
	vec4 e1 = PROJECTION_MATRIX * vb;
	vec2 dr = (e1.xy / e1.w - e0.xy / e0.w) * res * 0.5;
	float dL = length(dr);
	dr = dL > 1e-4 ? dr / dL : vec2(1.0, 0.0);
	float den = abs(dot(sd, vec2(-dr.y, dr.x)));
	float kcap = abs(pv.z) > 1e-3 ? 0.012 / abs(pv.z) : 1.0;
	float k = clamp(min(halfW / max(den, 1e-3), kcap), 0.0002, 0.06);
	vec3 wp = vm.xyz + pv * (k * side) + nv * 0.0006;
	POSITION = PROJECTION_MATRIX * vec4(wp, 1.0);
	v_side = side;
	v_core = clamp((wB * 0.5) / max(k * den, 0.35), 0.0, 1.0);
	v_dep = dep;
	v_kind = kind;
}

void fragment() {
	float aC = v_kind > 0.5 ? 1.0 : inner;
	if (aC < 0.002) { discard; }
	float aH = halo * (v_kind > 0.5 ? 0.30 : 0.10);
	float s = abs(v_side);
	float aa = fwidth(s) * 1.4 + 0.02;
	float cm = 1.0 - smoothstep(v_core - aa, v_core + aa, s);
	float hm = pow(max(0.0, 1.0 - s), 2.0) * (1.0 - cm);
	float br = (1.0 - cue * 0.8 * v_dep) * strength;
	vec3 cc = mix(core, hot, (1.0 - v_dep) * 0.4);
	vec3 col = cc * (cm * aC * br) + glow * (hm * aH * br);
	if (dot(col, vec3(1.0)) < 0.003) { discard; }
	ALBEDO = vec3(0.0);
	EMISSION = col;
	ALPHA = 1.0;
}
