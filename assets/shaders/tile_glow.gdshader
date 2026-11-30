shader_type canvas_item;

uniform bool is_dora = false;
uniform bool is_hovered = false;
uniform bool is_riichi_choice = false;
uniform bool is_dimmed = false;
uniform vec4 glow_color : source_color = vec4(0.22, 0.91, 1.0, 1.0);

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	vec4 col = tex;

	// Subtle diagonal golden shimmer for Dora / Red-5 tiles
	if (is_dora && tex.a > 0.5) {
		float sweep = fract(TIME * 0.45);
		float band = abs((UV.x + UV.y * 0.65) - (sweep * 2.2 - 0.3));
		float shine = step(band, 0.08) * 0.28;
		col.rgb += vec3(1.0, 0.88, 0.45) * shine;
	}

	// Bright pixel outline when hovered or selectable for Riichi
	if ((is_hovered || is_riichi_choice) && tex.a > 0.5) {
		vec2 px = TEXTURE_PIXEL_SIZE;
		float edge = 0.0;
		edge += step(texture(TEXTURE, UV + vec2(px.x, 0.0)).a, 0.5);
		edge += step(texture(TEXTURE, UV - vec2(px.x, 0.0)).a, 0.5);
		edge += step(texture(TEXTURE, UV + vec2(0.0, px.y)).a, 0.5);
		edge += step(texture(TEXTURE, UV - vec2(0.0, px.y)).a, 0.5);
		if (edge > 0.0) {
			vec4 edge_col = is_riichi_choice ? vec4(1.0, 0.72, 0.3, 1.0) : glow_color;
			col.rgb = mix(col.rgb, edge_col.rgb, 0.92);
		} else if (is_hovered) {
			col.rgb += vec3(0.06, 0.12, 0.14);
		}
	}

	if (is_dimmed) {
		col.rgb *= 0.48;
	}

	COLOR = col * COLOR;
}
