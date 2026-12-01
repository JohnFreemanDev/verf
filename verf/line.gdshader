// verf line v12 · TEST
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, world_vertex_coords, shadows_disabled, specular_disabled;

uniform vec2 res = vec2(2560.0, 1440.0);
uniform float width_px = 3.2;
uniform float detail_k = 0.63;
uniform float inner = 0.59;
uniform float cue = 0.52;
uniform float fog_span = 17.0;
uniform float strength = 1.15;
uniform vec3 line_col = vec3(1.0, 0.1, 0.15);
uniform float debug_flat = 1.0;

varying float v_a;

void vertex() {
	vec3 wA = VERTEX;
	float t = UV.x;
	float side = UV.y;
	vec3 nrm = NORMAL;
	float nl = length(nrm);
	vec3 tg = vec3(1.0, 0.0, 0.0);
	float tl = 0.0;
	vec3 wB = vec3(0.0);
	float kind = 0.0;
	vec3 P = vec3(0.0);
	vec4 vp = vec4(0.0);
	float z = 1.0;
	vec3 to_cam = vec3(0.0);
	vec3 dv = vec3(0.0);
	float dl = 0.0;
	vec3 d = vec3(1.0, 0.0, 0.0);
	vec3 lat = vec3(1.0, 0.0, 0.0);
	float ll = 0.0;
	float focal = 1.0;
	float k = 1.0;
	float hw = 0.01;
	float fade = 1.0;

	if (nl > 1e-6) {
		nrm = nrm / nl;
	} else {
		nrm = vec3(0.0, 1.0, 0.0);
	}

	if (debug_flat > 0.5) {
		tg = cross(nrm, vec3(0.0, 1.0, 0.0));
		tl = length(tg);
		if (tl < 1e-6) {
			tg = cross(nrm, vec3(1.0, 0.0, 0.0));
			tl = length(tg);
		}
		if (tl > 1e-6) {
			tg = tg / tl;
		} else {
			tg = vec3(1.0, 0.0, 0.0);
		}
		VERTEX = wA + nrm * (0.012 + 0.02 * side) + tg * (0.06 * t);
		NORMAL = nrm;
		v_a = 1.0;
	} else {
		wB = (MODEL_MATRIX * vec4(CUSTOM0.xyz, 1.0)).xyz;
		kind = CUSTOM0.w;
		P = mix(wA, wB, t);
		vp = VIEW_MATRIX * vec4(P, 1.0);
		z = max(-vp.z, 0.15);
		to_cam = CAMERA_POSITION_WORLD - P;
		dv = wB - wA;
		dl = length(dv);
		if (dl > 1e-7) { d = dv / dl; }
		lat = cross(d, to_cam);
		ll = length(lat);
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
		focal = max(res.y * 0.5 * PROJECTION_MATRIX[1][1], 1.0);
		k = detail_k;
		if (kind > 0.5) { k = 1.0; }
		hw = clamp(width_px * k * 0.5 * z / focal, 0.0002, 0.08);
		VERTEX = P + nrm * (0.004 + hw * 0.85) + lat * (side * hw);
		NORMAL = nrm;
		fade = 1.0 - cue * 0.8 * clamp(z / max(fog_span, 0.5), 0.0, 1.0);
		if (kind > 0.5) {
			v_a = fade;
		} else {
			v_a = fade * inner * 0.9;
		}
	}
}

void fragment() {
	ALBEDO = vec3(0.0);
	if (debug_flat > 0.5) {
		EMISSION = vec3(0.0, 4.0, 0.0);
	} else {
		EMISSION = line_col * strength * v_a;
	}
	ALPHA = 1.0;
}
