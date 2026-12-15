extends Node
## Componente de la camioneta de "¡Tres Monos al Volante!".
##
## Va como HIJO del VehicleBody3D que usa scripts/carro.gd. El manejo (motor,
## marchas, clutch, vida, reinicio) lo sigue haciendo carro.gd; este nodo añade:
##   - ruedas y colisiones generadas desde el modelo de Blender (camioneta.glb)
##   - desgaste por el paso del tiempo en 3 fases (humo, tos, tornillos, vapor)
##   - piezas DET_* que se desprenden con física real al chocar
##   - cabina animada (volante, pedales, agujas, brújula, bocina, palanca)
##   - cámaras en primera persona de los 3 roles
##
## Convenciones del modelo: frente = +Z local, lado del conductor = +X.
## Un eje local de Blender se convierte así: X -> X, Y -> -Z, Z -> Y.

signal fase_desgaste_cambiada(fase: int)
signal motor_tosio
signal tornillo_salto
signal pieza_desprendida(tipo: String, nombre: String)
signal pieza_danada(tipo: String, nombre: String, estado: String)
signal parabrisas_agrietado(nivel: int)
signal vidrio_agrietado(nombre: String, nivel: int)
signal vidrio_roto(nombre: String)
signal parabrisas_roto
signal bocina_tocada
signal senal_cambiada(alzada: bool)
signal camara_cambiada(nombre: String)
signal abollado(nombre: String, profundidad: float, vertices: int, punto_local: Vector3)

enum Estado { INTACTA, COLGANDO, ABIERTA, SUELTA, AGRIETADA }

## Valores por defecto si el .glb no trae las Custom Properties de Blender.
const DEFECTOS := {
	"rueda": {"masa_kg": 25.0, "umbral_ms": 6.0, "fragilidad": 0.6},
	"faro": {"masa_kg": 3.0, "umbral_ms": 3.0, "fragilidad": 1.4},
	"retrovisor": {"masa_kg": 1.5, "umbral_ms": 2.0, "fragilidad": 1.6},
	"parachoques": {"masa_kg": 18.0, "umbral_ms": 3.5, "fragilidad": 1.0},
	"parabrisas": {"masa_kg": 8.0, "umbral_ms": 2.5, "fragilidad": 0.0, "umbral_romper_ms": 7.0},
	"ventana": {"masa_kg": 3.0, "umbral_ms": 2.0, "fragilidad": 1.2, "umbral_romper_ms": 5.5},
	"capo": {"masa_kg": 20.0, "umbral_ms": 4.0, "fragilidad": 0.9},
	"puerta_trasera": {"masa_kg": 15.0, "umbral_ms": 4.0, "fragilidad": 1.0},
}

@export var modelo: Node3D
@export_group("Ruedas")
## Radio con el que la rueda pisa el suelo (= radio de la llanta del modelo, con dibujo).
@export var radio_rueda := 0.49
## Radio real de la llanta del modelo (con el dibujo): la malla se apoya a esta distancia del suelo.
@export var radio_visual_llanta := 0.49
## Lo más que la llanta puede subir respecto a su lugar en el modelo (m) al comprimirse la
## suspensión; las salpicaderas tienen ~8 cm de holgura, así nunca las atraviesa.
@export var subida_max_llanta := 0.05
@export var suspension_reposo := 0.2
## Cuánto más abajo (respecto a la carrocería) se cuelgan las ruedas. Sube la carrocería esa misma
## distancia en reposo, para que cada llanta quede centrada en su salpicadera como en Blender.
@export var bajar_ruedas := 0.12
@export var suspension_recorrido := 0.25
@export var suspension_rigidez := 32.0
@export var suspension_fuerza_max := 30000.0
@export var friccion_delantera := 3.0
@export var friccion_trasera := 2.6
@export_group("Desgaste temporal")
## Vida que se pierde por segundo solo por estar en marcha.
@export var desgaste_base := 0.15
## Extra por cada m/s de velocidad.
@export var desgaste_por_velocidad := 0.015
## Extra con el acelerador a fondo.
@export var desgaste_por_acelerar := 0.15
@export_group("Impactos")
## Cambio de velocidad (m/s) a partir del cual un golpe afecta a las piezas.
@export var impacto_minimo := 2.0
## Qué tan lejos del golpe puede estar una pieza para verse afectada (m).
@export var radio_alcance_pieza := 1.6
@export var tiron_rueda_perdida := 2.2
@export var arrastre_rueda_perdida := 3.5
@export_group("Cabina")
@export var giro_visual_volante := 2.6 * PI
## Segundos que la paleta de señal se queda afuera de la ventana al presionar G.
@export var segundos_senal := 1.6
@export_group("Deformación")
## Abolla la carrocería alrededor de cada golpe (estilo GTA).
@export var deformar := true
@export var mallas_deformables: PackedStringArray = ["Carroceria", "DET_Capo", "DET_Parachoques_Del", "DET_PuertaTrasera"]
## Golpes por debajo de esto (m/s) no abollan.
@export var umbral_deformar := 3.0
## Metros que se hunde la lámina por cada m/s de golpe.
@export var abolladura_por_ms := 0.022
## Hundimiento máximo de un solo golpe.
@export var abolladura_max := 0.28
## Lo más que puede moverse un vértice sumando todos los golpes.
@export var deformacion_max_total := 0.45
## Radio de la abolladura: base + extra por cada m/s.
@export var radio_base := 0.5
@export var radio_por_ms := 0.035
## 0 = abolladura lisa, 1 = muy arrugada.
@export var arrugado := 0.45
## Altura mínima (m, local) del centro de la abolladura.
@export var altura_abolladura := 0.95
@export_group("Faros")
## Intensidad de la luz de cada faro (SpotLight3D).
@export var energia_faros := 1.2
@export var alcance_faros := 30.0
@export var angulo_faros := 28.0
## Brillo propio del vidrio del faro (con el glow de la escena, más de 1 deslumbra).
@export var brillo_lentes := 0.35
@export_group("Estilo")
@export var estilo_toon := true
@export var shader_contorno: Shader = preload("res://materiales/contorno.gdshader")
## Intensidad del brillo de orilla (rim) del estilo caricatura.
@export_range(0.0, 1.0) var rim_toon := 0.3
@export var shader_vidrio: Shader = preload("res://materiales/vidrio.gdshader")
@export_group("Vidrios")
## Fragmentos por metro cuadrado de vidrio roto.
@export var fragmentos_por_m2 := 45.0
## Segundos que duran los fragmentos en el suelo.
@export var vida_fragmentos := 6.0

var fase := 0
var intensidad_temblor := 0.0
var senal_alzada := false
var _senal_id := 0

var vehiculo: VehicleBody3D
var piezas := {}            # Node3D -> Dictionary
var ruedas := {}            # "DI"/"DD"/"TI"/"TD" -> VehicleWheel3D
var _datos_rueda := {}      # clave -> {malla, pos}
var ruedas_perdidas: Array[Dictionary] = []
var _base := {}
var _temblables := {}
var _cables: Array[Node3D] = []
var _vel_prev := Vector3.ZERO
var _t := 0.0
var _tos_restante := 0.0
var _prox_tos := 4.0
var _prox_tornillo := 3.0
var _aguja_brujula := 0.0
var _vel_aguja_brujula := 0.0
var _fx := {}
var _sueltos: Array[Node] = []   # cuerpos/fragmentos creados (se borran al reiniciar)
var _camaras: Array[Camera3D] = []
var _camara_actual := 0
var _listo := false
var _mat_vidrio: ShaderMaterial
var _mat_espejo: StandardMaterial3D
var _mat_fragmento: ShaderMaterial
var _mallas_fragmento: Array[ArrayMesh] = []
var _formas_fragmento: Array[ConvexPolygonShape3D] = []
var _deformables := {}    # MeshInstance3D -> {mesh, originales, actuales, tipos, materiales}
var _t_ultima_abolladura := -10.0
var _fuerza_ventana := 0.0    # fuerza acumulada del choque en curso
var _prof_aplicada := 0.0     # cuánto se ha hundido ya en este choque

