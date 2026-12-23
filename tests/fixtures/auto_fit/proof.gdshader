shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform bool source_mode = false;
uniform bool tap_mode = false;
instance uniform vec4 gst_fit_frame = vec4(0.0);
instance uniform vec4 gst_fit_rect = vec4(0.0, 0.0, 1.0, 1.0);
varying vec2 gst_fit_uv;

void vertex() {
	gst_fit_uv = (gst_fit_frame.z > 0.0 && gst_fit_frame.w > 0.0) ? (VERTEX - gst_fit_frame.xy) / gst_fit_frame.zw : UV;
}

vec2 inner_tap(vec2 coord, vec2 gst_texel, vec2 gst_fit_a, vec2 gst_fit_b) {
	return gst_fit_a + gst_fit_b * (coord + gst_texel);
}

vec2 outer_tap(vec2 coord, vec2 gst_texel, vec2 gst_fit_a, vec2 gst_fit_b) {
	return inner_tap(coord, gst_texel, gst_fit_a, gst_fit_b);
}

vec4 inner_sample(sampler2D source, vec2 coord, vec2 gst_texel, vec2 gst_fit_a, vec2 gst_fit_b) {
	vec2 fitted = gst_fit_a + gst_fit_b * coord;
	return texture(source, coord + gst_texel) + vec4(fitted * 0.0, 0.0, 0.0);
}

vec4 outer_sample(sampler2D source, vec2 coord, vec2 gst_texel, vec2 gst_fit_a, vec2 gst_fit_b) {
	return inner_sample(source, coord, gst_texel, gst_fit_a, gst_fit_b);
}

void fragment() {
	vec2 gx = vec2(dFdx(gst_fit_uv.x), dFdy(gst_fit_uv.x));
	vec2 gy = vec2(dFdx(gst_fit_uv.y), dFdy(gst_fit_uv.y));
	vec2 ux = vec2(dFdx(UV.x), dFdy(UV.x));
	vec2 uy = vec2(dFdx(UV.y), dFdy(UV.y));
	vec2 gst_fit_m = vec2(dot(gx, ux) / max(dot(ux, ux), 1e-20), dot(gy, uy) / max(dot(uy, uy), 1e-20));
	vec2 gst_fit_t = mix(gst_fit_uv, vec2(1.0) - gst_fit_uv, lessThan(gst_fit_m, vec2(0.0)));
	vec2 gst_fit_b = (gst_fit_frame.z > 0.0 && gst_fit_frame.w > 0.0) ? abs(gst_fit_m) / gst_fit_rect.zw : vec2(1.0);
	vec2 gst_fit_a = (gst_fit_frame.z > 0.0 && gst_fit_frame.w > 0.0) ? (gst_fit_t - gst_fit_rect.xy) / gst_fit_rect.zw - gst_fit_b * UV : vec2(0.0);
	vec2 coord = gst_fit_a + gst_fit_b * UV;
	vec2 tap = outer_tap(UV, TEXTURE_PIXEL_SIZE, gst_fit_a, gst_fit_b);
	COLOR = source_mode ? texture(TEXTURE, UV) : (tap_mode ? outer_sample(TEXTURE, UV, TEXTURE_PIXEL_SIZE, gst_fit_a, gst_fit_b) : vec4(coord, tap.x - coord.x, texture(TEXTURE, UV).a));
}
