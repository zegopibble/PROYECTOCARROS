# ¡Tres Monos al Volante!

Juego cooperativo caótico en 3D (Godot 4.8, física Jolt) donde 3 jugadores controlan el mismo coche:

| Rol | Controla | Limitación |
|---|---|---|
| 1. Conductor | Solo el volante (izquierda/derecha) | No ve nada (pantalla a oscuras) |
| 2. Pedales | Acelerador, freno, clutch y palanca de cambios | No escucha nada (juego silenciado) |
| 3. Mapa | Nada del coche | No puede hablar, solo hace señas en pantalla |

## Cómo probar

1. Abre el proyecto de la carpeta **`carroschocones/`** en Godot (su archivo `project.godot`).
2. Pulsa **F5**: se abre `escenas/pista_prueba.tscn`.

| Tecla | Rol | Acción |
|---|---|---|
| A / ← | Conductor | Volante a la izquierda |
| D / → | Conductor | Volante a la derecha |
| W / ↑ | Pedales | Acelerar |
| S / ↓ | Pedales | Frenar (ya **no** pone reversa) |
| Shift | Pedales | Clutch (mantener pisado) |
| E | Pedales | Subir marcha (con clutch pisado) |
| Q | Pedales | Bajar marcha (con clutch pisado) |
| R | Pruebas | Reiniciar el coche (lo repara y lo pone en N) |

### Cómo arrancar

El coche empieza en **N (neutral)**:

1. Mantén **Shift** (clutch).
2. Pulsa **E** para meter **1ª**.
3. Suelta **Shift** y pulsa **W**.
4. Cuando la barra de RPM se ponga roja, mantén **Shift**, pulsa **E** y suelta **Shift**.

Para la **reversa**: con el coche parado, mantén Shift y pulsa **Q** hasta llegar a **R**.
Si intentas meterla en movimiento, el cambio no entra.

## Estructura (dentro de `carroschocones/`)

```
escenas/carro.tscn               Coche (VehicleBody3D + 4 ruedas + humo + cámara)
escenas/pista_prueba.tscn        Pista de prueba (suelo, luz, rampa, cajas, muros, HUD)
escenas/hud_pruebas.tscn         HUD temporal (velocidad, marcha, RPM, clutch, vida)
scripts/carro.gd                 Física, caja de cambios, daño y controles del coche
scripts/hud_pruebas.gd           Lógica del HUD
scripts/camara_seguimiento.gd    Cámara que sigue al coche con suavizado
materiales/cuadricula.*          Suelo de cuadrícula para notar la velocidad
```

---

## El coche (`escenas/carro.tscn`)

### Jerarquía de nodos

```
Carro (VehicleBody3D)                  ← script: scripts/carro.gd
├── ColisionCarroceria (CollisionShape3D)   BoxShape3D 1.8 × 0.6 × 4, posición Y 0.75
├── Carroceria (MeshInstance3D)             BoxMesh 1.8 × 0.6 × 4, posición Y 0.75 (rojo)
├── Cabina (MeshInstance3D)                 BoxMesh 1.5 × 0.55 × 1.8, posición (0, 1.325, -0.3) (azul)
├── MarcaFrente (MeshInstance3D)            BoxMesh amarillo en el frente (Z +2.03)
├── RuedaDelanteraIzq (VehicleWheel3D)      posición ( 0.85, 0.55,  1.3)
│   └── Malla (MeshInstance3D)              CylinderMesh radio 0.4, alto 0.3, rotación Z 90°
├── RuedaDelanteraDer (VehicleWheel3D)      posición (-0.85, 0.55,  1.3)
├── RuedaTraseraIzq (VehicleWheel3D)        posición ( 0.85, 0.55, -1.3)
├── RuedaTraseraDer (VehicleWheel3D)        posición (-0.85, 0.55, -1.3)
├── Humo (CPUParticles3D)                   Emitting = desactivado (se activa al destruirse)
└── Camara (Camera3D)                  ← script: scripts/camara_seguimiento.gd, Current = activado
```

> En `VehicleBody3D` el frente del coche es el eje **+Z** (flecha azul en el editor).

### Inspector: `Carro` (VehicleBody3D)

| Propiedad | Valor | Por qué |
|---|---|---|
| Mass | 400 | Empuja fácilmente las cajas (25 kg) |
| Center Of Mass Mode | Custom | |
| Center Of Mass | (0, 0.12, 0) | Lo justo para que **vuelque** con un volantazo a fondo desde unos 100 km/h, pero no en curvas normales |
| Linear Damp Mode | Replace | |
| Linear Damp | 0.02 | Resistencia del aire baja. Con el valor por defecto (0.1) el coche no pasaba de 120 km/h |

### Inspector: ruedas (VehicleWheel3D)

| Propiedad | Delanteras | Traseras |
|---|---|---|
| Use As Traction | ❌ | ✅ |
| Use As Steering | ✅ | ❌ |
| Wheel Radius | 0.4 | 0.4 |
| Wheel Rest Length | 0.2 | 0.2 |
| Wheel Friction Slip | 3.0 | 2.6 |
| Wheel Roll Influence | 0.05 | 0.05 |
| Suspension Travel / Stiffness / Max Force | 0.25 / 35 / 12000 | 0.25 / 35 / 12000 |
| Damping Compression / Relaxation | 0.6 / 0.8 | 0.6 / 0.8 |