var n_volante: Node3D
var n_pedal_acel: Node3D
var n_pedal_freno: Node3D
var n_resorte_acel: Node3D
var n_resorte_freno: Node3D
var n_aguja_vel: Node3D
var n_aguja_mano: Node3D
var n_aguja_brujula: Node3D
var n_retrovisor_int: Node3D
var n_bocina_pera: Node3D
var n_palanca: Node3D
var n_parabrisas: Node3D


# ================================================================= arranque
func _ready() -> void:
	vehiculo = get_parent() as VehicleBody3D
	assert(vehiculo != null, "DanosCamioneta debe ser hijo de un VehicleBody3D")
	if modelo == null:
		modelo = vehiculo.get_node_or_null("Modelo")
	assert(modelo != null, "Falta el nodo 'Modelo' (instancia de camioneta.glb)")
	# el coche todavía está armando sus hijos: el montaje se hace al terminar
	_montar.call_deferred()


func _montar() -> void:
	_asegurar_acciones()
	if estilo_toon:
		_aplicar_estilo_toon()
	_crear_colisiones()
	_buscar_nodos()
	_crear_ruedas()
	_registrar_piezas()
	_preparar_vidrios()
	_ajustar_faros()
	_preparar_deformacion()
	_crear_efectos()
	_preparar_camaras()
	_aplicar_fase(1)
	_vel_prev = vehiculo.linear_velocity
	_listo = true
	if vehiculo.has_signal("reiniciado"):
		vehiculo.connect("reiniciado", _reparar)


func _n(nombre: String) -> Node3D:
	return modelo.find_child(nombre, true, false) as Node3D


func _guardar_base(n: Node3D) -> void:
	if n and not _base.has(n):
		_base[n] = n.transform


func _eje(eje_blender: String) -> Vector3:
	match eje_blender:
		"Y": return Vector3(0, 0, -1)
		"Z": return Vector3.UP
	return Vector3.RIGHT


func _rotar_local(n: Node3D, eje_blender: String, angulo: float) -> void:
	if n == null:
		return
	_guardar_base(n)
	n.transform.basis = (_base[n] as Transform3D).basis * Basis(_eje(eje_blender), angulo)


func _extras(n: Node) -> Dictionary:
	var e = n.get_meta("extras", {})
	return e if e is Dictionary else {}


func _crear_colisiones() -> void:
	for mi in modelo.find_children("COL_*", "MeshInstance3D", true, false):
		var cs := CollisionShape3D.new()
		cs.name = "Colision_" + mi.name
		cs.shape = (mi as MeshInstance3D).mesh.create_convex_shape(true, false)
		vehiculo.add_child(cs)
		cs.global_transform = (mi as Node3D).global_transform
		(mi as Node3D).visible = false


func _buscar_nodos() -> void:
	n_volante = _n("Volante")
	n_pedal_acel = _n("Pedal_Acelerador")
	n_pedal_freno = _n("Pedal_Freno")
	n_resorte_acel = _n("Pedal_Acelerador_Resorte")
	n_resorte_freno = _n("Pedal_Freno_Resorte")
	n_aguja_vel = _n("Velocimetro_Aguja")
	n_aguja_mano = _n("Manometro_Aguja")
	n_aguja_brujula = _n("Brujula_Aguja")
	n_retrovisor_int = _n("Retrovisor_Interior")
	n_bocina_pera = _n("Bocina_Pera")
	n_palanca = _n("Palanca_Senas")
	n_parabrisas = _n("DET_Parabrisas")
	for n in [n_volante, n_pedal_acel, n_pedal_freno, n_resorte_acel, n_resorte_freno,
			n_aguja_vel, n_aguja_mano, n_aguja_brujula, n_retrovisor_int, n_bocina_pera, n_palanca]:
		_guardar_base(n)
	for par in [["Motor", 1.6], ["Tablero", 1.0], ["Volante", 1.4], ["Retrovisor_Interior", 1.2],
			["DET_Capo", 0.8], ["Guantera_Puerta", 1.5], ["Portapapeles", 0.7]]:
		var n := _n(par[0])
		if n:
			_guardar_base(n)
			_temblables[n] = par[1]
	for c in modelo.find_children("Cable_*", "Node3D", true, false):
		_guardar_base(c)
		_cables.append(c)


func _crear_ruedas() -> void:
	for clave in ["DI", "DD", "TI", "TD"]:
		var malla := _n("DET_Rueda_" + clave)
		if malla == null:
			continue
		_datos_rueda[clave] = {
			"malla": malla,
			"pos": vehiculo.to_local(malla.global_position),
			"base": malla.transform.basis,
		}
		_crear_rueda(clave)


func _crear_rueda(clave: String) -> void:
	var datos: Dictionary = _datos_rueda[clave]
	var w := VehicleWheel3D.new()
	w.name = "Rueda_" + clave
	w.wheel_radius = radio_rueda
	w.suspension_travel = suspension_recorrido
	w.wheel_rest_length = suspension_reposo
	w.suspension_stiffness = suspension_rigidez
	w.suspension_max_force = suspension_fuerza_max
	w.damping_compression = 0.9
	w.damping_relaxation = 1.3
	w.wheel_roll_influence = 0.1
	w.use_as_steering = clave.begins_with("D")
	w.use_as_traction = clave.begins_with("T")
	w.wheel_friction_slip = friccion_delantera if w.use_as_steering else friccion_trasera
	w.position = (datos["pos"] as Vector3) + Vector3.UP * (suspension_reposo - bajar_ruedas)
	vehiculo.add_child(w)
	var malla: Node3D = datos["malla"]
	malla.get_parent().remove_child(malla)
	w.add_child(malla)
	malla.transform = Transform3D(datos["base"], Vector3.ZERO)
	ruedas[clave] = w


func _registrar_piezas() -> void:
	for n in vehiculo.find_children("DET_*", "Node3D", true, false):
		var p := n as Node3D
		var ex := _extras(p)
		var tipo: String = ex.get("pieza_tipo", _tipo_por_nombre(p.name))
		var def: Dictionary = DEFECTOS.get(tipo, {"masa_kg": 10.0, "umbral_ms": 4.0, "fragilidad": 1.0})
		piezas[p] = {
			"tipo": tipo,
			"estado": Estado.INTACTA,
			"masa": float(ex.get("masa_kg", def["masa_kg"])),
			"umbral": float(ex.get("umbral_ms", def["umbral_ms"])),
			"umbral_romper": float(ex.get("umbral_romper_ms", def.get("umbral_romper_ms", 7.0))),
			"fragilidad": float(ex.get("fragilidad", def["fragilidad"])),
			"padre": p.get_parent(),
			"transform": p.transform,
			"body": null,
			"joint": null,
			"luz": _primera_luz(p) if tipo == "faro" else null,
			"grietas": _grietas_de(p),
			"nivel": 0,
		}


