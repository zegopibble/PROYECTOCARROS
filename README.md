# ¡Tres Monos al Volante!

Juego cooperativo caótico en 3D (Godot 4.8, física Jolt) donde 3 jugadores controlan el mismo coche:

| Rol | Controla | Limitación |
|---|---|---|
| Conductor | Solo el volante (izquierda/derecha) | No ve nada (pantalla a oscuras) |
| Pedales | Solo acelerador y freno/reversa | No escucha nada (juego silenciado) |
| Mapa | Nada del coche | No puede hablar, solo hace señas en pantalla |

## Cómo probar

1. Abre el proyecto de la carpeta **`carroschocones/`** en Godot (su archivo `project.godot`).
2. Pulsa **F5**: se abre `escenas/pista_prueba.tscn`.

| Tecla | Acción |
|---|---|
| W / ↑ | Acelerar |
| S / ↓ | Frenar (y, ya parado, reversa) |
| A / ← | Volante a la izquierda |
| D / → | Volante a la derecha |
| R | Volver al punto de salida |

Si el coche queda volcado y quieto unos 2,5 s, se endereza solo.

## Estructura (dentro de `carroschocones/`)

```
escenas/carro.tscn               Coche (VehicleBody3D + 4 ruedas + cámara)
escenas/pista_prueba.tscn        Pista de prueba (suelo, luz, rampa, cajas)
scripts/carro.gd                 Física y controles del coche
scripts/camara_seguimiento.gd    Cámara que sigue al coche con suavizado
materiales/cuadricula.*          Suelo de cuadrícula para notar la velocidad
```

---

## Paso 1: el coche (`escenas/carro.tscn`)

### Jerarquía de nodos

```
Carro (VehicleBody3D)                  ← script: scripts/carro.gd
├── ColisionCarroceria (CollisionShape3D)   BoxShape3D 1.8 × 0.6 × 4, posición Y 0.75
├── Carroceria (MeshInstance3D)             BoxMesh 1.8 × 0.6 × 4, posición Y 0.75 (rojo)
├── Cabina (MeshInstance3D)                 BoxMesh 1.5 × 0.55 × 1.8, posición (0, 1.325, -0.3) (azul)
├── MarcaFrente (MeshInstance3D)            BoxMesh amarillo en el frente (Z +2.03) para saber hacia dónde mira
├── RuedaDelanteraIzq (VehicleWheel3D)      posición ( 0.85, 0.55,  1.3)
│   └── Malla (MeshInstance3D)              CylinderMesh radio 0.4, alto 0.3, rotación Z 90°
├── RuedaDelanteraDer (VehicleWheel3D)      posición (-0.85, 0.55,  1.3)
│   └── Malla (MeshInstance3D)
├── RuedaTraseraIzq (VehicleWheel3D)        posición ( 0.85, 0.55, -1.3)
│   └── Malla (MeshInstance3D)
├── RuedaTraseraDer (VehicleWheel3D)        posición (-0.85, 0.55, -1.3)
│   └── Malla (MeshInstance3D)
└── Camara (Camera3D)                  ← script: scripts/camara_seguimiento.gd, Current = activado
```

> **Importante:** en `VehicleBody3D` el frente del coche es el eje **+Z** (la flecha azul en el editor).
> Por eso las ruedas delanteras están en Z positiva y la cámara se coloca en Z negativa.

### Inspector: `Carro` (VehicleBody3D)

| Propiedad | Valor | Por qué |
|---|---|---|
| Mass | 400 | Pesa bastante más que las cajas (25 kg), así que las empuja |
| Center Of Mass Mode | Custom | Para poder bajarlo |
| Center Of Mass | (0, -0.1, 0) | Centro de masa muy bajo: así **no se vuelca** en giros bruscos |

### Inspector: ruedas (VehicleWheel3D)

| Propiedad | Delanteras | Traseras |
|---|---|---|
| Use As Traction | ❌ | ✅ (tracción trasera, derrapa un poco) |
| Use As Steering | ✅ | ❌ |
| Wheel Radius | 0.4 | 0.4 |
| Wheel Rest Length | 0.2 | 0.2 |
| Wheel Friction Slip | 3.0 | 2.6 (menos agarre atrás = derrape arcade) |
| Wheel Roll Influence | 0.02 | 0.02 (bajo = menos tendencia a volcar) |
| Suspension Travel | 0.25 | 0.25 |
| Suspension Stiffness | 35 | 35 |
| Suspension Max Force | 12000 | 12000 |
| Damping Compression | 0.6 | 0.6 |
| Damping Relaxation | 0.8 | 0.8 |

### Mapa de Entrada (Proyecto → Configuración del Proyecto → Mapa de Entrada)

| Acción | Teclas |
|---|---|
| `volante_izquierda` | A, Flecha izquierda |
| `volante_derecha` | D, Flecha derecha |
| `acelerar` | W, Flecha arriba |
| `frenar` | S, Flecha abajo |
| `reiniciar_coche` | R |

(Ya vienen configuradas en `project.godot`.)

### Script `scripts/carro.gd`

- **Ajustes `@export`** (se cambian en el Inspector del nodo `Carro`):
  - **Motor:** `fuerza_motor`, `fuerza_reversa`, `velocidad_maxima_kmh`, `velocidad_maxima_reversa_kmh`.
  - **Frenos:** `fuerza_freno`, `freno_rodando`, `umbral_reversa`.
  - **Dirección:** `angulo_giro_max`, `angulo_giro_a_tope` (menos giro a alta velocidad), `velocidad_volante`.
- **Controles separados para la red:**
  - `input_volante` (de -1 a 1) lo manda el **Conductor**.
  - `input_pedales` (de -1 a 1) lo manda el jugador de los **Pedales**.
  - Solo la función `_leer_controles_locales()` lee el teclado. En multijugador se desactiva `controles_locales` y esas dos variables se llenan desde la red.
- **Freno y reversa:** pisar el freno mientras el coche va hacia delante lo frena. Cuando baja de `umbral_reversa` (1 m/s), el mismo pedal lo pone en marcha atrás.

---

## Pista de prueba (`escenas/pista_prueba.tscn`)

```
PistaPrueba (Node3D)
├── WorldEnvironment            Environment con cielo procedural, luz ambiental del cielo y tonemap
├── DirectionalLight3D          Rotación inclinada, Shadow = activado
├── Suelo (StaticBody3D)
│   ├── Colision (CollisionShape3D)   BoxShape3D 300 × 1 × 300, posición Y -0.5
│   └── Malla (MeshInstance3D)        PlaneMesh 300 × 300 con materiales/cuadricula.tres
├── Rampa (StaticBody3D)        posición (-15, 1, 25), rotación X 15° (sube hacia +Z)
│   ├── Colision (CollisionShape3D)   BoxShape3D 6 × 0.5 × 12
│   └── Malla (MeshInstance3D)        BoxMesh 6 × 0.5 × 12 (naranja)
├── Cajas (Node3D)
│   └── Caja1 … Caja10 (RigidBody3D, Mass 25)
│       ├── Colision (CollisionShape3D)   BoxShape3D 1 × 1 × 1
│       └── Malla (MeshInstance3D)        BoxMesh 1 × 1 × 1
└── Carro                       instancia de escenas/carro.tscn en (0, 0.5, 0)
```

El suelo usa un shader de cuadrícula (cuadros de 4 m) que no necesita texturas. Así se nota bien la velocidad.
