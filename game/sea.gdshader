shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_opaque;
uniform sampler2D waves : hint_normal, repeat_enable, filter_linear_mipmap;
varying vec3 w;
void vertex() {
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float mar = smoothstep(-102.0, -125.0, w.z);
	VERTEX.y += sin(w.z * 0.35 + TIME * 1.6 + sin(w.x * 0.08) * 2.0) * 0.18 * mar;
}
void fragment() {
	vec2 uv = w.xz * 0.06;
	vec3 a = texture(waves, uv + vec2(0.0, TIME * 0.04)).rgb;
	vec3 b = texture(waves, uv * 2.3 + vec2(TIME * 0.02, TIME * 0.06)).rgb;
	NORMAL_MAP = (a + b) * 0.5;
	NORMAL_MAP_DEPTH = 0.8;
	float fundo = smoothstep(-99.0, -135.0, w.z);
	// espuma na beira e ondas chegando
	float s = w.z + sin(w.x * 0.23 + TIME * 0.5) * 1.1 + sin(w.x * 0.07) * 1.4;
	float beira = smoothstep(-101.0, -98.5, s);
	float onda = pow(max(0.0, sin(s * 0.9 - TIME * 1.7)), 10.0) * smoothstep(-116.0, -101.0, s);
	float espuma = clamp((beira + onda) * (0.2 + a.r * b.g * 2.0), 0.0, 1.0);
	ALBEDO = mix(mix(vec3(0.28, 0.62, 0.55), vec3(0.04, 0.17, 0.27), fundo), vec3(0.95, 0.98, 0.95), espuma);
	ALPHA = max(mix(0.45, 0.97, fundo), espuma);
	ROUGHNESS = mix(0.12, 0.8, espuma);
	METALLIC = 0.1;
}
