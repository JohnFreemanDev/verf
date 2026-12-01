// verf line v19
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
uniform float debug_flat = 0.0;
uniform float density_comp = 1.0;

varying float v_a;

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

	vec4 vp = VIEW_MATRIX * vec4(P, 1.0);
	float z = max(-vp.z, 0.15);
	vec3 to_cam = CAMERA_POSITION_WORLD - P;
	vec3 fwd = -to_cam;
	float fl = length(fwd);
	if (fl > 1e-6) {
		fwd = fwd / fl;
	} else {
		fwd = vec3(0.0, 0.0, 1.0);
	}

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
	if (dot(nrm, to_cam) < 0.0) { nrm = -nrm; }

	float span = max(fog_span, 0.5);
	float zn = z / span;
	float dep = clamp(zn, 0.0, 1.0);

	float taper = 0.72 - 0.28 * dep;
	if (kind > 0.5) { taper = 1.15 - 0.45 * dep; }

	float focal = max(abs(focal_px), 1.0);
	float k = detail_k;
	if (kind > 0.5) { k = 1.0; }
	float hw = width_px * k * taper * 0.5 * z / focal;

	float lz = abs(dot(lat, fwd));
	float kcap = lz > 1e-3 ? 0.012 / lz : 1.0;
	hw = min(hw, kcap);
	hw = clamp(hw, 0.00005, min(0.08, z * 0.004));

	if (debug_flat > 0.5) {
		hw = 0.02;
	}

	VERTEX = P + nrm * (0.004 + hw * 0.85) + lat * (side * hw);
	NORMAL = nrm;

	float zr = max(z - 2.0, 0.0) / 7.0;
	float dens = 1.0 / (1.0 + zr * zr * density_comp);
	float graze = clamp(abs(dot(nrm, fwd)), 0.2, 1.0);
	float phys = dens * (0.5 + 0.5 * graze);
	float art = 1.0 / (1.0 + cue * 4.0 * zn * zn);
	float br = phys * art;

	if (kind > 0.5) {
		v_a = br;
	} else {
		v_a = br * inner * 0.9 / (1.0 + 2.0 * dep);
	}
	if (debug_flat > 0.5) { v_a = 1.0; }
}

void fragment() {
	if (debug_flat > 0.5) {
		ALBEDO = vec3(0.0, 3.0, 0.0);
	} else {
		ALBEDO = line_col * strength * v_a;
	}
	ALPHA = 1.0;
}
