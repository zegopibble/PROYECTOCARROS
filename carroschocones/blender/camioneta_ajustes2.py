# Segunda ronda de ajustes de la camioneta (interior y exterior).
# Reutiliza las herramientas de camioneta_detalles.py (Pieza, materiales, uv).
import bpy, bmesh, math, os, random
from mathutils import Vector, Matrix

AQUI = os.path.dirname(bpy.data.filepath)
G = {"__name__": "det"}
_p = os.path.join(AQUI, "camioneta_detalles.py")
exec(compile(open(_p, encoding="utf-8").read(), _p, "exec"), G)
Pieza, M, mat_color = G["Pieza"], G["M"], G["mat_color"]
LOG = G["LOG"]
D = bpy.data


def ob(n):
    return D.objects[n]


def poner_matriz_con_escala(o, nueva, escala_malla=1.0):
    """Mueve el objeto a `nueva` (sin escala en el nodo) y escala la malla misma."""
    if escala_malla != 1.0:
        o.data.transform(Matrix.Scale(escala_malla, 4))
        o.data.update()
    padre = o.parent
    o.matrix_world = nueva
    if padre:
        o.matrix_parent_inverse = Matrix.Identity(4)
        o.matrix_basis = padre.matrix_world.inverted() @ nueva


def min_z_mundo(objs):
    return min((o.matrix_world @ v.co).z for o in objs for v in o.data.vertices)


# ================================================================= bocina del navegante
def bocina():
    bo = ob("Bocina_Aire")
    nueva = Matrix.Translation((-0.30, -0.52, 1.985)) @ Matrix.Rotation(math.radians(-20), 4, 'X')
    poner_matriz_con_escala(bo, nueva, 0.45 if max(abs(v.co.y) for v in bo.data.vertices) > 0.2 else 1.0)
    pe = ob("Bocina_Pera")
    nueva = Matrix.Translation((-0.30, -0.40, 1.925)) @ Matrix.Rotation(math.radians(90), 4, 'X')
    poner_matriz_con_escala(pe, nueva, 0.7 if max(abs(v.co.y) for v in pe.data.vertices) > 0.07 else 1.0)
    p = Pieza("ART_Bocina_Manguera", "Interior")
    p.tubo([(-0.30, -0.478, 2.0), (-0.30, -0.44, 2.012), (-0.30, -0.405, 2.0), (-0.30, -0.40, 1.975)], 0.008,
           M["goma"])
    p.caja((-0.30, -0.52, 2.038), (0.03, 0.05, 0.024), M["metal"])
    p.crear()


# ================================================================= portapapeles y brújula sobre el tablero
def tablero_derecho():
    pp = ob("Portapapeles")
    pp.rotation_euler = (math.radians(-55), 0.0, 0.0)
    bpy.context.view_layer.update()
    grupo = [pp] + [c for c in pp.children_recursive if c.type == 'MESH']
    zmin = min_z_mundo(grupo)
    ymin = min((o.matrix_world @ v.co).y for o in grupo for v in o.data.vertices)
    pp.location.z += 1.383 - zmin
    pp.location.y += -0.68 - ymin
    bpy.context.view_layer.update()
    # patitas de alambre que sostienen la tabla por detrás (para que no flote)
    me = pp.data
    idx = [i for i, m in enumerate(me.materials) if m and m.name == "TM_Madera"]
    pts = [pp.matrix_world @ me.vertices[vi].co for p_ in me.polygons if p_.material_index in idx for vi in p_.vertices]
    ys = [q.y for q in pts]
    y_sop = min(ys) + (max(ys) - min(ys)) * 0.72
    cerca = [q for q in pts if abs(q.y - y_sop) < 0.03]
    z_bajo = min(q.z for q in cerca) if cerca else 1.45
    pz = Pieza("ART_Portapapeles_Soporte", "Interior")
    for x in (pp.location.x - 0.12, pp.location.x + 0.12):
        pz.tubo([(x, y_sop + 0.02, 1.381), (x, y_sop, z_bajo - 0.004)], 0.005, M["metal"], seg=6)
        pz.cilindro((x, y_sop + 0.02, 1.38), (x, y_sop + 0.02, 1.386), 0.014, M["goma"], seg=10)
    pz.crear()
    LOG["portapapeles"] = (round(pp.location.y, 3), round(pp.location.z, 3), round(z_bajo, 3))
    br = ob("Brujula")
    bpy.context.view_layer.update()
    br.location.z += 1.381 - min_z_mundo([br])
    LOG["brujula_z"] = round(br.location.z, 3)


