# Construye el personaje base "tierno" (boceto: muñeco de nieve con manos y botas flotantes).
# Se ejecuta dentro de Blender. Borra el personaje anterior de la escena "Personaje".
import bpy, bmesh, math
from mathutils import Vector, Matrix, Quaternion, Euler

SC = bpy.data.scenes["Personaje"]
COL_NAME = "Personaje_Base"

# ---------------------------------------------------------------- medidas (de pie, origen en el piso)
TRONCO_C = Vector((0, 0, 0.30)); TR = Vector((0.19, 0.18, 0.175))
CAB_C = Vector((0, 0, 0.60));    CR = Vector((0.172, 0.162, 0.158))
OJO_X = 0.068; OJO_Z = 0.627
BOCA_Z = 0.548
NARIZ_Z = 0.578
MANO_L = Vector((0.27, -0.02, 0.31))
PIE_L = Vector((0.10, -0.03, 0.05))
COLA_P = [Vector((0, 0.150, 0.190)), Vector((0, 0.255, 0.225)), Vector((0, 0.320, 0.320)), Vector((0, 0.345, 0.445))]


def mat(n):
    m = bpy.data.materials.get(n)
    if m is None:
        m = bpy.data.materials.new(n)
    return m


COLORES_VISTA = {
    "Skin_Primario": (0.52, 0.53, 0.56), "Skin_Secundario": (0.90, 0.87, 0.80), "Skin_Hocico": (0.95, 0.94, 0.90),
    "Skin_Antifaz": (0.08, 0.08, 0.09), "Skin_Nariz": (0.03, 0.03, 0.03), "Skin_Patas": (0.20, 0.20, 0.22),
    "Skin_Oreja_Interior": (0.92, 0.85, 0.82), "Skin_Cola_A": (0.10, 0.10, 0.11), "Skin_Cola_B": (0.58, 0.59, 0.61),
    "Ojo_Pupila": (0.02, 0.02, 0.03), "Ojo_Blanco": (0.98, 0.98, 0.98), "Boca_Interior": (0.16, 0.05, 0.06),
    "Lengua": (0.95, 0.45, 0.52), "Rol_Tela": (0.85, 0.15, 0.15), "Rol_Audifono": (0.12, 0.12, 0.14),
    "Rol_Audifono_Acento": (0.98, 0.78, 0.15), "Rol_Cinta": (0.80, 0.78, 0.70),
}
for n, c in COLORES_VISTA.items():
    m = mat(n)
    m.diffuse_color = (*c, 1)
    if m.use_nodes and m.node_tree and m.node_tree.nodes.get("Principled BSDF"):
        m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*c, 1)


def coleccion():
    col = bpy.data.collections.get(COL_NAME)
    if col is None:
        col = bpy.data.collections.new(COL_NAME)
        SC.collection.children.link(col)
    return col


def nuevo_objeto(nombre, bm, materiales, suave=True):
    vieja = bpy.data.objects.get(nombre)
    if vieja:
        bpy.data.objects.remove(vieja, do_unlink=True)
    me = bpy.data.meshes.new(nombre)
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        for l in f.loops:
            p = l.vert.co
            l[uv].uv = (p.x * 6 + p.y * 3, p.z * 6 + p.y * 3)
    bm.to_mesh(me)
    bm.free()
    for m in materiales:
        me.materials.append(mat(m))
    for p in me.polygons:
        p.use_smooth = suave
    ob = bpy.data.objects.new(nombre, me)
    coleccion().objects.link(ob)
    return ob


def esfera(bm, c, r, seg=48, anillos=32, matidx=0, giro=None):
    res = bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=anillos, radius=1.0)
    vs = res["verts"]
    M = Matrix.Translation(c) @ (giro.to_matrix().to_4x4() if giro else Matrix()) @ Matrix.Diagonal((r[0], r[1], r[2], 1))
    bmesh.ops.transform(bm, matrix=M, verts=vs)
    caras = {f for v in vs for f in v.link_faces}
    for f in caras:
        f.material_index = matidx
    return vs


def capsula(bm, a, b, r, matidx=0, seg=16, anillos=10):
    d = b - a
    largo = d.length
    q = Vector((0, 0, 1)).rotation_difference(d.normalized())
    return esfera(bm, (a + b) / 2, (r, r, largo / 2 + r), seg, anillos, matidx, q)


def toro(bm, c, R, r, eje=Vector((0, 0, 1)), matidx=0, seg=32, seg2=12):
    q = Vector((0, 0, 1)).rotation_difference(eje.normalized())
    anillos = []
    for i in range(seg):
        a = 2 * math.pi * i / seg
        ring = []
        for j in range(seg2):
            b = 2 * math.pi * j / seg2
            p = Vector(((R + r * math.cos(b)) * math.cos(a), (R + r * math.cos(b)) * math.sin(a), r * math.sin(b)))
            ring.append(bm.verts.new(c + q @ p))
        anillos.append(ring)
    for i in range(seg):
        A = anillos[i]; B = anillos[(i + 1) % seg]
        for j in range(seg2):
            f = bm.faces.new((A[j], B[j], B[(j + 1) % seg2], A[(j + 1) % seg2]))
            f.material_index = matidx


# ---------------------------------------------------------------- superficie de la cabeza
def sup_cabeza(x, z, eps=0.0):
    """Punto en el frente de la cabeza (elipsoide) en (x, z) + normal * eps."""
    u = (x / CR.x) ** 2 + ((z - CAB_C.z) / CR.z) ** 2
    y = -CR.y * math.sqrt(max(0.0, 1.0 - u))
    p = Vector((x, y, z))
    n = Vector((x / CR.x ** 2, y / CR.y ** 2, (z - CAB_C.z) / CR.z ** 2)).normalized()
    return p + n * eps


