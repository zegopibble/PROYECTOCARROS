// Pelaje de caricatura para las skins de los personajes.
// Sombreado cel (toon) + vetas de pelo con ruido estirado sobre las UV + borde de luz.
// Lo crea character_skin_controller.gd para las ranuras de SkinData.ranuras_peludas.
shader_type spatial;
render_mode diffuse_toon, specular_toon;

uniform vec4 color : source_color = vec4(0.25, 0.26, 0.28, 1.0);
uniform float intensidad_pelaje : hint_range(0.0, 1.0) = 0.5;
uniform float escala_pelo = 9.0;
uniform float borde_luz : hint_range(0.0, 1.0) = 0.35;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float ruido(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	// vetas: ruido muy estirado en V (dirección del pelo) + un poco de grano fino
	vec2 p = UV * escala_pelo;
	float vetas = ruido(p * vec2(6.0, 0.8)) * 0.65 + ruido(p * 3.1 + 11.0) * 0.35;
	float factor = mix(1.0, 0.72 + 0.5 * vetas, intensidad_pelaje);
	ALBEDO = color.rgb * factor;
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
	RIM = borde_luz;
	RIM_TINT = 0.6;
}