func _ajustar_faros() -> void:
	for p in piezas:
		if piezas[p]["tipo"] != "faro":
			continue
		var luz = piezas[p]["luz"]
		if luz is SpotLight3D:
			luz.light_energy = energia_faros
			luz.spot_range = alcance_faros
			luz.spot_angle = angulo_faros
			luz.spot_attenuation = 1.0
			luz.light_specular = 0.3
		elif luz is Light3D:
			luz.light_energy = energia_faros
		for mi in [p] + p.find_children("*", "MeshInstance3D", true, false):
			if not (mi is MeshInstance3D) or (mi as MeshInstance3D).mesh == null:
				continue
			var malla: Mesh = (mi as MeshInstance3D).mesh
			for s in malla.get_surface_count():
				var m := malla.surface_get_material(s) as BaseMaterial3D
				if m and m.emission_enabled:
					m.emission_energy_multiplier = brillo_lentes


## Mallas de grietas (hijas del vidrio, ocultas hasta el primer golpe), en orden 1, 2...
func _grietas_de(p: Node3D) -> Array:
	var lista := p.find_children("*Grietas*", "Node3D", true, false)
	lista.sort_custom(func(a, b): return String(a.name) < String(b.name))
	for g in lista:
		(g as Node3D).visible = false
	return lista


func _primera_luz(p: Node) -> Light3D:
	var luces := p.find_children("*", "Light3D", true, false)
	return luces[0] as Light3D if luces.size() > 0 else null


func _tipo_por_nombre(nombre: String) -> String:
	var s := nombre.to_lower()
	for t in ["rueda", "faro", "retrovisor", "parachoques", "parabrisas", "capo", "puertatrasera"]:
		if t in s:
			return "puerta_trasera" if t == "puertatrasera" else t
	return "generica"


# ================================================================= bucle
# Este nodo es hijo del coche, así que corre DESPUÉS de carro.gd en cada paso:
# puede leer sus entradas y retocar engine_force (tos del motor).
func _physics_process(delta: float) -> void:
	if not _listo:
		return
	_t += delta
	_leer_entrada_mapa()
	_actualizar_desgaste(delta)
	if _tos_restante > 0.0:
		vehiculo.engine_force *= 0.1
	_detectar_impactos()
	_efecto_ruedas_perdidas()
	_vel_prev = vehiculo.linear_velocity


func _process(delta: float) -> void:
	if not _listo:
		return
	_animar_cabina(delta)
	_aplicar_temblor()
	_asentar_llantas()


## La llanta (malla) siempre pisa el suelo: se coloca a radio_visual_llanta del punto de contacto,
## sin importar cuánto esté comprimida la suspensión (así no se ve hundida).
func _asentar_llantas() -> void:
	var arriba := vehiculo.global_basis.y.normalized()
	for clave in ruedas:
		var w: VehicleWheel3D = ruedas[clave]
		var datos: Dictionary = _datos_rueda.get(clave, {})
		var malla: Node3D = datos.get("malla")
		if not is_instance_valid(w) or malla == null or malla.get_parent() != w:
			continue
		var ajuste := 0.0
		if w.is_in_contact():
			var d := (w.global_position - w.get_contact_point()).dot(arriba)
			ajuste = clampf(radio_visual_llanta - d, -0.05, 0.12)
		var actual: float = malla.get_meta("_ajuste", 0.0)
		actual = lerpf(actual, ajuste, 0.5)
		malla.set_meta("_ajuste", actual)
		# nunca más arriba que su lugar del modelo + subida_max_llanta (para no atravesar la salpicadera)
		var local := vehiculo.to_local(w.global_position + arriba * actual)
		var reposo: Vector3 = datos["pos"]
		local.y = minf(local.y, reposo.y + subida_max_llanta)
		malla.global_position = vehiculo.to_global(local)


func _leer_entrada_mapa() -> void:
	if not _usa_teclado():
		return
	if Input.is_action_just_pressed("mapa_bocina"):
		tocar_bocina()
	if Input.is_action_just_pressed("mapa_senal"):
		alternar_senal()
	if Input.is_action_just_pressed("cambiar_camara"):
		siguiente_camara()


func _usa_teclado() -> bool:
	return vehiculo.get("controles_locales") != false


func _acelerador() -> float:
	return maxf(float(vehiculo.get("input_pedales")), 0.0)


func _freno() -> float:
	return maxf(-float(vehiculo.get("input_pedales")), 0.0)


# ================================================================= desgaste temporal
func _actualizar_desgaste(delta: float) -> void:
	if vehiculo.get("esta_destruido"):
		intensidad_temblor = 0.0
		return
	var vel := vehiculo.linear_velocity.length()
	var tasa := desgaste_base + desgaste_por_velocidad * vel + desgaste_por_acelerar * _acelerador()
	vehiculo.call("recibir_dano", tasa * delta)

	var salud := _salud()
	var nueva := 1 if salud > 0.66 else (2 if salud > 0.33 else 3)
	if nueva != fase:
		_aplicar_fase(nueva)

	var dano := 1.0 - salud
	intensidad_temblor = lerpf(0.0015, 0.028, dano * dano) * (0.6 + 0.4 * clampf(vel / 15.0, 0.0, 1.0))

	_tos_restante = maxf(_tos_restante - delta, 0.0)
	if fase >= 2:
		_prox_tos -= delta
		if _prox_tos <= 0.0:
			_tos_restante = 0.35
			_prox_tos = randf_range(2.0, 6.0) if fase == 2 else randf_range(0.8, 2.5)
			_disparar("Tos")
			_disparar("Tos_Motor")
			motor_tosio.emit()
		_prox_tornillo -= delta
		if _prox_tornillo <= 0.0:
			_prox_tornillo = randf_range(3.0, 7.0) if fase == 2 else randf_range(0.8, 2.0)
			_lanzar_tornillo()


func _salud() -> float:
	return clampf(float(vehiculo.get("vida_actual")) / maxf(float(vehiculo.get("vida_maxima")), 1.0), 0.0, 1.0)


func _aplicar_fase(f: int) -> void:
	fase = f
	var humo: GPUParticles3D = _fx.get("Escape")
	if humo:
		var col: Color = [Color(1, 1, 1, 0.55), Color(0.55, 0.55, 0.55, 0.7), Color(0.08, 0.08, 0.08, 0.85)][f - 1]
		_color_particulas(humo, col)
		humo.amount_ratio = [0.3, 0.65, 1.0][f - 1]
	if _fx.get("Vapor"):
		_fx["Vapor"].emitting = f >= 3
	fase_desgaste_cambiada.emit(f)


func _lanzar_tornillo() -> void:
	var origen := _n("FX_Tornillos")
	if origen == null:
		return
	var b := RigidBody3D.new()
	b.mass = 0.05
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.012
	cm.bottom_radius = 0.012
	cm.height = 0.035
	cm.radial_segments = 6
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.6, 0.6, 0.6)
	m.metallic = 0.9
	m.roughness = 0.4
	cm.material = m
	mi.mesh = cm
	b.add_child(mi)
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = 0.012
	sh.height = 0.035
	cs.shape = sh
	b.add_child(cs)
	_mundo().add_child(b)
	b.global_position = origen.global_position
	b.linear_velocity = vehiculo.linear_velocity + vehiculo.global_basis.y * randf_range(2, 4) \
		+ Vector3(randf_range(-1, 1), 0, randf_range(-1, 1))
	b.angular_velocity = Vector3(randf_range(-20, 20), randf_range(-20, 20), randf_range(-20, 20))
	get_tree().create_timer(5.0).timeout.connect(b.queue_free)
	tornillo_salto.emit()


func _mundo() -> Node:
	return vehiculo.get_parent()