def sup_elip(C, R, x, z, eps=0.0):
    """Punto al frente de un elipsoide (centro C, radios R) en (x, z) + normal * eps."""
    u = (x / R.x) ** 2 + ((z - C.z) / R.z) ** 2
    y = C.y - R.y * math.sqrt(max(0.0, 1.0 - u))
    p = Vector((x, y, z))
    n = Vector((x / R.x ** 2, (y - C.y) / R.y ** 2, (z - C.z) / R.z ** 2)).normalized()
    return p + n * eps


def dentro(x, z):
    return sup_cabeza(x, z, -0.02)


# ---------------------------------------------------------------- discos con forma (ojos, boca, cejas)
class Disco:
    """Disco abanico sobre la cara; cada vértice guarda (anillo r, ángulo t) para rehacer su forma."""
    def __init__(self, bm, n=24, k=3, matidx=0):
        self.centro = bm.verts.new((0, 0, 0))
        self.params = [(0.0, 0.0)]
        self.verts = [self.centro]
        anillos = []
        for ri in range(1, k + 1):
            r = ri / k
            ring = []
            for i in range(n):
                t = 2 * math.pi * i / n
                v = bm.verts.new((0, 0, 0))
                ring.append(v); self.verts.append(v); self.params.append((r, t))
            anillos.append(ring)
        for i in range(n):
            f = bm.faces.new((self.centro, anillos[0][i], anillos[0][(i + 1) % n])); f.material_index = matidx
        for a, b in zip(anillos, anillos[1:]):
            for i in range(n):
                f = bm.faces.new((a[i], b[i], b[(i + 1) % n], a[(i + 1) % n])); f.material_index = matidx

    def coords(self, forma):
        """forma(r, t) -> Vector posición."""
        return [forma(r, t) for (r, t) in self.params]

    def aplicar(self, forma):
        for v, p in zip(self.verts, self.coords(forma)):
            v.co = p


def recorte(z, linea):
    return min(z, linea)


# ---------------------------------------------------------------- limpiar el personaje anterior
def limpiar():
    col = bpy.data.collections.get(COL_NAME)
    if col:
        for o in list(col.all_objects):
            bpy.data.objects.remove(o, do_unlink=True)
    for a in list(bpy.data.actions):
        if a.name in ("Idle_Sentado", "Conduciendo", "Navegante", "Panico"):
            bpy.data.actions.remove(a)
    for m in list(bpy.data.meshes):
        if m.users == 0:
            bpy.data.meshes.remove(m)
    for a in list(bpy.data.armatures):
        if a.users == 0:
            bpy.data.armatures.remove(a)


# ---------------------------------------------------------------- piezas
def placa_cara(bm, fn, nl, nw, eps_arriba, eps_abajo, matidx=0, sup=None):
    """Placa delgada pegada a la cara. fn(u, v) -> (x, z) con u, v en [-1, 1]. Devuelve [(vert, u, v, lado)]."""
    capas = []
    datos = []
    for capa, eps in ((0, eps_arriba), (1, eps_abajo)):
        g = []
        for i in range(nl + 1):
            fila = []
            for j in range(nw + 1):
                u = -1 + 2 * i / nl; w = -1 + 2 * j / nw
                x, z = fn(u, w)
                v = bm.verts.new((sup or sup_cabeza)(x, z, eps))
                fila.append(v); datos.append((v, u, w, capa))
            g.append(fila)
        capas.append(g)
    A, B = capas
    for i in range(nl):
        for j in range(nw):
            bm.faces.new((A[i][j], A[i + 1][j], A[i + 1][j + 1], A[i][j + 1])).material_index = matidx
            bm.faces.new((B[i][j], B[i][j + 1], B[i + 1][j + 1], B[i + 1][j])).material_index = matidx
    borde = [(i, 0) for i in range(nl)] + [(nl, j) for j in range(nw)] + [(i, nw) for i in range(nl, 0, -1)] + [(0, j) for j in range(nw, 0, -1)]
    for k in range(len(borde)):
        i0, j0 = borde[k]; i1, j1 = borde[(k + 1) % len(borde)]
        bm.faces.new((A[i0][j0], B[i0][j0], B[i1][j1], A[i1][j1])).material_index = matidx
    return datos


def hacer_cabeza():
    bm = bmesh.new()
    esfera(bm, CAB_C, CR, 64, 40, 0)
    # antifaz: banda redondeada alrededor de los ojos, más angosta en el puente de la nariz
    def antifaz(u, w):
        x = u * 0.128
        hh = (0.041 - 0.014 * math.exp(-(x / 0.022) ** 2)) * (1 - abs(u) ** 6) ** 0.5
        return x, OJO_Z - 0.004 + 0.006 * (x / 0.128) ** 2 + w * hh
    placa_cara(bm, antifaz, 48, 8, 0.0013, -0.004, 1)
    # hocico claro (disco)
    def hocico(u, w):
        return 0.066 * u * math.sqrt(1 - w * w / 2), 0.553 + 0.040 * w * math.sqrt(1 - u * u / 2)
    placa_cara(bm, hocico, 16, 16, 0.0010, -0.004, 2)
    # nariz
    esfera(bm, sup_cabeza(0, NARIZ_Z, 0.003), (0.0145, 0.010, 0.0095), 16, 10, 3)
    return nuevo_objeto("Cabeza", bm, ["Skin_Primario", "Skin_Antifaz", "Skin_Hocico", "Skin_Nariz"])


