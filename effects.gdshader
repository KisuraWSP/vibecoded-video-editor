shader_type canvas_item;
render_mode unshaded;

uniform float radius = 0.0;
uniform float brightness = 0.0;
uniform float contrast = 1.0;
uniform float saturation = 1.0;

varying float opacity;

void vertex() {
	opacity = COLOR.a;
}

// Blur at a mip level matched to the radius, with a soft 5x5 kernel.
// Accumulate premultiplied colours so transparent edges don't turn black.
vec4 blur_sample(sampler2D tex, vec2 uv, vec2 texel) {
	float lod = max(0.0, log2(max(radius, 1.0)) - 1.0);
	vec2 step_uv = texel * radius * 0.5;
	vec4 sum = vec4(0.0);
	float total = 0.0;
	for (int y = -2; y <= 2; y++) {
		for (int x = -2; x <= 2; x++) {
			vec2 offset = vec2(float(x), float(y));
			float weight = exp(-0.5 * dot(offset, offset));
			vec4 tap = textureLod(tex, uv + offset * step_uv, lod);
			sum += vec4(tap.rgb * tap.a, tap.a) * weight;
			total += weight;
		}
	}
	return vec4(sum.rgb / max(sum.a, 0.00001), sum.a / total);
}

void fragment() {
	vec4 pixel = COLOR;
	if (radius > 0.001) {
		pixel = blur_sample(TEXTURE, UV, TEXTURE_PIXEL_SIZE);
		pixel.a *= opacity;
	}
	float grey = dot(pixel.rgb, vec3(0.2126, 0.7152, 0.0722));
	vec3 rgb = mix(vec3(grey), pixel.rgb, saturation);
	rgb = (rgb - 0.5) * contrast + 0.5 + brightness;
	COLOR = vec4(clamp(rgb, 0.0, 1.0), pixel.a);
}