# ================================================================= impactos
func _detectar_impactos() -> void:
	var dv := _vel_prev - vehiculo.linear_velocity
	if dv.length() < impacto_minimo or vehiculo.get_contact_count() == 0:
		return
	var punto := Vector3.ZERO
	var normal := Vector3.ZERO
	var encontrado := false
	var estado := PhysicsServer3D.body_get_direct_state(vehiculo.get_rid())
	if estado and estado.get_contact_count() > 0:
		# promedio de todos los contactos pesado por su impulso: en un golpe de
		# costado contra un muro da el centro del costado, no una esquina
		var suma_imp := 0.0
		var suma_pos := Vector3.ZERO
		var suma_nor := Vector3.ZERO
		for i in estado.get_contact_count():
			var imp := estado.get_contact_impulse(i).length() + 0.001
			suma_imp += imp
			suma_pos += estado.get_contact_local_position(i) * imp
			suma_nor += estado.get_contact_local_normal(i) * imp
		punto = suma_pos / suma_imp
		normal = suma_nor.normalized()
		encontrado = true
	if not encontrado:
		# estimación: el golpe vino del lado hacia el que el coche frenó de golpe
		var dir_local := vehiculo.global_basis.inverse() * (-dv.normalized())
		var extremos := Vector3(1.0, 0.9, 2.6)
		punto = vehiculo.to_global(Vector3(0, 0.9, 0) + dir_local * extremos)
	# toques con el suelo: solo cuentan si son muy fuertes (caídas)
	if encontrado and normal.dot(Vector3.UP) > 0.8 and dv.length() < impacto_minimo * 3.0:
		return
	# la lámina se hunde en sentido contrario al frenazo (hacia dentro del coche)
	recibir_impacto(punto, dv.length(), -dv.normalized())


## Punto de entrada público (también para explosiones u obstáculos especiales).
## direccion_global: hacia dónde empuja el golpe; si no se da, hacia el centro del coche.
func recibir_impacto(punto_global: Vector3, fuerza: float, direccion_global := Vector3.ZERO) -> void:
	if direccion_global == Vector3.ZERO:
		direccion_global = (vehiculo.to_global(Vector3(0, 0.9, 0)) - punto_global).normalized()
	if deformar:
		# un choque dura varios cuadros: se suma su fuerza y la abolladura se
		# va haciendo más honda mientras dura (ventana de 0.25 s)
		if _t - _t_ultima_abolladura > 0.25:
			_fuerza_ventana = 0.0
			_prof_aplicada = 0.0
		_t_ultima_abolladura = _t
		_fuerza_ventana += fuerza
		if _fuerza_ventana >= umbral_deformar:
			var prof_total := clampf((_fuerza_ventana - umbral_deformar) * abolladura_por_ms + 0.03, 0.0, abolladura_max)
			var extra := prof_total - _prof_aplicada
			if extra > 0.008:
				_prof_aplicada = prof_total
				# el contacto suele caer en la orilla baja de la colisión: la
				# abolladura se centra a la altura de la lámina
				var en_lamina := vehiculo.to_local(punto_global)
				en_lamina.y = clampf(en_lamina.y, altura_abolladura, 1.9)
				abollar(vehiculo.to_global(en_lamina), direccion_global, _fuerza_ventana, extra)
	var local := vehiculo.to_local(punto_global)
	# el parabrisas reacciona a cualquier golpe frontal (frente = +Z)
	if n_parabrisas and piezas.has(n_parabrisas) and local.z > 0.5:
		_golpear_vidrio(n_parabrisas, fuerza, -vehiculo.global_basis.z)
	# un golpe suave afecta a 1 pieza; uno fuerte, hasta 4 del lado del impacto
	var cuantas := clampi(1 + int(fuerza / 5.0), 1, 4)
	var lista := _piezas_expuestas(punto_global, fuerza)
	for i in mini(cuantas, lista.size()):
		_golpear_pieza(lista[i], fuerza * (1.0 - 0.15 * i), punto_global)


## Piezas del lado del golpe, ordenadas de la más expuesta a la menos.
func _piezas_expuestas(punto: Vector3, fuerza: float) -> Array[Node3D]:
	var centro := vehiculo.to_global(Vector3(0, 0.9, 0.3))
	var dir_golpe := punto - centro
	var alcance := radio_alcance_pieza * (1.0 + clampf(fuerza / 15.0, 0.0, 1.0))
	var candidatas := []
	for p in piezas:
		var info: Dictionary = piezas[p]
		if info["estado"] == Estado.SUELTA or info["tipo"] == "parabrisas" or not is_instance_valid(p):
			continue
		var pos := (p as Node3D).global_position
		var dist := pos.distance_to(punto)
		if dist > alcance:
			continue
		# descartar piezas del lado contrario al golpe
		if dir_golpe.length() > 0.3 and (pos - centro).normalized().dot(dir_golpe.normalized()) < 0.15:
			continue
		candidatas.append([dist / maxf(info["fragilidad"], 0.05), p])
	candidatas.sort_custom(func(a, b): return a[0] < b[0])
	var res: Array[Node3D] = []
	for c in candidatas:
		res.append(c[1])
	return res


func _golpear_pieza(p: Node3D, fuerza: float, punto: Vector3) -> void:
	var info: Dictionary = piezas[p]
	var lateral := absf(vehiculo.to_local(punto).x) > 0.75
	match info["tipo"]:
		"ventana":
			_golpear_vidrio(p, fuerza, (vehiculo.to_global(Vector3(0, 1.2, 0)) - punto).normalized())
		"rueda":
			if fuerza >= info["umbral"] and (lateral or fuerza >= info["umbral"] * 1.5):
				_soltar_rueda(p, fuerza)
		"faro":
			if info["estado"] == Estado.INTACTA and fuerza >= info["umbral"]:
				if fuerza >= info["umbral"] * 2.0:
					_soltar(p, fuerza)
				else:
					_colgar(p, p.global_position + vehiculo.global_basis.y * 0.05)
			elif info["estado"] == Estado.COLGANDO and fuerza >= info["umbral"] * 0.5:
				_soltar(p, fuerza)
		"parachoques":
			if info["estado"] == Estado.INTACTA and fuerza >= info["umbral"]:
				_colgar(p, _extremo_opuesto(p, punto))
			elif info["estado"] == Estado.COLGANDO and fuerza >= info["umbral"] * 0.6:
				_soltar(p, fuerza)
		"capo":
			if info["estado"] == Estado.INTACTA and fuerza >= info["umbral"]:
				_abrir_capo(p)
			elif info["estado"] == Estado.ABIERTA and fuerza >= info["umbral"] * 0.7:
				_soltar(p, fuerza)
		_:
			if fuerza >= info["umbral"]:
				_soltar(p, fuerza)


func _convertir_en_cuerpo(p: Node3D) -> RigidBody3D:
	var info: Dictionary = piezas[p]
	if info["body"]:
		return info["body"]
	var b := RigidBody3D.new()
	b.name = "Suelta_" + p.name
	b.mass = info["masa"]
	_mundo().add_child(b)
	b.global_transform = p.global_transform
	p.reparent(b, true)
	for mi in [p] + p.find_children("*", "MeshInstance3D", true, false):
		if mi is MeshInstance3D and mi.visible and (mi as MeshInstance3D).mesh:
			var cs := CollisionShape3D.new()
			cs.shape = (mi as MeshInstance3D).mesh.create_convex_shape(true, true)
			b.add_child(cs)
			cs.global_transform = (mi as Node3D).global_transform
	b.linear_velocity = vehiculo.linear_velocity
	b.angular_velocity = vehiculo.angular_velocity
	vehiculo.add_collision_exception_with(b)
	b.add_collision_exception_with(vehiculo)
	get_tree().create_timer(0.6).timeout.connect(func():
		if is_instance_valid(b) and is_instance_valid(vehiculo):
			vehiculo.remove_collision_exception_with(b)
			b.remove_collision_exception_with(vehiculo))
	_temblables.erase(p)
	info["body"] = b
	_sueltos.append(b)
	return b