def hacer_torso():
    bm = bmesh.new()
    esfera(bm, TRONCO_C, TR, 56, 36, 0)
    def panza(u, w):
        return 0.118 * u * math.sqrt(1 - w * w / 2), 0.275 + 0.122 * w * math.sqrt(1 - u * u / 2)
    placa_cara(bm, panza, 20, 20, 0.0012, -0.005, 1, sup=lambda x, z, e: sup_elip(TRONCO_C, TR, x, z, e))
    return nuevo_objeto("Torso", bm, ["Skin_Primario", "Skin_Secundario"])


# ---- ojos: forma de cada parte por expresión
def ojo_forma(lado, parte, clave):
    xc = lado * OJO_X
    def fn(r, t):
        c, s = math.cos(t), math.sin(t)
        esc = 1.0; ocultar = False
        if parte == "pupila":
            dx, dz = 0.016 * r * c, 0.026 * r * s
            eps = 0.004 + 0.003 * (1 - r * r)
        elif parte == "aro":
            dx, dz = 0.0196 * r * c, 0.0318 * r * s
            eps = 0.0022
        else:  # brillo
            dx, dz = 0.0045 * lado + 0.0055 * r * c, 0.011 + 0.0055 * r * s
            eps = 0.0078
        if clave == "Ojos_Cerrados":
            if parte != "pupila":
                ocultar = True
            dx, dz = 0.021 * r * c, 0.0032 * r * s - 0.006
        elif clave == "Ojos_Felices":
            if parte != "pupila":
                ocultar = True
            xn = r * c
            dx, dz = 0.021 * xn, 0.0032 * r * s + 0.011 * (1 - xn * xn) - 0.005
        elif clave == "Ojos_Grandes":
            dx, dz = dx * 1.3, dz * 1.3
        elif clave in ("Ojos_Enojados", "Ojos_Tristes"):
            if clave == "Ojos_Enojados":
                linea = 0.008 + 0.65 * (dx * lado)
            else:
                linea = 0.010 - 0.6 * (dx * lado)
            dz = min(dz, linea + (0.004 if parte == "aro" else 0.0))
        if ocultar:
            return sup_cabeza(xc + dx * 0.5, OJO_Z + dz * 0.5, -0.02)
        return sup_cabeza(xc + dx, OJO_Z + dz, eps)
    return fn


def hacer_ojos():
    bm = bmesh.new()
    partes = []
    for lado in (1, -1):
        for parte, n, k, mi in (("aro", 28, 2, 1), ("pupila", 28, 3, 0), ("brillo", 12, 1, 1)):
            d = Disco(bm, n, k, mi)
            partes.append((d, lado, parte))
    for d, lado, parte in partes:
        d.aplicar(ojo_forma(lado, parte, None))
    fijar_indices(bm, partes)
    ob = nuevo_objeto("Ojos", bm, ["Ojo_Pupila", "Ojo_Blanco"])
    claves = ["Ojos_Cerrados", "Ojos_Felices", "Ojos_Grandes", "Ojos_Enojados", "Ojos_Tristes"]
    poner_claves(ob, partes, claves, lambda lado, parte, clave: ojo_forma(lado, parte, clave))
    return ob


def fijar_indices(bm, partes):
    bm.verts.index_update()
    for d, _, _ in partes:
        d.idx = [v.index for v in d.verts]


def poner_claves(ob, partes, claves, forma_de):
    ob.shape_key_add(name="Basis", from_mix=False)
    for clave in claves:
        k = ob.shape_key_add(name=clave, from_mix=False)
        k.value = 0.0
        for d, lado, parte in partes:
            fn = forma_de(lado, parte, clave)
            for i, (r, t) in zip(d.idx, d.params):
                k.data[i].co = fn(r, t)


# ---- cejas: escondidas dentro de la cabeza hasta que una expresión las saca
def ceja_forma(lado, parte, clave):
    xc = lado * OJO_X
    def fn(r, t):
        if clave is None:
            return sup_cabeza(xc, OJO_Z + 0.04, -0.03)
        c, s = math.cos(t), math.sin(t)
        x, z = 0.021 * r * c, 0.0048 * r * s
        if clave == "Cejas_Enojadas":
            ang, cz = 0.38 * lado, 0.043
        elif clave == "Cejas_Tristes":
            ang, cz = -0.38 * lado, 0.047
        else:
            ang, cz = 0.0, 0.054
            z += 0.004 * (1 - (r * c) ** 2)
        xr = x * math.cos(ang) - z * math.sin(ang)
        zr = x * math.sin(ang) + z * math.cos(ang)
        return sup_cabeza(xc + xr, OJO_Z + cz + zr, 0.0045)
    return fn


def hacer_cejas():
    bm = bmesh.new()
    partes = [(Disco(bm, 20, 2, 0), lado, "ceja") for lado in (1, -1)]
    for d, lado, parte in partes:
        d.aplicar(ceja_forma(lado, parte, None))
    fijar_indices(bm, partes)
    ob = nuevo_objeto("Cejas", bm, ["Ojo_Pupila"])
    poner_claves(ob, partes, ["Cejas_Enojadas", "Cejas_Tristes", "Cejas_Arriba"], ceja_forma)
    return ob