# ================================================================= asientos acojinados
ISLAS_ASIENTO = [  # (bbox mínimo, bbox máximo, tipo)
    ((0.24, 0.1, 0.88), (0.76, 0.6, 1.02), "cojin"),
    ((-0.76, 0.1, 0.88), (-0.24, 0.6, 1.02), "cojin"),
    ((-0.21, -0.27, 0.77), (0.21, 0.23, 0.91), "cojin"),
    ((0.24, 0.538, 0.995), (0.76, 0.762, 1.625), "respaldo"),
    ((-0.76, 0.538, 0.995), (-0.24, 0.762, 1.625), "respaldo"),
    ((-0.21, 0.171, 0.888), (0.21, 0.389, 1.512), "respaldo"),
]
MARCOS = []   # (centro, ejes[3], medias[3], bultos[3], tipo) en coordenadas de mundo


def _marco_isla(caras):
    vs = {v for f in caras for v in f.verts}
    c = sum((v.co for v in vs), Vector()) / len(vs)
    ejes = []
    for f in sorted(caras, key=lambda f: -f.calc_area()):
        n = f.normal.normalized()
        if all(abs(n.dot(a)) < 0.9 for a in ejes):
            ejes.append(n)
        if len(ejes) == 3:
            break
    medias = [max(abs((v.co - c).dot(a)) for v in vs) for a in ejes]
    return c, ejes, medias


def asientos():
    fi = ob("Interior_Fijo")
    mw = fi.matrix_world
    inv = mw.inverted()
    bm = bmesh.new()
    bm.from_mesh(fi.data)
    capa = bm.faces.layers.int.get("isla_tmp") or bm.faces.layers.int.new("isla_tmp")
    bm.faces.ensure_lookup_table()
    bm.normal_update()
    # islas
    vis, islas = set(), []
    for f in bm.faces:
        if f in vis:
            continue
        st, grp = [f], []
        vis.add(f)
        while st:
            g = st.pop(); grp.append(g)
            for e in g.edges:
                for h in e.link_faces:
                    if h not in vis:
                        vis.add(h); st.append(h)
        islas.append(grp)
    random.seed(4)
    hechos = 0
    MARCOS.clear()
    encontradas = []
    for num, (mn, mx, tipo) in enumerate(ISLAS_ASIENTO, start=1):
        mn_l, mx_l = inv @ Vector(mn), inv @ Vector(mx)
        lo = Vector([min(mn_l[k], mx_l[k]) for k in range(3)]); hi = Vector([max(mn_l[k], mx_l[k]) for k in range(3)])
        isla = None
        for g in islas:
            vs = [v.co for f in g for v in f.verts]
            a = Vector([min(q[k] for q in vs) for k in range(3)]); b = Vector([max(q[k] for q in vs) for k in range(3)])
            if (a - lo).length < 0.02 and (b - hi).length < 0.02:
                isla = g
                break
        if isla is None or len({v for f in isla for v in f.verts}) > 60:   # no está o ya está acojinado
            continue
        encontradas.append((num, tipo, isla, _marco_isla(isla)))
    for num, tipo, isla, (c, ejes, medias) in encontradas:
        for f in isla:
            f[capa] = num
        edges = list({e for f in isla for e in f.edges})
        bmesh.ops.subdivide_edges(bm, edges=edges, cuts=5, use_grid_fill=True)
        grp = [f for f in bm.faces if f[capa] == num]
        # bultos: arriba/frente según el tipo (en metros)
        arriba = max(range(3), key=lambda k: abs(ejes[k].z))
        frente = max((k for k in range(3) if k != arriba), key=lambda k: abs(ejes[k].y))
        lado = 3 - arriba - frente
        bultos = [0.0, 0.0, 0.0]
        if tipo == "cojin":
            bultos[arriba], bultos[frente], bultos[lado] = 0.055, 0.03, 0.018
        else:
            bultos[arriba], bultos[frente], bultos[lado] = 0.022, 0.065, 0.022
        vs = {v for f in grp for v in f.verts}
        orig = {v: v.co.copy() for v in vs}
        for v in vs:
            p = orig[v] - c
            t = [p.dot(ejes[k]) / medias[k] for k in range(3)]
            d = Vector()
            for k in range(3):
                if abs(t[k]) > 0.995:
                    i, j = [q for q in range(3) if q != k]
                    f_ = (1 - min(t[i] ** 2, 1)) * (1 - min(t[j] ** 2, 1))
                    d += ejes[k] * math.copysign(1, t[k]) * bultos[k] * f_
                    # arrugas de cuero gastado en las caras grandes
                    if bultos[k] > 0.02:
                        d += ejes[k] * math.copysign(1, t[k]) * random.uniform(-0.003, 0.002) * f_
            v.co = orig[v] + d
        MARCOS.append((mw @ c, [(mw.to_3x3() @ a).normalized() for a in ejes], medias, bultos, tipo, arriba, frente, lado))
        hechos += 1
    bm.faces.layers.int.remove(capa)
    bm.normal_update()
    bm.to_mesh(fi.data)
    bm.free()
    fi.data.update()
    G["uv_caja_obj"](fi, 2.5)
    for m in fi.modifiers:
        if m.type == 'BEVEL':
            m.width = 0.035
            m.segments = 4
            m.angle_limit = math.radians(50)
    LOG["cojines"] = hechos
    costuras()


