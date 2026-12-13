// Contorno de caricatura (técnica "casco invertido").
// Se usa como next_pass de cada material: lo asigna danos_camioneta.gd si estilo_toon = true.
shader_type spatial;
render_mode cull_front, unshaded, depth_draw_opaque;

uniform vec4 color_contorno : source_color = vec4(0.08, 0.05, 0.04, 1.0);
uniform float grosor = 0.012;

void vertex() {
	VERTEX += NORMAL * grosor;
}

void fragment() {
	ALBEDO = color_contorno.rgb;
}