> El vuelco es **muy sensible** a Center Of Mass Y: con 0.10 casi no vuelca y con 0.15 vuelca en cualquier curva rápida.

### Caja de cambios (`scripts/carro.gd`, grupo "Caja de cambios")

| Marcha | Velocidad máx. | Fuerza |
|---|---|---|
| R | 25 km/h | ×1.6 |
| 1 | 40 km/h | ×1.9 |
| 2 | 70 km/h | ×1.35 |
| 3 | 100 km/h | ×1.0 |
| 4 | 130 km/h | ×0.75 |
| 5 | 155 km/h | ×0.6 |

- **RPM simuladas:** dependen de la velocidad de las ruedas en la marcha actual. El motor empuja poco a bajas vueltas, mucho a medias y nada al llegar al corte. Por eso la 5ª casi no arranca desde parado.
- **Acelerador progresivo:** `respuesta_acelerador` controla cuánto tarda en abrirse.
- **Clutch:** mientras está pisado, el motor no empuja las ruedas. Sin clutch no entra ningún cambio.
- **Freno motor:** al soltar el acelerador con una marcha metida el coche frena un poco, y frena mucho si bajas a una marcha corta yendo rápido.
- **Medido en pruebas:** 0 a 100 km/h en unos 6,5 s, velocidad máxima de unos 148 km/h.

### Daño (grupo "Daño")

| Ajuste | Valor | Qué hace |
|---|---|---|
| `vida_maxima` | 100 | |
| `umbral_impacto` | 3 m/s | Golpes más suaves no hacen daño |
| `dano_por_impacto` | 3 | Daño por cada m/s de impacto sobre el umbral |
| `dano_techo_por_segundo` | 20 | Daño mientras está boca abajo tocando el suelo |

Daño medido chocando de frente contra un muro: 30 km/h = 0, 50 km/h = 26, 80 km/h = 54, 110 km/h = 79, 140 km/h = destruido.

Al llegar a 0 de vida, el coche queda **destruido**:
- Se apaga el motor y deja de responder a los controles.
- Se oscurece, la cabina se ladea, la marca del frente se cae y sale humo.
- El HUD muestra el aviso. **R** lo repara.

### Arquitectura de red

```
Rol 1 (Conductor):  input_volante
Rol 2 (Pedales):    input_pedales, input_clutch, input_subir_marcha, input_bajar_marcha
```

- Solo `_leer_controles_locales()` lee el teclado. En multijugador se desactiva `controles_locales` y estas variables se llenan desde la red.
- `input_subir_marcha` e `input_bajar_marcha` son **pulsos**: se ponen en `true` una vez y la física los consume.
- Señales para el HUD, el sonido y la red: `vida_cambiada`, `destruido`, `marcha_cambiada`, `cambio_rechazado`, `reiniciado`.

### Mapa de Entrada

| Acción | Teclas |
|---|---|
| `volante_izquierda` / `volante_derecha` | A, ← / D, → |
| `acelerar` / `frenar` | W, ↑ / S, ↓ |
| `clutch` | Shift |
| `subir_marcha` / `bajar_marcha` | E / Q |
| `reiniciar_coche` | R |

---

## Pista de prueba (`escenas/pista_prueba.tscn`)

```
PistaPrueba (Node3D)
├── WorldEnvironment            Cielo procedural, luz ambiental del cielo, tonemap
├── DirectionalLight3D          Shadow = activado
├── Suelo (StaticBody3D)        BoxShape3D 1000 × 1 × 1000 + PlaneMesh con cuadrícula
├── Rampa (StaticBody3D)        posición (-15, 1, 25), inclinada 15°, sube hacia +Z
├── Cajas (Node3D)              Caja1 … Caja10 (RigidBody3D, Mass 25)
├── Carro                       instancia de escenas/carro.tscn en (0, 0.5, 0)
├── MuroFrontal (StaticBody3D)  30 × 3 × 1 en (0, 1.5, 140): recto desde la salida
├── MuroLateral (StaticBody3D)  1 × 3 × 40 en (30, 1.5, 40)
└── HUDPruebas                  instancia de escenas/hud_pruebas.tscn (Carro = ../Carro)
```

## HUD de pruebas (`escenas/hud_pruebas.tscn`)

```
HUDPruebas (CanvasLayer)        ← script: scripts/hud_pruebas.gd, propiedad Carro en el Inspector
├── Panel (PanelContainer)      arriba a la izquierda
│   └── Lista (VBoxContainer)
│       ├── Velocidad, Marcha, RPM (Label)
│       ├── BarraRPM (ProgressBar)      se pone roja cerca del corte
│       ├── Clutch, VidaTexto (Label)
│       └── BarraVida (ProgressBar)     pasa de verde a rojo
├── AvisoCambio (Label)         "¡Pisa el clutch para cambiar!" durante 1,5 s
├── AvisoDestruido (Label)      "COCHE DESTRUIDO (Pulsa R para reiniciar)"
└── Ayuda (Label)               resumen de teclas abajo a la izquierda
```