def _punto_cara(c, ejes, medias, bultos, k, signo, ti, tj, i, j, extra=0.0):
    f_ = (1 - ti ** 2) * (1 - tj ** 2)
    return (c + ejes[k] * signo * (medias[k] + bultos[k] * f_ + extra) + ejes[i] * ti * medias[i] +
            ejes[j] * tj * medias[j])


def costuras():
    p = Pieza("ART_Asientos_Costuras", "Interior")
    for c, ejes, medias, bultos, tipo, arriba, frente, lado in MARCOS:
        # cara principal: arriba (cojín) o frente hacia la cabina (respaldo, normal hacia -Y)
        k = arriba if tipo == "cojin" else frente
        signo = 1.0 if tipo == "cojin" else (1.0 if ejes[frente].y < 0 else -1.0)
        if tipo == "cojin":
            signo = 1.0 if ejes[arriba].z > 0 else -1.0
        i, j = [q for q in range(3) if q != k]
        # pespunte alrededor de la cara (un poco adentro de la orilla redondeada)
        borde = []
        n = 12
        for lado_i in range(4):
            for s in range(n):
                t = -0.93 + 1.86 * s / n
                ti, tj = [(t, -0.93), (0.93, t), (-t, 0.93), (-0.93, -t)][lado_i]
                borde.append(_punto_cara(c, ejes, medias, bultos, k, signo, ti, tj, i, j, 0.002))
        p.tubo(borde, 0.0055, M["costura"], cerrado=True, seg=6)
        # botones de capitoné
        for ti in (-0.45, 0.45):
            for tj in (-0.4, 0.4):
                q = _punto_cara(c, ejes, medias, bultos, k, signo, ti, tj, i, j, -0.004)
                p.esfera(q, 0.013, M["costura"], seg=10, anillos=5)
        # costura central
        linea = [_punto_cara(c, ejes, medias, bultos, k, signo, 0.0, t / 10, i, j, -0.001)
                 for t in range(-8, 9)]
        p.tubo(linea, 0.004, M["costura"], seg=6)
    # resorte salido + hoyo en el respaldo del navegante (se conserva)
    base = Vector((-0.70, 0.66, 1.626))
    p.cilindro(base - Vector((0, 0, 0.002)), base + Vector((0, 0, 0.004)), 0.03, M["hueco"], seg=14)
    pts = []
    for s in range(60):
        t = s / 59
        a = t * 4.5 * 2 * math.pi
        pts.append(base + Vector((math.cos(a) * 0.018 - 0.025 * t, math.sin(a) * 0.018 - 0.01 * t, 0.085 * t)))
    p.tubo(pts, 0.0035, M["resorte"], seg=6)
    p.crear()


# ================================================================= volante: cinta pegada al aro
def volante():
    vol = ob("Volante")
    mw = vol.matrix_world
    c = mw.translation.copy()
    n = (mw.to_3x3() @ Vector((0, 0, 1))).normalized()
    a = (mw.to_3x3() @ Vector((1, 0, 0))).normalized()
    b = n.cross(a).normalized()
    p = Pieza("ART_Volante_Detalle", vol)
    p.cilindro(c + n * 0.068, c + n * 0.09, 0.062, M["goma"], seg=24)
    p.toro(c + n * 0.09, n, 0.058, 0.007, M["cromo"], seg=28, seg_r=6)
    p.cilindro(c + n * 0.089, c + n * 0.094, 0.03, M["rojo"], seg=20)
    p.cilindro(c + n * 0.094, c + n * 0.096, 0.012, M["cromo"], seg=12)
    abajo = Vector((0, 0, -1))
    d = (abajo - n * abajo.dot(n)).normalized()
    th0 = math.atan2(d.dot(b), d.dot(a))
    R_aro, r_tubo = 0.30, 0.035
    for dth in (0.0, math.radians(135), math.radians(-135)):
        for k in range(-3, 4):
            t = th0 + dth + k * 0.03
            radial = a * math.cos(t) + b * math.sin(t)
            tang = -a * math.sin(t) + b * math.cos(t)
            # anillo justo encima del tubo del aro: sin inclinación ni picos
            p.toro(c + radial * R_aro, tang, r_tubo + 0.0005, 0.0042, M["cinta"], seg=20, seg_r=6)
    p.crear()