# ---- boca: línea recta que cambia de forma
def boca_forma(lado, parte, clave):
    def fn(r, t):
        c, s = math.cos(t), math.sin(t)
        if parte == "lengua":
            forma = {"Boca_Abierta": (0.012, 0.0065, -0.0155), "Boca_O": (0.008, 0.0055, -0.019),
                     "Boca_Ancha": (0.010, 0.003, -0.0065)}.get(clave)
            if forma is None:
                return sup_cabeza(0, BOCA_Z - 0.008, -0.02)
            a, b, cz = forma
            return sup_cabeza(a * r * c, BOCA_Z + cz + b * r * s, 0.0034)
        if clave == "Boca_Sonrisa":
            x = 0.027 * r * c; z = 0.0026 * r * s + 0.010 * (r * c) ** 2 - 0.003
        elif clave == "Boca_Triste":
            x = 0.025 * r * c; z = 0.0026 * r * s - 0.009 * (r * c) ** 2 + 0.004
        elif clave == "Boca_O":
            x = 0.015 * r * c; z = 0.020 * r * s - 0.007
        elif clave == "Boca_Abierta":
            x = 0.026 * r * c; z = r * (0.0035 * s if s > 0 else 0.023 * s)
        elif clave == "Boca_Ancha":
            x = 0.033 * r * c; z = 0.0095 * r * s - 0.001
        else:
            x = 0.024 * r * c; z = 0.0024 * r * s
        return sup_cabeza(x, BOCA_Z + z, 0.0025)
    return fn


def hacer_boca():
    bm = bmesh.new()
    partes = [(Disco(bm, 32, 3, 0), 0, "boca"), (Disco(bm, 16, 2, 1), 0, "lengua")]
    for d, lado, parte in partes:
        d.aplicar(boca_forma(lado, parte, None))
    fijar_indices(bm, partes)
    ob = nuevo_objeto("Boca", bm, ["Boca_Interior", "Lengua"])
    poner_claves(ob, partes, ["Boca_Sonrisa", "Boca_Triste", "Boca_O", "Boca_Abierta", "Boca_Ancha"], boca_forma)
    return ob


def hacer_cinta():
    bm = bmesh.new()
    datos = []
    for ang in (0.36, -0.36):
        def fn(u, w, ang=ang):
            x = u * 0.042; z = w * 0.0095
            return (x * math.cos(ang) - z * math.sin(ang), BOCA_Z + 0.001 + x * math.sin(ang) + z * math.cos(ang))
        datos += [(v, u, w, capa, fn) for (v, u, w, capa) in placa_cara(bm, fn, 10, 2, 0.0068 + 0.0, 0.0048, 0)]
    bm.verts.index_update()
    idx = [(v.index, u, w, capa, fn) for (v, u, w, capa, fn) in datos]
    ob = nuevo_objeto("Rol_CintaBoca", bm, ["Rol_Cinta"], suave=False)
    ob.shape_key_add(name="Basis", from_mix=False)
    k = ob.shape_key_add(name="Cinta_Bulto", from_mix=False)
    k.value = 0.0
    for i, u, w, capa, fn in idx:
        x, z = fn(u, w)
        bulto = 0.008 * max(0.0, 1 - u * u * 1.2) * (1 - 0.3 * w * w)
        k.data[i].co = sup_cabeza(x, z, (0.0068 if capa == 0 else 0.0048) + bulto)
    return ob


def hacer_venda():
    bm = bmesh.new()
    N = 72
    alturas = (-0.033, 0.033)
    capas = []
    for eps in (0.016, 0.003):
        g = []
        for h in alturas:
            z = OJO_Z + h
            k = math.sqrt(max(0.0, 1 - ((z - CAB_C.z) / CR.z) ** 2))
            fila = []
            for i in range(N):
                a = 2 * math.pi * i / N
                p = Vector((CR.x * k * math.cos(a), CR.y * k * math.sin(a), z))
                n = Vector((p.x / CR.x ** 2, p.y / CR.y ** 2, (z - CAB_C.z) / CR.z ** 2)).normalized()
                fila.append(bm.verts.new(p + n * eps))
            g.append(fila)
        capas.append(g)
    (ab, ar), (ib, ir) = capas
    for i in range(N):
        j = (i + 1) % N
        bm.faces.new((ab[i], ab[j], ar[j], ar[i]))
        bm.faces.new((ib[j], ib[i], ir[i], ir[j]))
        bm.faces.new((ar[i], ar[j], ir[j], ir[i]))
        bm.faces.new((ib[i], ib[j], ab[j], ab[i]))
    atras = Vector((0, CR.y * math.sqrt(1 - ((OJO_Z - CAB_C.z) / CR.z) ** 2) + 0.018, OJO_Z))
    esfera(bm, atras, (0.022, 0.016, 0.02), 16, 10, 0)
    capsula(bm, atras + Vector((0.008, 0.01, -0.01)), atras + Vector((0.03, 0.05, -0.085)), 0.011)
    capsula(bm, atras + Vector((-0.008, 0.01, -0.01)), atras + Vector((-0.024, 0.055, -0.075)), 0.011)
    return nuevo_objeto("Rol_VendaOjos", bm, ["Rol_Tela"])


def tubo_arco(bm, puntos, r, matidx=0, seg=12):
    anillos = []
    for i, p in enumerate(puntos):
        a = puntos[max(i - 1, 0)]; b = puntos[min(i + 1, len(puntos) - 1)]
        t = (b - a).normalized()
        n1 = t.orthogonal().normalized(); n2 = t.cross(n1)
        anillos.append([bm.verts.new(p + (n1 * math.cos(2 * math.pi * j / seg) + n2 * math.sin(2 * math.pi * j / seg)) * r) for j in range(seg)])
    for A, B in zip(anillos, anillos[1:]):
        for j in range(seg):
            bm.faces.new((A[j], B[j], B[(j + 1) % seg], A[(j + 1) % seg])).material_index = matidx


