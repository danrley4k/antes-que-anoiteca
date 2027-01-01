shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_opaque;
uniform sampler2D waves : hint_normal, repeat_enable, filter_linear_mipmap;
void fragment() {
	vec2 uv = UV * vec2(1.0, 1.0);
	vec3 a = texture(waves, uv * 0.9 + vec2(0.0, -TIME * 0.09)).rgb;
	vec3 b = texture(waves, uv * 1.7 + vec2(0.03 * TIME, -TIME * 0.15)).rgb;
	NORMAL_MAP = (a + b) * 0.5;
	NORMAL_MAP_DEPTH = 0.7;
	float edge = smoothstep(0.0, 0.25, UV.x) * smoothstep(1.0, 0.75, UV.x);
	ALBEDO = mix(vec3(0.55, 0.62, 0.45), vec3(0.08, 0.28, 0.25), edge);
	ALPHA = mix(0.35, 0.78, edge);
	float glint = pow(max(0.0, a.r + b.g - 1.05), 2.0);
	EMISSION = vec3(1.0, 0.9, 0.65) * glint * 5.0;
	ROUGHNESS = 0.05;
	METALLIC = 0.1;
	SPECULAR = 0.7;
}