func _soltar(p: Node3D, fuerza: float) -> void:
	var info: Dictionary = piezas[p]
	if info["estado"] == Estado.SUELTA:
		return
	if info["joint"] and is_instance_valid(info["joint"]):
		info["joint"].queue_free()
		info["joint"] = null
	var b := _convertir_en_cuerpo(p)
	info["estado"] = Estado.SUELTA
	var hacia_afuera := (p.global_position - vehiculo.global_position).normalized()
	var imp := (hacia_afuera + Vector3.UP * 0.8).normalized() * fuerza * b.mass * 0.7
	b.apply_impulse(imp, Vector3(randf_range(-0.1, 0.1), randf_range(-0.1, 0.1), randf_range(-0.1, 0.1)))
	b.apply_torque_impulse(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * b.mass * fuerza * 0.05)
	if info["luz"]:
		info["luz"].visible = false
	pieza_desprendida.emit(info["tipo"], p.name)


func _colgar(p: Node3D, ancla_global: Vector3) -> void:
	var info: Dictionary = piezas[p]
	var b := _convertir_en_cuerpo(p)
	var j := PinJoint3D.new()
	vehiculo.add_child(j)
	j.global_position = ancla_global
	j.node_a = j.get_path_to(vehiculo)
	j.node_b = j.get_path_to(b)
	info["joint"] = j
	info["estado"] = Estado.COLGANDO
	pieza_danada.emit(info["tipo"], p.name, "colgando")


func _extremo_opuesto(p: Node3D, punto: Vector3) -> Vector3:
	var mi := p as MeshInstance3D
	if mi == null or mi.mesh == null:
		return p.global_position
	var aabb := mi.get_aabb()
	var lp := p.to_local(punto)
	var x := aabb.position.x if lp.x > 0.0 else aabb.end.x
	return p.to_global(Vector3(x, aabb.get_center().y, aabb.get_center().z))


func _abrir_capo(p: Node3D) -> void:
	var info: Dictionary = piezas[p]
	info["estado"] = Estado.ABIERTA
	_guardar_base(p)
	var objetivo := (_base[p] as Transform3D).basis * Basis(Vector3.RIGHT, deg_to_rad(-80.0))
	var tw := create_tween()
	tw.tween_property(p, "quaternion", objetivo.get_rotation_quaternion(), 0.25) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_temblables[p] = 3.0
	pieza_danada.emit(info["tipo"], p.name, "abierto")


func _soltar_rueda(p: Node3D, fuerza: float) -> void:
	var w := p.get_parent() as VehicleWheel3D
	var clave := ""
	for k in ruedas:
		if ruedas[k] == w:
			clave = k
	var pos_local := vehiculo.to_local(p.global_position)
	_soltar(p, fuerza)
	if w:
		ruedas.erase(clave)
		w.queue_free()
	ruedas_perdidas.append({
		"clave": clave,
		"pos": pos_local,
		"lado": signf(pos_local.x),
		"chispas": _fx.get("Chispas_" + clave),
	})


func _efecto_ruedas_perdidas() -> void:
	var vel := vehiculo.linear_velocity.length()
	for r in ruedas_perdidas:
		var activo := vel > 1.5
		if r["chispas"]:
			r["chispas"].emitting = activo
		if activo:
			vehiculo.apply_torque(vehiculo.global_basis.y * r["lado"] * tiron_rueda_perdida \
				* vehiculo.mass * clampf(vel / 10.0, 0.2, 1.5))
			vehiculo.apply_force(-vehiculo.linear_velocity.normalized() * arrastre_rueda_perdida \
				* vehiculo.mass, vehiculo.global_basis * r["pos"])
	if _fx.get("Chispas_Parachoques"):
		var colgando := false
		for p in piezas:
			if piezas[p]["tipo"] == "parachoques" and piezas[p]["estado"] == Estado.COLGANDO:
				colgando = true
		_fx["Chispas_Parachoques"].emitting = colgando and vel > 3.0


# ================================================================= vidrios (parabrisas y ventanas)
func _preparar_vidrios() -> void:
	_mat_vidrio = ShaderMaterial.new()
	_mat_vidrio.shader = shader_vidrio
	# los fragmentos, más opacos y brillantes para que se vean caer
	_mat_fragmento = ShaderMaterial.new()
	_mat_fragmento.shader = shader_vidrio
	_mat_fragmento.set_shader_parameter("opacidad", 0.55)
	_mat_fragmento.set_shader_parameter("opacidad_borde", 0.95)
	_mat_fragmento.set_shader_parameter("intensidad_rayas", 0.9)
	_mat_fragmento.set_shader_parameter("escala_rayas", 6.0)
	_mat_espejo = StandardMaterial3D.new()
	_mat_espejo.albedo_color = Color(0.75, 0.85, 0.9)
	_mat_espejo.metallic = 1.0
	_mat_espejo.roughness = 0.05
	# todo lo que en Blender era TM_Vidrio pasa a usar el shader de vidrio
	for n in modelo.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s)
			if m and m.resource_name.begins_with("TM_Vidrio"):
				var nuevo: Material = _mat_vidrio
				if "Retrovisor" in String(mi.name):
					nuevo = _mat_espejo
				mi.set_surface_override_material(s, nuevo)
	# 6 formas de fragmento triangular (prismas delgados), reutilizadas
	for i in 6:
		var t := randf_range(0.07, 0.17)
		var pts := [Vector3(0, 0, 0), Vector3(t, randf_range(-0.02, 0.03), 0),
			Vector3(randf_range(0.0, t), randf_range(0.04, t * 1.2), 0)]
		var centro: Vector3 = (pts[0] + pts[1] + pts[2]) / 3.0
		var arriba: Array[Vector3] = []
		var abajo: Array[Vector3] = []
		for q in pts:
			arriba.append(q - centro + Vector3(0, 0, 0.003))
			abajo.append(q - centro - Vector3(0, 0, 0.003))
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for tri in [[arriba[0], arriba[1], arriba[2]], [abajo[2], abajo[1], abajo[0]]]:
			for v in tri:
				st.add_vertex(v)
		for k in 3:
			var k2 := (k + 1) % 3
			for v in [arriba[k], abajo[k], abajo[k2], arriba[k], abajo[k2], arriba[k2]]:
				st.add_vertex(v)
		st.generate_normals()
		var malla := st.commit()
		malla.surface_set_material(0, _mat_fragmento)
		_mallas_fragmento.append(malla)
		var forma := ConvexPolygonShape3D.new()
		forma.points = PackedVector3Array(arriba + abajo)
		_formas_fragmento.append(forma)


## Un golpe a un vidrio: primero se agrieta (1 o 2 niveles) y luego estalla.
func _golpear_vidrio(p: Node3D, fuerza: float, direccion: Vector3) -> void:
	var info: Dictionary = piezas[p]
	if info["estado"] == Estado.SUELTA or fuerza < info["umbral"]:
		return
	var grietas: Array = info["grietas"]
	if fuerza >= info["umbral_romper"] or info["nivel"] >= grietas.size():
		_romper_vidrio(p, direccion)
		return
	(grietas[info["nivel"]] as Node3D).visible = true
	info["nivel"] += 1
	info["estado"] = Estado.AGRIETADA
	vidrio_agrietado.emit(p.name, info["nivel"])
	if info["tipo"] == "parabrisas":
		parabrisas_agrietado.emit(info["nivel"])


