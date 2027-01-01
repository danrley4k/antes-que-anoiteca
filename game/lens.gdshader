shader_type canvas_item;
// contorno, cor de cinema, vinheta e gotas na lente
uniform sampler2D screen : hint_screen_texture, filter_linear;
float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5); }
void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 px = SCREEN_PIXEL_SIZE;
	float asp = px.y / px.x;
	float drop = 0.0;
	vec2 grid = vec2(7.0 * asp, 7.0);
	vec2 cell = floor(uv * grid);
	float h = hash(cell);
	vec2 d = fract(uv * grid) - vec2(0.3 + hash(cell + 3.0) * 0.4, 0.3 + hash(cell + 7.0) * 0.4);
	float edge = smoothstep(0.25, 0.75, length(uv - 0.5)); // só nas bordas da tela
	float life = fract(TIME * 0.06 + hash(cell + 11.0));
	float r = 0.08 + hash(cell + 5.0) * 0.12;
	if (h > 0.86 && edge > 0.1) {
		drop = smoothstep(r, r * 0.6, length(d)) * smoothstep(1.0, 0.6, life) * edge;
		uv -= d / grid * drop * 0.9;
	}
	vec3 c = textureLod(screen, uv, 0.0).rgb;
	vec3 l = vec3(0.3, 0.59, 0.11);
	float here = dot(c, l);
	float gx = dot(textureLod(screen, uv + vec2(px.x, 0.0), 0.0).rgb - textureLod(screen, uv - vec2(px.x, 0.0), 0.0).rgb, l);
	float gy = dot(textureLod(screen, uv + vec2(0.0, px.y), 0.0).rgb - textureLod(screen, uv - vec2(0.0, px.y), 0.0).rgb, l);
	c *= 1.0 - smoothstep(0.25, 0.9, length(vec2(gx, gy))) * 0.28;
	// sombras azuladas, luzes quentes
	c *= mix(vec3(0.86, 0.98, 1.14), vec3(1.08, 1.01, 0.9), smoothstep(0.1, 0.75, here));
	c = mix(c, c * c * (3.0 - 2.0 * c), 0.3);
	c += drop * 0.12;
	c *= 1.0 - smoothstep(0.35, 0.85, length(SCREEN_UV - 0.5)) * 0.45;
	COLOR = vec4(c, 1.0);
}
