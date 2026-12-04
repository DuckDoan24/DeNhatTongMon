shader_type canvas_item;
uniform vec4 outline_color : source_color = vec4(0.75, 0.22, 0.17, 1.0);
uniform float width = 2.0;

void fragment() {
	vec2 px = TEXTURE_PIXEL_SIZE * width;
	vec4 c = texture(TEXTURE, UV);
	float n = 0.0;
	n = max(n, texture(TEXTURE, UV + vec2( px.x, 0.0)).a);
	n = max(n, texture(TEXTURE, UV + vec2(-px.x, 0.0)).a);
	n = max(n, texture(TEXTURE, UV + vec2(0.0,  px.y)).a);
	n = max(n, texture(TEXTURE, UV + vec2(0.0, -px.y)).a);
	COLOR = mix(vec4(outline_color.rgb, n), c, c.a);
}