INCL_DIADEMA = math.radians(24)


def hacer_audifonos():
    bm = bmesh.new()
    for s in (1, -1):
        c = Vector((s * (CR.x + 0.016), 0.006, CAB_C.z - 0.004))
        esfera(bm, c, (0.024, 0.054, 0.054), 28, 14, 0)                        # copa
        esfera(bm, c + Vector((s * 0.018, 0, 0)), (0.012, 0.040, 0.040), 24, 12, 1)  # tapa de color
        toro(bm, c - Vector((s * 0.014, 0, 0)), 0.046, 0.011, Vector((1, 0, 0)), 0)   # cojín
    pts = []
    R = Matrix.Rotation(INCL_DIADEMA, 3, 'X')
    for i in range(41):
        a = math.radians(-88 + 176 * i / 40)
        p = Vector((math.sin(a) * (CR.x + 0.03), 0, math.cos(a) * (CR.z + 0.03)))
        pts.append(CAB_C + R @ p)
    tubo_arco(bm, pts, 0.012, 0)
    return nuevo_objeto("Rol_Audifonos", bm, ["Rol_Audifono", "Rol_Audifono_Acento"])


def oreja(bm, lado, escala=1.0, frente=0.0, matidx=0, hundir=0.012):
    a = math.radians(38)
    D = Vector((lado * math.sin(a), -0.12, math.cos(a))).normalized()
    # distancia del centro a la superficie del elipsoide en esa dirección
    rr = 1.0 / math.sqrt((D.x / CR.x) ** 2 + (D.y / CR.y) ** 2 + (D.z / CR.z) ** 2)
    base = CAB_C + D * (rr - hundir)
    ancho = Vector((1, 0, 0)) if abs(D.x) < 0.9 else Vector((0, 1, 0))
    ancho = (ancho - D * ancho.dot(D)).normalized()
    grosor = D.cross(ancho).normalized()
    if grosor.y > 0:
        grosor = -grosor
    base = base + grosor * frente
    anillos = []
    N = 20
    for i in range(7):
        h = i / 7
        rad = (1 - h ** 1.5) * 0.050 * escala
        ring = []
        for j in range(N):
            t = 2 * math.pi * j / N
            p = base + D * (h * 0.085 * escala) + ancho * (math.cos(t) * rad) + grosor * (math.sin(t) * rad * 0.5)
            ring.append(bm.verts.new(p))
        anillos.append(ring)
    punta = bm.verts.new(base + D * 0.085 * escala)
    for A, B in zip(anillos, anillos[1:]):
        for j in range(N):
            bm.faces.new((A[j], A[(j + 1) % N], B[(j + 1) % N], B[j])).material_index = matidx
    for j in range(N):
        bm.faces.new((anillos[-1][j], anillos[-1][(j + 1) % N], punta)).material_index = matidx
    tapa = bm.faces.new(list(reversed(anillos[0])))
    tapa.material_index = matidx


def hacer_orejas_mapache():
    bm = bmesh.new()
    for lado in (1, -1):
        oreja(bm, lado, 1.0, 0.0, 0)
        oreja(bm, lado, 0.62, 0.012, 1, hundir=0.004)
    return nuevo_objeto("Orejas_Mapache", bm, ["Skin_Primario", "Skin_Oreja_Interior"])


def hacer_orejas_mono():
    bm = bmesh.new()
    for s in (1, -1):
        esfera(bm, Vector((s * (CR.x + 0.006), 0.004, CAB_C.z + 0.012)), (0.02, 0.05, 0.052), 24, 14, 0)
        esfera(bm, Vector((s * (CR.x + 0.02), 0.0, CAB_C.z + 0.012)), (0.01, 0.034, 0.036), 20, 12, 1)
    return nuevo_objeto("Orejas_Mono", bm, ["Skin_Primario", "Skin_Oreja_Interior"])


DEDOS = ("Pulgar", "Indice", "Medio", "Anular", "Menique")


def dedos_de(s):
    """[(nombre_dedo, base, articulación, punta, radio)] para la mano s (+1 izquierda, -1 derecha)."""
    H = Vector((s * MANO_L.x, MANO_L.y, MANO_L.z))
    res = []
    a = H + Vector((-s * 0.004, -0.034, 0.006))
    d = Vector((-s * 0.15, -0.75, -0.35)).normalized()
    res.append(("Pulgar", a, a + d * 0.017, a + d * 0.034, 0.0128))
    for nombre, fy, L in (("Indice", -0.027, 0.038), ("Medio", -0.009, 0.042), ("Anular", 0.009, 0.040), ("Menique", 0.027, 0.032)):
        a = H + Vector((s * 0.002, fy, -0.030))
        d = Vector((s * 0.18, fy * 0.6, -1)).normalized()
        res.append((nombre, a, a + d * (L * 0.55), a + d * L, 0.0118))
    return res


