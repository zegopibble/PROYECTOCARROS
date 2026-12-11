// Suelo de cuadrícula para notar la velocidad del coche.
// Dibuja cuadros de "tamano_cuadro" metros con líneas finas, usando la
// posición en el mundo (no hace falta textura ni UV).
shader_type spatial;

uniform vec3 color_a : source_color = vec3(0.35, 0.37, 0.4);
uniform vec3 color_b : source_color = vec3(0.30, 0.32, 0.35);
uniform vec3 color_linea : source_color = vec3(0.9, 0.9, 0.9);
uniform float tamano_cuadro = 4.0;
uniform float grosor_linea = 0.04;

varying vec3 pos_mundo;

void vertex() {
	pos_mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 celda = pos_mundo.xz / tamano_cuadro;
	// Ajedrezado de dos tonos.
	float tablero = mod(floor(celda.x) + floor(celda.y), 2.0);
	vec3 color = mix(color_a, color_b, tablero);
	// Líneas en los bordes de cada cuadro.
	vec2 borde = abs(fract(celda) - 0.5);
	float linea = step(0.5 - grosor_linea, max(borde.x, borde.y));
	ALBEDO = mix(color, color_linea, linea);
	ROUGHNESS = 0.9;
}
