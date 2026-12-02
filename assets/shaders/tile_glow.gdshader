shader_type canvas_item;

uniform bool is_dora = false;
uniform bool is_hovered = false;
uniform bool is_riichi_choice = false;
uniform bool is_dimmed = false;
uniform vec4 glow_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);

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

	// Crisp rounded white border on hover (or amber outline for selectable Riichi choice)
	if ((is_hovered || is_riichi_choice) && tex.a > 0.5) {
		vec2 r_outer = vec2(0.068, 0.049);
		vec2 r_inner = vec2(0.084, 0.060);
		float edge_outer = 0.0;
		float edge_inner = 0.0;
		for (int i = 0; i < 12; i++) {
			float ang = float(i) * 0.52359878;
			vec2 dir = vec2(cos(ang), sin(ang));
			vec2 uo = UV + dir * r_outer;
			float ao = (uo.x < 0.0 || uo.x > 1.0 || uo.y < 0.0 || uo.y > 1.0) ? 0.0 : texture(TEXTURE, uo).a;
			edge_outer += step(ao, 0.5);
			vec2 ui = UV + dir * r_inner;
			float ai = (ui.x < 0.0 || ui.x > 1.0 || ui.y < 0.0 || ui.y > 1.0) ? 0.0 : texture(TEXTURE, ui).a;
			edge_inner += step(ai, 0.5);
		}
		if (edge_outer > 0.0) {
			vec4 edge_col = is_hovered ? glow_color : vec4(1.0, 0.72, 0.3, 1.0);
			col.rgb = edge_col.rgb;
		} else if (edge_inner > 0.0 && is_hovered) {
			// Crisp thin inner contrast seam so the pure white frame pops on bright ivory tiles too
			col.rgb *= 0.66;
		} else if (is_hovered) {
			col.rgb = min(col.rgb + vec3(0.04), vec3(1.0));
		}
	}

	if (is_dimmed) {
		col.rgb *= 0.48;
	}

	COLOR = col * COLOR;
}