## El vidrio desaparece y caen fragmentos triangulares con física.
func _romper_vidrio(p: Node3D, direccion: Vector3) -> void:
	var info: Dictionary = piezas[p]
	info["estado"] = Estado.SUELTA
	var mi := p as MeshInstance3D
	var aabb := mi.get_aabb() if mi and mi.mesh else AABB(Vector3(-0.5, -0.3, -0.01), Vector3(1.0, 0.6, 0.02))
	var lados := [aabb.size.x, aabb.size.y, aabb.size.z]
	lados.sort()
	var area: float = lados[1] * lados[2]
	var cantidad := clampi(int(area * fragmentos_por_m2), 10, 45)
	for i in cantidad:
		var b := RigidBody3D.new()
		b.mass = 0.03
		b.continuous_cd = true   # son delgados y rápidos: que no atraviesen muros
		var m := MeshInstance3D.new()
		var k := randi() % _mallas_fragmento.size()
		m.mesh = _mallas_fragmento[k]
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		b.add_child(m)
		var cs := CollisionShape3D.new()
		cs.shape = _formas_fragmento[k]
		b.add_child(cs)
		_mundo().add_child(b)
		var lp := aabb.position + Vector3(randf(), randf(), randf()) * aabb.size
		b.global_position = p.to_global(lp)
		b.global_basis = Basis.from_euler(Vector3(randf() * TAU, randf() * TAU, randf() * TAU))
		b.linear_velocity = vehiculo.linear_velocity * 0.6 + direccion * randf_range(0.5, 2.5) \
			+ Vector3(randf_range(-1.0, 1.0), randf_range(-0.3, 1.5), randf_range(-1.0, 1.0))
		b.angular_velocity = Vector3(randf_range(-15, 15), randf_range(-15, 15), randf_range(-15, 15))
		vehiculo.add_collision_exception_with(b)
		b.add_collision_exception_with(vehiculo)
		_sueltos.append(b)
		get_tree().create_timer(vida_fragmentos * randf_range(0.8, 1.2)).timeout.connect(func():
			if is_instance_valid(b):
				b.queue_free())
	p.visible = false
	for g in info["grietas"]:
		(g as Node3D).visible = false
	if info["tipo"] == "parabrisas":
		if _fx.get("Polvo"):
			_fx["Polvo"].emitting = true
		parabrisas_roto.emit()
	vidrio_roto.emit(p.name)
	pieza_desprendida.emit(info["tipo"], p.name)


# ================================================================= reparar (tecla R de carro.gd)
func _reparar() -> void:
	for p in piezas:
		var info: Dictionary = piezas[p]
		if info["joint"] and is_instance_valid(info["joint"]):
			info["joint"].queue_free()
		info["joint"] = null
		if info["tipo"] == "rueda":
			continue
		if info["body"] and is_instance_valid(info["body"]):
			p.get_parent().remove_child(p)
			(info["padre"] as Node).add_child(p)
		p.transform = info["transform"]
		p.visible = true
		info["body"] = null
		info["estado"] = Estado.INTACTA
		info["nivel"] = 0
		for g in info["grietas"]:
			(g as Node3D).visible = false
		if info["luz"]:
			info["luz"].visible = true
		if info["tipo"] == "capo":
			_base[p] = info["transform"]
			_temblables[p] = 0.8
	# ruedas perdidas: se vuelven a montar
	for r in ruedas_perdidas:
		var clave: String = r["clave"]
		var malla: Node3D = _datos_rueda[clave]["malla"]
		malla.get_parent().remove_child(malla)
		modelo.add_child(malla)
		_crear_rueda(clave)
		piezas[malla]["body"] = null
		piezas[malla]["estado"] = Estado.INTACTA
		if r["chispas"]:
			r["chispas"].emitting = false
	ruedas_perdidas.clear()
	for b in _sueltos:
		if is_instance_valid(b):
			b.queue_free()
	_sueltos.clear()
	if _fx.get("Polvo"):
		_fx["Polvo"].emitting = false
	if _fx.get("Chispas_Parachoques"):
		_fx["Chispas_Parachoques"].emitting = false
	_tos_restante = 0.0
	_reparar_abolladuras()
	_aplicar_fase(1)


