// Vidrio de caricatura para "¡Tres Monos al Volante!".
// - casi transparente de frente y más opaco/reflejante en los bordes (Fresnel)
// - brillo especular fuerte
// - dos rayas diagonales de reflejo que "corren" por el vidrio cuando el coche se mueve
// Lo asigna danos_camioneta.gd a todo lo que en Blender usaba el material TM_Vidrio,
// y también lo usan los fragmentos cuando un cristal se rompe.
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_opaque, specular_schlick_ggx;

uniform vec4 tinte : source_color = vec4(0.70, 0.88, 0.96, 1.0);
uniform vec4 color_borde : source_color = vec4(0.85, 0.95, 1.0, 1.0);
uniform float opacidad : hint_range(0.0, 1.0) = 0.12;
uniform float opacidad_borde : hint_range(0.0, 1.0) = 0.7;
uniform float potencia_fresnel = 3.0;
uniform float intensidad_rayas : hint_range(0.0, 1.0) = 0.55;
uniform float escala_rayas = 0.9;

varying vec3 pos_mundo;

void vertex() {
	pos_mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float fres = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), potencia_fresnel);

	// rayas diagonales: una ancha y una delgada, como en los dibujos animados
	float d = (pos_mundo.x * 0.7 + pos_mundo.y * 1.1 + pos_mundo.z * 0.6) * escala_rayas;
	float f = fract(d);
	float raya = smoothstep(0.00, 0.03, f) * (1.0 - smoothstep(0.10, 0.13, f));
	raya += 0.7 * smoothstep(0.20, 0.215, f) * (1.0 - smoothstep(0.245, 0.26, f));
	raya *= intensidad_rayas;

	vec3 color = mix(tinte.rgb, color_borde.rgb, fres);
	ALBEDO = mix(color, vec3(1.0), raya);
	ALPHA = clamp(mix(opacidad, opacidad_borde, fres) + raya * 0.6, 0.0, 1.0);
	METALLIC = 0.0;
	ROUGHNESS = 0.02;
	SPECULAR = 1.0;
	EMISSION = vec3(raya * 0.35);
	RIM = 0.4;
	RIM_TINT = 0.6;
}