def hacer_mano(nombre, s):
    bm = bmesh.new()
    lado = "L" if s > 0 else "R"
    H = Vector((s * MANO_L.x, MANO_L.y, MANO_L.z))
    grupos = []   # (nombre_hueso, [BMVert])
    grupos.append(("Mano_" + lado, esfera(bm, H, (0.024, 0.041, 0.047), 24, 16, 0)))
    antes = set(bm.verts)
    toro(bm, H + Vector((0, 0, 0.046)), 0.030, 0.011, Vector((0, 0, 1)), 0, 24, 10)   # puño del guante
    grupos[0] = (grupos[0][0], grupos[0][1] + [v for v in bm.verts if v not in antes])
    for dedo, a, j, t, r in dedos_de(s):
        grupos.append(("Dedo_%s_1_%s" % (dedo, lado), capsula(bm, a, j + (j - a).normalized() * 0.002, r)))
        grupos.append(("Dedo_%s_2_%s" % (dedo, lado), capsula(bm, j, t, r * 0.95)))
    bm.verts.index_update()
    idx = [(g, [v.index for v in vs]) for g, vs in grupos]
    ob = nuevo_objeto(nombre, bm, ["Skin_Patas"])
    for g, ids in idx:
        ob.vertex_groups.new(name=g).add(ids, 1.0, 'REPLACE')
    return ob


def hacer_bota(nombre, s):
    bm = bmesh.new()
    P = Vector((s * PIE_L.x, PIE_L.y, PIE_L.z))
    vs = esfera(bm, P + Vector((0, -0.022, -0.002)), (0.054, 0.080, 0.044), 32, 18, 0)
    piso = P.z - 0.042
    for v in vs:
        if v.co.z < piso:
            v.co.z = piso
    esfera(bm, P + Vector((0, 0.014, 0.042)), (0.047, 0.047, 0.042), 28, 16, 0)
    toro(bm, P + Vector((0, 0.014, 0.060)), 0.044, 0.0135, Vector((0, 0, 1)), 1, 28, 10)
    return nuevo_objeto(nombre, bm, ["Skin_Patas", "Skin_Primario"])


def catmull(P, t):
    n = len(P) - 1
    f = min(int(t * n), n - 1); u = t * n - f
    p0 = P[max(f - 1, 0)]; p1 = P[f]; p2 = P[f + 1]; p3 = P[min(f + 2, n)]
    return 0.5 * ((2 * p1) + (-p0 + p2) * u + (2 * p0 - 5 * p1 + 4 * p2 - p3) * u * u + (-p0 + 3 * p1 - 3 * p2 + p3) * u * u * u)


def hacer_cola():
    bm = bmesh.new()
    NA, NR = 28, 16
    anillos = []; ts = []
    for i in range(NA + 1):
        t = i / NA
        p = catmull(COLA_P, t)
        q = catmull(COLA_P, min(t + 0.01, 1.0)) - catmull(COLA_P, max(t - 0.01, 0.0))
        tan = q.normalized()
        n1 = Vector((1, 0, 0)); n2 = tan.cross(n1).normalized(); n1 = n2.cross(tan).normalized()
        r = 0.030 + 0.034 * math.sin(math.pi * min(t, 0.92) / 0.92 * 0.85)
        if t > 0.86:
            r *= math.sqrt(max(0.0, 1 - ((t - 0.86) / 0.14) ** 2))
        anillos.append([bm.verts.new(p + (n1 * math.cos(2 * math.pi * j / NR) + n2 * math.sin(2 * math.pi * j / NR)) * max(r, 0.0005)) for j in range(NR)])
        ts.append(t)
    for i in range(NA):
        banda = int(ts[i] * 6.0)
        mi = 1 if banda % 2 == 0 else 0
        if ts[i] > 0.83:
            mi = 0
        for j in range(NR):
            A = anillos[i]; B = anillos[i + 1]
            bm.faces.new((A[j], A[(j + 1) % NR], B[(j + 1) % NR], B[j])).material_index = mi
    bm.faces.new(anillos[0]).material_index = 1
    bm.verts.index_update()
    pesos = []
    for i, ring in enumerate(anillos):
        t = ts[i]
        w2 = min(1.0, max(0.0, (t - 0.35) / 0.3))
        for v in ring:
            pesos.append((v.index, 1 - w2, w2))
    ob = nuevo_objeto("Cola_Mapache", bm, ["Skin_Cola_A", "Skin_Cola_B"])
    g1 = ob.vertex_groups.new(name="Cola_1"); g2 = ob.vertex_groups.new(name="Cola_2")
    for i, a, b in pesos:
        if a > 0: g1.add([i], a, 'REPLACE')
        if b > 0: g2.add([i], b, 'REPLACE')
    return ob


# ---------------------------------------------------------------- esqueleto
HUESOS = [  # nombre, cabeza, cola, padre
    ("Raiz", Vector((0, 0, 0)), Vector((0, 0, 0.1)), None),
    ("Tronco", TRONCO_C, TRONCO_C + Vector((0, 0, 0.12)), "Raiz"),
    ("Craneo", CAB_C, CAB_C + Vector((0, 0, 0.14)), "Tronco"),
    ("Mano_L", MANO_L, MANO_L + Vector((0, 0, 0.08)), "Tronco"),
    ("Mano_R", Vector((-MANO_L.x, MANO_L.y, MANO_L.z)), Vector((-MANO_L.x, MANO_L.y, MANO_L.z + 0.08)), "Tronco"),
    ("Pie_L", PIE_L, PIE_L + Vector((0, 0, 0.08)), "Raiz"),
    ("Pie_R", Vector((-PIE_L.x, PIE_L.y, PIE_L.z)), Vector((-PIE_L.x, PIE_L.y, PIE_L.z + 0.08)), "Raiz"),
    *[("Dedo_%s_%d_%s" % (dd[0], k, "L" if s > 0 else "R"),
       dd[1] if k == 1 else dd[2], dd[2] if k == 1 else dd[3],
       ("Mano_" + ("L" if s > 0 else "R")) if k == 1 else "Dedo_%s_1_%s" % (dd[0], "L" if s > 0 else "R"))
      for s in (1, -1) for dd in dedos_de(s) for k in (1, 2)],
    ("Cola_1", COLA_P[0], catmull(COLA_P, 0.5), "Tronco"),
    ("Cola_2", catmull(COLA_P, 0.5), COLA_P[-1], "Cola_1"),
]
RIGIDO = {"Cabeza": "Craneo", "Ojos": "Craneo", "Cejas": "Craneo", "Boca": "Craneo", "Orejas_Mapache": "Craneo",
          "Orejas_Mono": "Craneo", "Rol_VendaOjos": "Craneo", "Rol_Audifonos": "Craneo", "Rol_CintaBoca": "Craneo",
          "Torso": "Tronco", "Pie_Izq": "Pie_L", "Pie_Der": "Pie_R"}
