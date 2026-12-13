class_name SkinData
extends Resource
## Una "skin" del personaje base de ¡Tres Monos al Volante! (estilo Overcooked):
## mismo esqueleto y animaciones para todos; cambia colores/materiales por ranura,
## qué rasgos de especie se ven y qué accesorios lleva en los sockets.
##
## Las RANURAS son los nombres de los materiales en Blender
## (Skin_Primario, Skin_Secundario, Skin_Hocico, Skin_Antifaz, Skin_Nariz, Skin_Patas,
##  Skin_Oreja_Interior, Skin_Cola_A, Skin_Cola_B, Ojo_Blanco, Ojo_Pupila, Boca_Interior, Lengua).

@export var nombre := "Skin"
@export var especie := "mono"

@export_group("Materiales")
## Ranura -> Color. Se genera un material cel-shaded (o de pelaje, ver abajo).
@export var colores: Dictionary = {}
## Ranura -> Material. Si una ranura está aquí, se usa este material tal cual (prioridad sobre colores).
@export var materiales: Dictionary = {}
## Ranuras que usan el shader de pelaje (vetas de pelo + borde de luz) en lugar del liso.
@export var ranuras_peludas: PackedStringArray = []
@export_range(0.0, 1.0) var intensidad_pelaje := 0.5

@export_group("Rasgos de especie")
## Mallas que esta skin enciende (p. ej. Orejas_Mapache, Cola_Mapache).
@export var mallas_visibles: PackedStringArray = []
## Mallas que esta skin apaga (p. ej. Orejas_Mono).
@export var mallas_ocultas: PackedStringArray = []

@export_group("Accesorios")
## Socket ("Socket_Sombrero", "Socket_Cara", "Socket_Torso", "Socket_Cola") -> PackedScene.
@export var accesorios: Dictionary = {}
