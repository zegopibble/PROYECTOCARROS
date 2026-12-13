class_name DedosMano
extends SkeletonModifier3D
## Mueve los 10 dedos (5 por mano, 2 falanges cada uno) para gestos y emotes:
##   abierta, relajada, puno, agarrar, senalar, pulgar_arriba, paz, rock, ok, saludo
## Lo agrega character_skin_controller.gd; úsalo con personaje.set_gesto_mano("L"/"R"/"ambas", "paz").

const DEDOS := ["Pulgar", "Indice", "Medio", "Anular", "Menique"]
## Gesto -> qué tan cerrado va cada dedo (0 abierto … 1 cerrado), en orden pulgar…meñique.
const GESTOS := {
	"abierta": [0.0, 0.0, 0.0, 0.0, 0.0],
	"relajada": [0.15, 0.2, 0.25, 0.3, 0.35],
	"puno": [0.75, 1.0, 1.0, 1.0, 1.0],
	"agarrar": [0.6, 0.85, 0.9, 0.9, 0.85],
	"senalar": [0.75, 0.0, 1.0, 1.0, 1.0],
	"pulgar_arriba": [0.0, 1.0, 1.0, 1.0, 1.0],
	"paz": [0.75, 0.0, 0.0, 1.0, 1.0],
	"rock": [0.5, 0.0, 1.0, 1.0, 0.0],
	"ok": [0.6, 0.65, 0.05, 0.05, 0.05],
	"saludo": [0.0, 0.0, 0.0, 0.0, 0.0],
}
## Gesto -> separación de cada dedo (grados, + hacia el meñique).
const SEPARACION := {
	"abierta": [-6.0, -6.0, 0.0, 6.0, 12.0],
	"saludo": [-14.0, -10.0, 0.0, 10.0, 20.0],
	"paz": [0.0, -12.0, 12.0, 0.0, 0.0],
	"rock": [0.0, -6.0, 0.0, 0.0, 10.0],
}

## Grados que se dobla cada falange con el dedo cerrado del todo.
@export var doblez_1 := 80.0
@export var doblez_2 := 95.0
## El pulgar se dobla menos.
@export var factor_pulgar := 0.7
## Qué tan rápido cambian de gesto.
@export var velocidad := 14.0

var gesto := {"L": "relajada", "R": "relajada"}
var _cierre := {"L": [0.0, 0.0, 0.0, 0.0, 0.0], "R": [0.0, 0.0, 0.0, 0.0, 0.0]}
var _cierre_obj := {"L": [0.0, 0.0, 0.0, 0.0, 0.0], "R": [0.0, 0.0, 0.0, 0.0, 0.0]}
var _sep := {"L": [0.0, 0.0, 0.0, 0.0, 0.0], "R": [0.0, 0.0, 0.0, 0.0, 0.0]}
var _sep_obj := {"L": [0.0, 0.0, 0.0, 0.0, 0.0], "R": [0.0, 0.0, 0.0, 0.0, 0.0]}
var _datos := {}   # "L"/"R" -> [{i1, i2, rot1, rot2, eje1, eje2, eje_sep1}] por dedo
var _listo := false


func _ready() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	for lado in ["L", "R"]:
		var s := 1.0 if lado == "L" else -1.0
		var palma := Vector3(-s, 0, 0)   # en reposo la palma mira hacia el cuerpo
		var lista := []
		for d in DEDOS:
			var i1 := sk.find_bone("Dedo_%s_1_%s" % [d, lado])
			var i2 := sk.find_bone("Dedo_%s_2_%s" % [d, lado])
			if i1 < 0 or i2 < 0:
				push_warning("DedosMano: faltan huesos de dedos (%s %s)" % [d, lado])
				return
			var g1 := sk.get_bone_global_rest(i1)
			var g2 := sk.get_bone_global_rest(i2)
			var dir := (g2.origin - g1.origin).normalized()
			var eje_doblez := dir.cross(palma).normalized()
			lista.append({
				"i1": i1, "i2": i2,
				"rot1": sk.get_bone_rest(i1).basis.get_rotation_quaternion(),
				"rot2": sk.get_bone_rest(i2).basis.get_rotation_quaternion(),
				"eje1": (g1.basis.inverse() * eje_doblez).normalized(),
				"eje2": (g2.basis.inverse() * eje_doblez).normalized(),
				"sep1": (g1.basis.inverse() * palma).normalized(),
			})
		_datos[lado] = lista
	_listo = true
	set_gesto("ambas", "relajada")


## Pone un gesto en una mano ("L", "R") o en las dos ("ambas").
func set_gesto(lado: String, nombre: String) -> void:
	if not GESTOS.has(nombre):
		push_warning("Gesto desconocido: %s" % nombre)
		return
	for l in (["L", "R"] if lado == "ambas" else [lado]):
		gesto[l] = nombre
		_cierre_obj[l] = (GESTOS[nombre] as Array).duplicate()
		_sep_obj[l] = (SEPARACION.get(nombre, [0.0, 0.0, 0.0, 0.0, 0.0]) as Array).duplicate()


## Control fino: cierre de cada dedo (0..1), pulgar…meñique.
func set_cierre(lado: String, valores: Array) -> void:
	for l in (["L", "R"] if lado == "ambas" else [lado]):
		_cierre_obj[l] = valores.duplicate()


func _process_modification_with_delta(delta: float) -> void:
	if not _listo:
		return
	var sk := get_skeleton()
	var t := 1.0 - exp(-velocidad * delta)
	for lado in _datos:
		var lista: Array = _datos[lado]
		for k in lista.size():
			_cierre[lado][k] = lerpf(_cierre[lado][k], _cierre_obj[lado][k], t)
			_sep[lado][k] = lerpf(_sep[lado][k], _sep_obj[lado][k], t)
			var d: Dictionary = lista[k]
			var f := factor_pulgar if k == 0 else 1.0
			var c: float = _cierre[lado][k] * f
			var sep := deg_to_rad(_sep[lado][k]) * (1.0 if lado == "L" else -1.0)
			var q1: Quaternion = d.rot1 * Quaternion(d.sep1, sep) * Quaternion(d.eje1, deg_to_rad(doblez_1) * c)
			var q2: Quaternion = d.rot2 * Quaternion(d.eje2, deg_to_rad(doblez_2) * c)
			sk.set_bone_pose_rotation(d.i1, q1)
			sk.set_bone_pose_rotation(d.i2, q2)