# ================================================================= espejo retrovisor azul claro
def espejo():
    re_ = ob("Retrovisor_Interior")
    me = re_.data
    m = mat_color("TM_Espejo_Interior", (0.55, 0.82, 1.0), 0.08, 0.25, emision=(0.12, 0.22, 0.32))
    if m.name not in [x.name for x in me.materials if x]:
        me.materials.append(m)
    i = [x.name if x else "" for x in me.materials].index(m.name)
    i_cromo = [x.name if x else "" for x in me.materials].index("TM_Cromo")
    for poly in me.polygons:
        if poly.material_index == i_cromo:
            poly.material_index = i


# ================================================================= exterior
def salpicadera():
    car = ob("Carroceria")
    me = car.data
    mw = car.matrix_world
    bm = bmesh.new(); bm.from_mesh(me); bm.faces.ensure_lookup_table()
    vis, borrar = set(), []
    for f in bm.faces:
        if f in vis:
            continue
        st, grp = [f], []
        vis.add(f)
        while st:
            g = st.pop(); grp.append(g)
            for e in g.edges:
                for h in e.link_faces:
                    if h not in vis:
                        vis.add(h); st.append(h)
        pts = [mw @ v.co for g in grp for v in g.verts]
        lo = Vector([min(q[k] for q in pts) for k in range(3)]); hi = Vector([max(q[k] for q in pts) for k in range(3)])
        # repisa plana encima del arco delantero: |x| 0.725..1.15, y -2.225..-0.875, z 1.03..1.13
        axs = [abs(q.x) for q in pts]
        if abs(min(axs) - 0.725) < 0.02 and abs(max(axs) - 1.15) < 0.02 and abs(lo.y + 2.225) < 0.03 \
                and abs(hi.y + 0.875) < 0.03 and abs(lo.z - 1.03) < 0.02 and abs(hi.z - 1.13) < 0.02:
            borrar.extend(grp)
    vs = list({v for f in borrar for v in f.verts})
    bmesh.ops.delete(bm, geom=vs, context='VERTS')
    bm.to_mesh(me); bm.free(); me.update()
    LOG["repisa_borrada_vertices"] = len(vs)


def estribos():
    car = ob("Carroceria")
    me = car.data
    mw = car.matrix_world
    idx = [i for i, m in enumerate(me.materials) if m and m.name == "TM_Metal_Oscuro"]
    p = Pieza("ART_Soportes_Estribo", "Chasis")
    lados = 0
    for s in (1, -1):
        pts = [mw @ me.vertices[vi].co for poly in me.polygons if poly.material_index in idx
               for vi in poly.vertices if s * (mw @ me.vertices[vi].co).x > 0.9]
        pts = [q for q in pts if 0.55 < q.z < 0.65 and -0.3 < q.y < 0.5]
        if not pts:
            continue
        lados += 1
        ylo, yhi = min(q.y for q in pts), max(q.y for q in pts)
        xin = min(abs(q.x) for q in pts)
        zbajo = min(q.z for q in pts)
        for y in (ylo + 0.08, yhi - 0.08):
            p.tubo([(s * (xin + 0.12), y, zbajo - 0.004), (s * (xin + 0.02), y, zbajo - 0.03), (s * 0.6, y, 0.5)],
                   0.016, M["metal"], seg=8)
            p.caja((s * (xin + 0.12), y, zbajo - 0.006), (0.06, 0.05, 0.008), M["metal"])
            p.caja((s * 0.605, y, 0.5), (0.012, 0.06, 0.06), M["metal"])
    p.crear()
    LOG["estribos_lados"] = lados


def correr():
    bpy.context.window.scene = D.scenes["Camioneta"]
    G["preparar_materiales"]()
    bocina()
    tablero_derecho()
    asientos()
    volante()
    espejo()
    salpicadera()
    estribos()
    return LOG
