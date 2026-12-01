shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

uniform float focal = 514.0;
uniform float core_px = 1.6;
uniform float core_frac = 0.30;
uniform float detail_frac = 0.63;
uniform float max_half = 0.05;

void vertex() {
	float z = max(-(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z, 0.05);
	float base = max(UV2.x, 1e-6);
	bool strong = UV.x > 0.5;
	float span = strong ? (2.0 * core_frac) : 2.0;
	float want_px = strong ? core_px : (core_px * detail_frac);
	float want = min(want_px * z / max(span * focal, 1.0), max_half);
	float k = clamp(want / base, 0.05, 14.0);
	VERTEX += normalize(NORMAL) * (base * (k - 1.0) * UV.y);
}

void fragment() {
	ALBEDO = vec3(0.0);
	EMISSION = COLOR.rgb * COLOR.a;
}