SOCKETS = {"Socket_Sombrero": ("Craneo", CAB_C + Vector((0, 0, CR.z))),
           "Socket_Orejas": ("Craneo", CAB_C + Vector((0, 0, CR.z - 0.01))),
           "Socket_Cara": ("Craneo", Vector((0, -CR.y - 0.004, OJO_Z))),
           "Socket_Torso": ("Tronco", TRONCO_C + Vector((0, -TR.y, 0.03))),
           "Socket_Cola": ("Tronco", COLA_P[0])}


def hacer_esqueleto():
    arm = bpy.data.armatures.new("Armature")
    ob = bpy.data.objects.new("Armature", arm)
    coleccion().objects.link(ob)
    win = bpy.context.window
    vl = win.view_layer
    for o in vl.objects:
        if o:
            o.select_set(False)
    vl.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')
    eb = arm.edit_bones
    for n, h, t, p in HUESOS:
        b = eb.new(n); b.head = h; b.tail = t; b.roll = 0
        if p:
            b.parent = eb[p]
    eb["Cola_2"].use_connect = True
    for b in eb:
        if b.name.startswith("Dedo_") and b.name[-3] == "2":
            b.use_connect = True
    bpy.ops.object.mode_set(mode='OBJECT')
    return ob


def enlazar(arm, objs):
    for ob in objs:
        ob.parent = arm
        if ob.name in RIGIDO:
            g = ob.vertex_groups.new(name=RIGIDO[ob.name])
            g.add(list(range(len(ob.data.vertices))), 1.0, 'REPLACE')
        m = ob.modifiers.new("Armature", 'ARMATURE'); m.object = arm


def hacer_sockets(arm):
    for n, (hueso, p) in SOCKETS.items():
        e = bpy.data.objects.new(n, None)
        e.empty_display_type = 'ARROWS'; e.empty_display_size = 0.05
        coleccion().objects.link(e)
        e.parent = arm; e.parent_type = 'BONE'; e.parent_bone = hueso
        bpy.context.view_layer.update()
        e.matrix_world = Matrix.Translation(p)


# ---------------------------------------------------------------- animaciones
SENTADO = 0.19
VOL_C = Vector((0, -0.40, 0.72)); VOL_X = Vector((1, 0, 0)); VOL_EJE = Vector((0, 0.866, 0.5)).normalized(); VOL_R = 0.30


def pose(arm, f, datos):
    """datos: hueso -> (loc, Matrix3 rotación en espacio del esqueleto, escala Vector)."""
    bpy.context.scene.frame_set(f)
    for n, _, _, _ in HUESOS:
        if n not in datos:
            continue
        loc, R, esc = datos[n]
        pb = arm.pose.bones[n]
        rest = pb.bone.matrix_local.to_3x3()
        M = Matrix.Translation(loc) @ (R @ rest).to_4x4() @ Matrix.Diagonal((esc[0], esc[1], esc[2], 1))
        pb.matrix = M
        bpy.context.view_layer.update()
        pb.keyframe_insert("location", frame=f)
        pb.keyframe_insert("rotation_quaternion", frame=f)
        pb.keyframe_insert("scale", frame=f)


def E3(x=0.0, y=0.0, z=0.0):
    return Euler((x, y, z), 'XYZ').to_matrix()


def cuerpo(f_rebote=0.0, inclina=0.0, ladeo=0.0, giro=0.0, sx=1.0, sz=1.0, dx=0.0):
    loc = TRONCO_C + Vector((dx, 0, SENTADO + f_rebote))
    R = E3(inclina, ladeo, giro)
    return loc, R, Vector((sx, sx, sz))


def cabeza(tr, yaw=0.0, tilt=0.0, roll=0.0):
    loc, R, esc = tr
    p = loc + R @ Vector((0, 0, (CAB_C.z - TRONCO_C.z) * esc.z))
    return p, R @ E3(tilt, roll, yaw), Vector((1, 1, 1))


def mano(p, R=None):
    return p, (R if R is not None else Matrix.Identity(3)), Vector((1, 1, 1))


DEDOS_ADELANTE = E3(-math.pi / 2)


def anim_idle(arm, act):
    """Solo respira: el jugador controla todo lo demás (no son NPCs)."""
    arm.animation_data.action = act
    for f in range(0, 73, 6):
        ph = 2 * math.pi * f / 72
        b = 0.005 * math.sin(ph)
        tr = cuerpo(b, 0.0, 0.0, 0.0, 1 + 0.008 * math.sin(ph), 1 - 0.012 * math.sin(ph))
        d = {"Tronco": tr, "Craneo": cabeza(tr)}
        for s, n in ((1, "Mano_L"), (-1, "Mano_R")):
            d[n] = mano(Vector((s * 0.15, -0.215, 0.40 + b * 0.8)), DEDOS_ADELANTE @ E3(0, 0, -s * 0.25))
        for s, n in ((1, "Pie_L"), (-1, "Pie_R")):
            d[n] = mano(Vector((s * 0.10, -0.215, 0.22)), Matrix.Identity(3))
        pose(arm, f, d)


