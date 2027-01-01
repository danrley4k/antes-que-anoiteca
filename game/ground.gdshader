shader_type spatial;
render_mode diffuse_burley;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap, repeat_enable;
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float g = texture(grain, UV).r;
	float big = texture(grain, UV * 0.13).r;
	// superfície molhada perto da água (COLOR.a)
	float wet = COLOR.a;
	ALBEDO = COLOR.rgb * (0.55 + g * 0.65 + big * 0.35) * mix(1.0, 0.6, wet);
	NORMAL_MAP = texture(relief, UV * 1.3).rgb;
	NORMAL_MAP_DEPTH = 1.1;
	ROUGHNESS = mix(0.95, 0.18, wet);
	SPECULAR = mix(0.15, 0.6, wet);
	// sombra nos vãos
	AO = clamp(0.35 + g, 0.0, 1.0);
	AO_LIGHT_AFFECT = 0.5;
	// luz da água no fundo e na beira
	float under = smoothstep(-0.18, -0.4, wpos.y);
	vec2 p = wpos.xz * 2.2;
	float c = sin(p.x + sin(p.y * 0.8 + TIME * 1.4)) + sin(p.y * 1.2 + sin(p.x * 0.7 - TIME));
	EMISSION = vec3(0.55, 0.75, 0.6) * pow(max(0.0, 1.0 - abs(c)), 4.0) * under * 0.45;
}
