class_name ManosVolante
extends SkeletonModifier3D
## Pone las manos flotantes del conductor sobre el aro del volante (a las 9 y a las 3, vistas
## desde el conductor) y las hace girar con él. Como las manos no tienen brazos, siguen el
## volante completo: si da más de media vuelta, las manos le dan la vuelta también.
## Va como hijo del Skeleton3D del personaje; lo agrega tripulacion.gd.

## Nodo del volante de la camioneta (gira sobre su eje Y local).
@export var volante: Node3D
## Camioneta (con input_volante) y su DanosCamioneta (con giro_visual_volante): de ahí sale el giro
## exacto del volante. Si faltan, se mide del nodo del volante.
@export var camioneta: Node
@export var danos: Node
## Radio del aro donde se agarran las manos (m). 0 = se calcula de la malla.
@export var radio := 0.0
## Giro máximo que siguen las manos (grados).
@export var giro_max_manos := 540.0
## Qué tanto quedan las manos del lado del conductor respecto al aro (m): el grosor del aro
## más el de la mano, para que la sujeten por encima sin atravesarla.
@export var separacion := 0.05
## Qué tan adentro del aro queda el centro de la palma (m): los dedos salen por encima del aro.
@export var adentro := 0.035

var _huesos := {}            # "L"/"R" -> índice del hueso de la mano
var _base_volante: Basis     # orientación del volante sin girar (relativa a su padre)
var _listo := false


func _ready() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	for lado in ["L", "R"]:
		var i := sk.find_bone("Mano_" + lado)
		if i < 0:
			push_warning("ManosVolante: falta el hueso Mano_" + lado)
			return
		_huesos[lado] = i
	if volante:
		_base_volante = volante.transform.basis
		if radio <= 0.0:
			radio = _radio_de_malla()
	_listo = true
	var dm := sk.get_node_or_null("DedosMano")
	if dm:
		dm.set_gesto("ambas", "agarrar")


func _exit_tree() -> void:
	var sk := get_skeleton()
	var dm := sk.get_node_or_null("DedosMano") if sk else null
	if dm:
		dm.set_gesto("ambas", "relajada")


func _radio_de_malla() -> float:
	var r := 0.0
	for mi in volante.find_children("*", "MeshInstance3D", true, false) + ([volante] if volante is MeshInstance3D else []):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		var caja: AABB = volante.global_transform.affine_inverse() * m.global_transform * m.mesh.get_aabb()
		r = maxf(r, maxf(caja.size.x, caja.size.z) * 0.5)
	return r * 0.9 if r > 0.0 else 0.17


func _process_modification_with_delta(_delta: float) -> void:
	if not _listo or volante == null or not is_instance_valid(volante):
		return
	var sk := get_skeleton()
	var a_esqueleto := sk.global_transform.affine_inverse()
	var padre := volante.get_parent_node_3d()
	var base_global: Basis = (padre.global_basis if padre else Basis()) * _base_volante
	var eje := base_global.y.normalized()   # sale del volante hacia el conductor
	var centro := volante.global_position
	var giro := 0.0
	if camioneta and danos and "input_volante" in camioneta and "giro_visual_volante" in danos:
		# A (izquierda, input -1) gira el volante en contra de las manecillas visto desde el conductor
		giro = -float(camioneta.input_volante) * float(danos.giro_visual_volante)
	else:
		var q := (volante.global_basis.orthonormalized() * base_global.orthonormalized().inverse()).get_rotation_quaternion()
		giro = q.get_angle() * (1.0 if q.get_axis().dot(eje) >= 0.0 else -1.0)
	giro = clampf(giro, -deg_to_rad(giro_max_manos), deg_to_rad(giro_max_manos))
	var rot_giro := Basis(eje, giro)
	# "izquierda" y "arriba" del conductor proyectadas en el plano del volante
	var izq := sk.global_basis.x.normalized()
	izq = (izq - eje * izq.dot(eje)).normalized()
	var arriba := eje.cross(izq).normalized()
	if arriba.dot(sk.global_basis.y) < 0.0:
		arriba = -arriba
	for lado in _huesos:
		var s := 1.0 if lado == "L" else -1.0
		var i: int = _huesos[lado]
		# la palma queda del lado del conductor sobre el aro y los dedos salen hacia afuera
		# y se cierran alrededor del borde del aro (gesto "agarrar")
		var radial := rot_giro * (izq * s)
		var agarre := centro + radial * (radio - adentro) + eje * separacion
		# marco de la mano en reposo (espacio global): dedos hacia abajo, palma hacia el centro del cuerpo
		var dedos0 := (sk.global_basis * Vector3.DOWN).normalized()
		var palma0 := (sk.global_basis * Vector3(-s, 0, 0)).normalized()
		var marco0 := Basis(dedos0, palma0, dedos0.cross(palma0)).orthonormalized()
		var palma1 := -eje
		var marco1 := Basis(radial, palma1, radial.cross(palma1)).orthonormalized()
		var rest_g: Basis = sk.global_basis * sk.get_bone_global_rest(i).basis
		var g := Transform3D(marco1 * marco0.inverse() * rest_g, agarre)
		sk.set_bone_global_pose(i, a_esqueleto * g)