def agarre(s, ang):
    Rg = Matrix.Rotation(ang, 3, VOL_EJE)
    p = VOL_C + Rg @ (VOL_X * (s * VOL_R)) + VOL_EJE * 0.03
    base = Vector((0, 0, -1)).rotation_difference(-VOL_EJE).to_matrix()
    return mano(p, Rg @ base)


def anim_conducir(arm, act):
    arm.animation_data.action = act
    for f in range(0, 61, 3):
        ph = 2 * math.pi * f / 60
        a = 0.45 * math.sin(ph) + 0.15 * math.sin(2 * ph)
        tr = cuerpo(0.006 * math.sin(4 * ph), math.radians(-6), -a * 0.12, 0.0)
        d = {"Tronco": tr, "Craneo": cabeza(tr, a * 0.35, math.radians(-4))}
        d["Mano_L"] = agarre(1, a)
        d["Mano_R"] = agarre(-1, a)
        for s, n in ((1, "Pie_L"), (-1, "Pie_R")):
            w = math.sin(ph * 2 + (0 if s > 0 else 1.2))
            d[n] = mano(Vector((s * 0.10, -0.215 + 0.015 * w, 0.22 + 0.008 * w)), E3(0.15 * w))
        pose(arm, f, d)


def anim_navegante(arm, act):
    arm.animation_data.action = act
    for f in range(0, 49, 3):
        ph = 2 * math.pi * f / 48
        tr = cuerpo(0.006 * math.sin(2 * ph), math.radians(-4), 0.0, 0.0)
        d = {"Tronco": tr, "Craneo": cabeza(tr, math.radians(-10) + math.radians(12) * math.sin(ph), math.radians(-10) * (0.5 + 0.5 * math.sin(ph + 1)))}
        d["Mano_L"] = mano(Vector((0.08, -0.25, 0.50 + 0.008 * math.sin(2 * ph))), E3(-math.pi / 2) @ E3(0, 0.9, 0))
        d["Mano_R"] = mano(Vector((-0.17 - 0.03 * math.sin(2 * ph), -0.34, 0.67 + 0.025 * math.sin(2 * ph))), DEDOS_ADELANTE @ E3(0, 0, 0.3 * math.sin(2 * ph)))
        for s, n in ((1, "Pie_L"), (-1, "Pie_R")):
            w = math.sin(ph + (0 if s > 0 else math.pi))
            d[n] = mano(Vector((s * 0.10, -0.215 + 0.02 * w, 0.22 + 0.01 * w)), E3(0.2 * w))
        pose(arm, f, d)


def anim_panico(arm, act):
    arm.animation_data.action = act
    for f in range(0, 25, 1):
        ph = 2 * math.pi * f / 24
        tr = cuerpo(0.02 * abs(math.sin(2 * ph)), 0.0, math.radians(5) * math.sin(4 * ph), 0.0, 1.0, 1.0, 0.01 * math.sin(4 * ph))
        d = {"Tronco": tr, "Craneo": cabeza(tr, math.radians(14) * math.sin(4 * ph + 0.6), math.radians(6))}
        for s, n in ((1, "Mano_L"), (-1, "Mano_R")):
            d[n] = mano(Vector((s * (0.22 + 0.015 * math.sin(6 * ph)), -0.06, 0.88 + 0.02 * math.sin(6 * ph + s))), E3(0, math.pi, 0) @ E3(0, 0, 0.3 * s * math.sin(6 * ph)))
        for s, n in ((1, "Pie_L"), (-1, "Pie_R")):
            w = math.sin(4 * ph + (0 if s > 0 else math.pi))
            d[n] = mano(Vector((s * 0.11, -0.23, 0.22 + 0.05 * w)), E3(0.5 * w))
        pose(arm, f, d)


def animar(arm):
    arm.animation_data_create()
    arm.rotation_mode = 'QUATERNION'
    for pb in arm.pose.bones:
        pb.rotation_mode = 'QUATERNION'
    for vieja in ("Conduciendo", "Navegante", "Idle_Sentado", "Panico"):
        if bpy.data.actions.get(vieja):
            bpy.data.actions.remove(bpy.data.actions[vieja])
    for nombre, fn in (("Idle_Sentado", anim_idle), ("Panico", anim_panico)):
        act = bpy.data.actions.new(nombre)
        act.use_fake_user = True
        for pb in arm.pose.bones:
            pb.location = (0, 0, 0); pb.rotation_quaternion = (1, 0, 0, 0); pb.scale = (1, 1, 1)
        fn(arm, act)
    arm.animation_data.action = bpy.data.actions["Idle_Sentado"]
    bpy.context.scene.frame_set(0)


def construir():
    limpiar()
    objs = [hacer_cabeza(), hacer_torso(), hacer_ojos(), hacer_cejas(), hacer_boca(), hacer_orejas_mapache(), hacer_orejas_mono(),
            hacer_mano("Mano_Izq", 1), hacer_mano("Mano_Der", -1), hacer_bota("Pie_Izq", 1), hacer_bota("Pie_Der", -1),
            hacer_cola(), hacer_venda(), hacer_audifonos(), hacer_cinta()]
    arm = hacer_esqueleto()
    enlazar(arm, objs)
    hacer_sockets(arm)
    return arm, objs
