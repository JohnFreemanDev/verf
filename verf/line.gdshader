// verf line v21 · AA
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, world_vertex_coords;

uniform vec2 res = vec2(2560.0, 1440.0);
uniform float focal_px = 1028.0;
uniform float width_px = 3.2;
uniform float detail_k = 0.63;
uniform float inner = 0.59;
uniform float cue = 0.52;
uniform float fog_span = 17.0;
uniform float strength = 1.15;
uniform vec3 line_col = vec3(1.0, 0.1, 0.15);
uniform vec3 halo_col = vec3(1.0, 0.0, 0.2);
uniform float halo_amount = 0.0;
uniform float aa_scale = 1.4;
uniform float debug_flat = 0.0;
uniform float density_comp = 1.0;

varying float v_a;
varying float v_side;
varying float v_core;
varying float v_cov;

void vertex() {
	vec3 P = VERTEX;
	vec3 nrm = NORMAL;
	float nl = length(nrm);
	if (nl > 1e-6) {
		nrm = nrm / nl;
	} else {
		nrm = vec3(0.0, 1.0, 0.0);
	}

	float mag = abs(UV.y);
	float side = UV.y >= 0.0 ? 1.0 : -1.0;
	float kind = mag > 0.75 ? 1.0 : 0.0;

	vec3 d = TANGENT.xyz;
	float dl = length(d);
	if (dl > 1e-6) {
		d = d / dl;
	} else {
		d = vec3(1.0, 0.0, 0.0);
	}

	vec3 to_cam = CAMERA_POSITION_WORLD - P;
	vec3 fwd = -to_cam;
	float fl = length(fwd);
	if (fl > 1e-6) {
		fwd = fwd / fl;
	} else {
		fwd = vec3(0.0, 0.0, 1.0);
	}
	if (dot(nrm, to_cam) < 0.0) { nrm = -nrm; }

	vec3 pv = cross(d, nrm);
	float pl = length(pv);
	if (pl < 1e-5) {
		pv = cross(d, vec3(0.0, 1.0, 0.0));
		pl = length(pv);
	}
	if (pl < 1e-5) {
		pv = cross(d, vec3(1.0, 0.0, 0.0));
		pl = length(pv);
	}
	if (pl > 1e-6) {
		pv = pv / pl;
	} else {
		pv = vec3(1.0, 0.0, 0.0);
	}

	vec4 vp = VIEW_MATRIX * vec4(P, 1.0);
	float z = max(-vp.z, 0.15);
	float span = max(fog_span, 0.5);
	float zn = z / span;
	float dep = clamp(zn, 0.0, 1.0);

	float taper = 0.72 - 0.28 * dep;
	if (kind > 0.5) { taper = 1.15 - 0.45 * dep; }
	float k = detail_k;
	if (kind > 0.5) { k = 1.0; }

	float core_px = width_px * k * taper * 0.5;
	float quad_px = core_px + 0.75 + halo_amount * core_px * 1.3;

	mat4 VP = PROJECTION_MATRIX * VIEW_MATRIX;
	vec4 c0 = VP * vec4(P, 1.0);
	vec4 c1 = VP * vec4(P + pv * 0.02, 1.0);
	vec4 e1 = VP * vec4(P + d * 0.02, 1.0);
	float w0 = max(abs(c0.w), 1e-4);
	float w1 = max(abs(c1.w), 1e-4);
	float w2 = max(abs(e1.w), 1e-4);
	vec2 sd = (c1.xy / w1 - c0.xy / w0) * res * 0.5 / 0.02;
	vec2 dr = (e1.xy / w2 - c0.xy / w0) * res * 0.5;
	float dL = length(dr);
	if (dL > 1e-4) {
		dr = dr / dL;
	} else {
		dr = vec2(1.0, 0.0);
	}
	float den = abs(dot(sd, vec2(-dr.y, dr.x)));
	float lz = abs(dot(pv, fwd));
	float kcap = 1.0;
	if (lz > 1e-3) { kcap = 0.012 / lz; }
	float hw = clamp(min(quad_px / max(den, 1e-3), kcap), 0.00005, 0.06);

	if (debug_flat > 0.5) { hw = 0.02; }

	float real_px = hw * den;
	v_core = clamp(core_px / max(real_px, 0.35), 0.0, 1.0);
	v_cov = clamp(real_px / 0.6, 0.0, 1.0);
	v_side = side;

	VERTEX = P + pv * (side * hw) + nrm * 0.0008;
	NORMAL = nrm;

	float zr = max(z - 2.0, 0.0) / 7.0;
	float dens = 1.0 / (1.0 + zr * zr * density_comp);
	float art = 1.0 / (1.0 + cue * 4.0 * zn * zn);
	float br = dens * art;
	if (kind > 0.5) {
		v_a = br;
	} else {
		v_a = br * inner * 0.9 / (1.0 + 2.0 * dep);
	}
	if (debug_flat > 0.5) {
		v_a = 1.0;
		v_core = 1.0;
		v_cov = 1.0;
	}
}

void fragment() {
	if (debug_flat > 0.5) {
		ALBEDO = vec3(0.0, 3.0, 0.0);
		ALPHA = 1.0;
	} else {
		float s = abs(v_side);
		float aa = fwidth(s) * aa_scale + 0.02;
		float core = 1.0 - smoothstep(v_core - aa, v_core + aa, s);
		float halo = pow(max(0.0, 1.0 - s), 2.0) * (1.0 - core);
		vec3 col = line_col * (core * strength * v_a)
			+ halo_col * (halo * halo_amount * strength * v_a * 0.3);
		ALBEDO = col * v_cov;
		ALPHA = 1.0;
	}
}