# ================================================================= deformación (abolladuras)
func _preparar_deformacion() -> void:
	for nombre in mallas_deformables:
		var mi := _n(nombre) as MeshInstance3D
		if mi == null or not (mi.mesh is ArrayMesh):
			continue
		var fuente := mi.mesh as ArrayMesh
		var d := {"originales": [], "actuales": [], "tipos": [], "materiales": []}
		for s in fuente.get_surface_count():
			var arrays := fuente.surface_get_arrays(s)
			d["originales"].append(arrays)
			d["actuales"].append((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate())
			d["tipos"].append(fuente.surface_get_primitive_type(s))
			d["materiales"].append(fuente.surface_get_material(s))
		# copia propia de la malla: cada camioneta se abolla por separado
		d["mesh"] = ArrayMesh.new()
		mi.mesh = d["mesh"]
		_deformables[mi] = d
		_reconstruir_malla(mi)


## Hunde la lámina alrededor de punto_global, empujando en direccion_global.
## prof: cuánto hundir (si es < 0 se calcula a partir de la fuerza).
func abollar(punto_global: Vector3, direccion_global: Vector3, fuerza: float, prof := -1.0) -> void:
	if prof < 0.0:
		prof = clampf((fuerza - umbral_deformar) * abolladura_por_ms + 0.03, 0.0, abolladura_max)
	var radio := minf(radio_base + fuerza * radio_por_ms, 1.6)
	for mi in _deformables:
		if not is_instance_valid(mi):
			continue
		if piezas.has(mi) and piezas[mi]["estado"] == Estado.SUELTA:
			continue
		var inv: Transform3D = (mi as MeshInstance3D).global_transform.affine_inverse()
		var p_local: Vector3 = inv * punto_global
		if not (mi as MeshInstance3D).get_aabb().grow(radio).has_point(p_local):
			continue
		var dir_local: Vector3 = (inv.basis * direccion_global).normalized()
		var d: Dictionary = _deformables[mi]
		var cambio := false
		var movidos := 0
		for s in d["actuales"].size():
			var verts: PackedVector3Array = d["actuales"][s]
			var orig: PackedVector3Array = d["originales"][s][Mesh.ARRAY_VERTEX]
			for i in verts.size():
				var v := verts[i]
				var dist := v.distance_to(p_local)
				if dist >= radio:
					continue
				var w := 1.0 - dist / radio
				w *= w
				var nuevo := v + (dir_local + _ruido(orig[i]) * arrugado) * prof * w
				var total := nuevo - orig[i]
				if total.length() > deformacion_max_total:
					nuevo = orig[i] + total.limit_length(deformacion_max_total)
				verts[i] = nuevo
				cambio = true
				movidos += 1
			d["actuales"][s] = verts
		if cambio:
			_reconstruir_malla(mi)
			abollado.emit(mi.name, prof, movidos, vehiculo.to_local(punto_global))


## Ruido fijo por posición: los vértices duplicados (sombreado plano) se mueven igual
## y la malla no se abre.
func _ruido(p: Vector3) -> Vector3:
	var h := Vector3(p.dot(Vector3(12.99, 78.23, 37.72)), p.dot(Vector3(39.35, 11.13, 83.15)),
		p.dot(Vector3(73.16, 52.24, 19.83)))
	return Vector3(fposmod(sin(h.x) * 43758.55, 1.0), fposmod(sin(h.y) * 24634.63, 1.0),
		fposmod(sin(h.z) * 56445.23, 1.0)) * 2.0 - Vector3.ONE


func _reconstruir_malla(mi: MeshInstance3D) -> void:
	var d: Dictionary = _deformables[mi]
	var mesh: ArrayMesh = d["mesh"]
	mesh.clear_surfaces()
	for s in d["originales"].size():
		var arrays: Array = (d["originales"][s] as Array).duplicate()
		var verts: PackedVector3Array = d["actuales"][s]
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = _normales(verts, arrays[Mesh.ARRAY_INDEX], d["originales"][s][Mesh.ARRAY_NORMAL])
		arrays[Mesh.ARRAY_TANGENT] = null
		mesh.add_surface_from_arrays(d["tipos"][s], arrays)
		if d["materiales"][s]:
			mesh.surface_set_material(s, d["materiales"][s])


func _normales(verts: PackedVector3Array, indices, originales) -> PackedVector3Array:
	var n := PackedVector3Array()
	n.resize(verts.size())
	var idx: PackedInt32Array = indices if indices is PackedInt32Array else PackedInt32Array()
	if idx.is_empty():
		idx.resize(verts.size())
		for i in verts.size():
			idx[i] = i
	for t in range(0, idx.size() - 2, 3):
		var a := idx[t]
		var b := idx[t + 1]
		var c := idx[t + 2]
		var fn := (verts[b] - verts[a]).cross(verts[c] - verts[a])
		n[a] = n[a] + fn
		n[b] = n[b] + fn
		n[c] = n[c] + fn
	var orig: PackedVector3Array = originales if originales is PackedVector3Array else PackedVector3Array()
	for i in n.size():
		var nn := n[i].normalized()
		if i < orig.size():
			if nn == Vector3.ZERO:
				nn = orig[i]
			elif nn.dot(orig[i]) < 0.0:
				nn = -nn
		n[i] = nn
	return n


func _reparar_abolladuras() -> void:
	for mi in _deformables:
		if not is_instance_valid(mi):
			continue
		var d: Dictionary = _deformables[mi]
		for s in d["originales"].size():
			d["actuales"][s] = (d["originales"][s][Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
		_reconstruir_malla(mi)


# ================================================================= cabina
func _animar_cabina(delta: float) -> void:
	var giro := float(vehiculo.get("input_volante"))   # -1 izquierda … 1 derecha
	var acel := _acelerador()
	var freno := _freno()
	_rotar_local(n_volante, "Z", -giro * giro_visual_volante)   # A = izquierda: contra las manecillas
	# al pisar, el pedal baja (gira hacia el frente/abajo, no hacia el conductor)
	_rotar_local(n_pedal_acel, "X", -deg_to_rad(28.0) * acel)
	_rotar_local(n_pedal_freno, "X", -deg_to_rad(28.0) * freno)
	if n_resorte_acel:
		n_resorte_acel.scale.y = lerpf(1.0, 0.55, acel)
	if n_resorte_freno:
		n_resorte_freno.scale.y = lerpf(1.0, 0.55, freno)
	var vel := vehiculo.linear_velocity.length()
	var ang_vel := clampf(vel / 30.0, 0.0, 1.0) * deg_to_rad(240.0)
	if randf() < 0.03 * fase:
		ang_vel += randf_range(-0.8, 0.8)
	_rotar_local(n_aguja_vel, "Y", -ang_vel + sin(_t * 40.0) * 0.03 * fase)
	_rotar_local(n_aguja_mano, "Y", -deg_to_rad(140.0) * freno + sin(_t * 23.0) * 0.04)
	var rumbo := atan2(vehiculo.global_basis.z.x, vehiculo.global_basis.z.z)
	var objetivo := rumbo + sin(_t * 3.0) * 0.15 * fase
	_vel_aguja_brujula += (wrapf(objetivo - _aguja_brujula, -PI, PI) * 30.0 - _vel_aguja_brujula * 3.0) * delta
	_aguja_brujula += _vel_aguja_brujula * delta
	_rotar_local(n_aguja_brujula, "Z", _aguja_brujula)
	for i in _cables.size():
		var c := _cables[i]
		var a := sin(_t * (5.0 + i) + i) * (0.05 + intensidad_temblor * 6.0)
		c.transform.basis = (_base[c] as Transform3D).basis * Basis(Vector3.RIGHT, a) * Basis(Vector3.BACK, a * 0.5)
	if n_retrovisor_int:
		var flojo := 0.03 + (0.35 if fase >= 3 else 0.0) * (1.0 - _salud())
		_rotar_local(n_retrovisor_int, "X", sin(_t * 9.0) * flojo)
		n_retrovisor_int.transform.basis = n_retrovisor_int.transform.basis * Basis(Vector3.UP, sin(_t * 6.3) * flojo * 0.6)
	if n_palanca:
		# La paleta solo existe mientras se usa: sale por la ventana, se queda un momento y se guarda.
		var ex := _extras(n_palanca)
		var afuera := deg_to_rad(ex.get("rot_senal_grados", -85.0))
		var asomada := afuera * 0.65   # ya fuera de la cabina, pero todavía girando
		var actual: float = n_palanca.get_meta("_ang", asomada)
		var meta_senal := afuera if senal_alzada else asomada
		actual = lerpf(actual, meta_senal, clampf(delta * 12.0, 0.0, 1.0))
		n_palanca.set_meta("_ang", actual)
		# al salir también gira sobre su palo para que la paleta quede de frente (se vea desde adelante y atrás)
		var giro_palo := deg_to_rad(90.0) * clampf(actual / afuera, 0.0, 1.0)
		_guardar_base(n_palanca)
		n_palanca.transform.basis = (_base[n_palanca] as Transform3D).basis \
			* Basis(_eje(ex.get("eje_bisagra", "Y")), actual) * Basis(Vector3.UP, giro_palo)
		n_palanca.visible = senal_alzada or absf(actual - asomada) > deg_to_rad(4.0)


func _aplicar_temblor() -> void:
	var a := intensidad_temblor
	for n in _temblables:
		if not is_instance_valid(n) or not _base.has(n):
			continue
		var f: float = _temblables[n] * a
		n.position = (_base[n] as Transform3D).origin + Vector3(randf_range(-f, f), randf_range(-f, f), randf_range(-f, f))
	for cam in _camaras:
		if cam.get_parent() and cam.get_parent() != vehiculo:   # solo las de cabina
			cam.h_offset = randf_range(-a, a) * 0.6
			cam.v_offset = randf_range(-a, a) * 0.6


func tocar_bocina() -> void:
	bocina_tocada.emit()
	if n_bocina_pera:
		var tw := create_tween()
		tw.tween_property(n_bocina_pera, "scale", Vector3(1.3, 0.6, 1.3), 0.06)
		tw.tween_property(n_bocina_pera, "scale", Vector3.ONE, 0.15).set_trans(Tween.TRANS_ELASTIC)


## G: saca la paleta de señal por la ventana un momento (segundos_senal) y la vuelve a guardar.
func mostrar_senal() -> void:
	_senal_id += 1
	var id := _senal_id
	if n_palanca:
		n_palanca.set_meta("_ang", deg_to_rad(_extras(n_palanca).get("rot_senal_grados", -85.0)) * 0.65)
	senal_alzada = true
	senal_cambiada.emit(true)
	await get_tree().create_timer(segundos_senal).timeout
	if id == _senal_id:
		senal_alzada = false
		senal_cambiada.emit(false)


## Compatibilidad: antes la señal se dejaba alzada; ahora siempre es un aviso breve.
func alternar_senal() -> void:
	mostrar_senal()


# ================================================================= cámaras
func _preparar_camaras() -> void:
	# 0 = cámara de seguimiento del coche (la de carro.tscn), luego las 3 de cabina
	var seguir := vehiculo.get_node_or_null("Camara") as Camera3D
	if seguir:
		_camaras.append(seguir)
	for rol in ["Conductor", "Pedales", "Mapa"]:
		var cam := _n("CAM_" + rol) as Camera3D
		if cam:
			cam.current = false
			_camaras.append(cam)


func siguiente_camara() -> void:
	if _camaras.is_empty():
		return
	_camara_actual = (_camara_actual + 1) % _camaras.size()
	_camaras[_camara_actual].current = true
	camara_cambiada.emit(_camaras[_camara_actual].name)


# ================================================================= partículas
func _crear_efectos() -> void:
	_fx["Escape"] = _particulas("FX_Escape", 40, 2.2, Color(1, 1, 1, 0.55), 0.45, Vector3(0, 2.0, 0), 15.0, Vector3(0, 0.6, 0), true)
	_fx["Tos"] = _particulas("FX_Escape", 25, 1.2, Color(0.2, 0.2, 0.2, 0.9), 0.8, Vector3(0, 3.5, 0), 35.0, Vector3(0, 0.3, 0), false, true)
	_fx["Tos_Motor"] = _particulas("FX_Motor", 15, 1.0, Color(0.3, 0.3, 0.3, 0.7), 0.6, Vector3(0, 2.0, 0), 45.0, Vector3.ZERO, false, true)
	_fx["Vapor"] = _particulas("FX_Radiador", 60, 1.6, Color(0.95, 0.95, 0.95, 0.6), 0.9, Vector3(0, 2.2, -2.0), 25.0, Vector3(0, 0.5, 0), false)
	_fx["Polvo"] = _particulas("FX_Polvo_Parabrisas", 50, 0.8, Color(0.75, 0.65, 0.45, 0.35), 0.25, Vector3(0, 0, -6.0), 30.0, Vector3.ZERO, false)
	for k in ["DI", "DD", "TI", "TD", "Parachoques"]:
		_fx["Chispas_" + k] = _particulas("FX_Chispas_" + k, 40, 0.35, Color(1.0, 0.6, 0.1, 1.0), 0.06, Vector3(0, 2.0, -4.0), 50.0, Vector3(0, -9.8, 0), false, false, true)


func _particulas(marcador: String, cantidad: int, vida: float, color: Color, tam: float,
		vel: Vector3, dispersion: float, gravedad: Vector3, emitiendo: bool,
		una_vez := false, brilla := false) -> GPUParticles3D:
	var padre := _n(marcador)
	if padre == null:
		return null
	var gp := GPUParticles3D.new()
	gp.amount = cantidad
	gp.lifetime = vida
	gp.local_coords = false
	gp.one_shot = una_vez
	gp.explosiveness = 0.9 if una_vez else 0.0
	gp.emitting = emitiendo
	var pm := ParticleProcessMaterial.new()
	pm.direction = vel.normalized()
	pm.spread = dispersion
	pm.initial_velocity_min = vel.length() * 0.6
	pm.initial_velocity_max = vel.length()
	pm.gravity = gravedad
	pm.scale_min = 0.6
	pm.scale_max = 1.0
	var crece := Curve.new()
	if brilla:
		crece.add_point(Vector2(0, 1.0))
		crece.add_point(Vector2(1, 0.2))
	else:
		# bolitas de humo: nacen chiquitas, se inflan rápido y siguen creciendo despacio
		crece.max_value = 1.4
		crece.add_point(Vector2(0.0, 0.25))
		crece.add_point(Vector2(0.18, 0.85), 2.0, 2.0)
		crece.add_point(Vector2(1.0, 1.3))
		pm.angle_min = 0.0
		pm.angle_max = 360.0
		pm.angular_velocity_min = -35.0
		pm.angular_velocity_max = 35.0
		pm.damping_min = 0.6
		pm.damping_max = 1.2
		pm.turbulence_enabled = true
		pm.turbulence_noise_strength = 0.35
		pm.turbulence_noise_scale = 2.5
	var ct := CurveTexture.new()
	ct.curve = crece
	pm.scale_curve = ct
	gp.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(tam, tam)
	var m := StandardMaterial3D.new()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _textura_bolita(brilla)
	if brilla:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = 4.0
	quad.material = m
	gp.draw_pass_1 = quad
	padre.add_child(gp)
	_color_particulas(gp, color)
	return gp


## Textura circular suave (blanco/gris -> transparente) para que las partículas sean bolitas
## caricaturescas en vez de cuadros. Se crea una vez y se comparte.
static var _tex_humo: GradientTexture2D
static var _tex_chispa: GradientTexture2D


func _textura_bolita(chispa := false) -> GradientTexture2D:
	if chispa and _tex_chispa:
		return _tex_chispa
	if not chispa and _tex_humo:
		return _tex_humo
	var g := Gradient.new()
	if chispa:
		g.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0)])
	else:
		# centro claro, borde un poco más gris (volumen de caricatura) y orilla suave
		g.offsets = PackedFloat32Array([0.0, 0.45, 0.68, 0.82, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(0.97, 0.97, 0.97, 1), Color(0.82, 0.82, 0.85, 0.95),
			Color(0.75, 0.75, 0.78, 0.45), Color(0.75, 0.75, 0.78, 0.0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 128
	t.height = 128
	if chispa:
		_tex_chispa = t
	else:
		_tex_humo = t
	return t


func _color_particulas(gp: GPUParticles3D, color: Color) -> void:
	var pm := gp.process_material as ParticleProcessMaterial
	var g := Gradient.new()
	# se mantiene casi opaco la mayor parte de la vida y se desvanece al final
	g.offsets = PackedFloat32Array([0.0, 0.6, 1.0])
	g.colors = PackedColorArray([color, Color(color.r, color.g, color.b, color.a * 0.85),
		Color(color.r, color.g, color.b, 0.0)])
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt


func _disparar(nombre: String) -> void:
	var gp: GPUParticles3D = _fx.get(nombre)
	if gp:
		gp.restart()


# ================================================================= estilo cel-shaded
func _aplicar_estilo_toon() -> void:
	var contorno: ShaderMaterial = null
	if shader_contorno:
		contorno = ShaderMaterial.new()
		contorno.shader = shader_contorno
	var hechos := {}
	for n in modelo.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or mi.name.begins_with("COL_"):
			continue
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s) as BaseMaterial3D
			if m == null or hechos.has(m):
				continue
			hechos[m] = true
			m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
			m.specular_mode = BaseMaterial3D.SPECULAR_TOON
			# texturas horneadas nítidas aun viéndolas de lado (cofre, tablero, tapete)
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			if m.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and not m.emission_enabled:
				# brillo de orilla tipo caricatura: da volumen y evita el plástico plano
				m.rim_enabled = true
				m.rim = rim_toon
				m.rim_tint = 0.65
				if m.metallic < 0.5:
					m.roughness = maxf(m.roughness, 0.45)
			# piezas oscuras (goma, plástico, metal negro): sin reflejo azul del cielo
			if m.albedo_texture == null and m.albedo_color.get_luminance() < 0.2:
				m.metallic = minf(m.metallic, 0.15)
				m.roughness = maxf(m.roughness, 0.65)
			if contorno and m.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and not m.emission_enabled:
				m.next_pass = contorno


# ================================================================= controles del rol Mapa
func _asegurar_acciones() -> void:
	var mapa := {"mapa_bocina": KEY_H, "mapa_senal": KEY_G, "cambiar_camara": KEY_C}
	for accion in mapa:
		if not InputMap.has_action(accion):
			InputMap.add_action(accion)
			var ev := InputEventKey.new()
			ev.physical_keycode = mapa[accion]
			InputMap.action_add_event(accion, ev)
