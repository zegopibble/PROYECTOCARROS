# Detalles artísticos de la camioneta (exterior + interior en primera persona).
# Solo AGREGA objetos nuevos "ART_*" como hijos de nodos existentes y cambia materiales/UVs;
# no renombra, mueve ni re-pivotea nada de lo que usa el juego.
import bpy, bmesh, math, os
from mathutils import Vector, Matrix

SC = bpy.data.scenes["Camioneta"]
DIR_TEX = os.path.join(os.path.dirname(bpy.data.filepath), "texturas")
LOG = {}


# ---------------------------------------------------------------- materiales
def srgb2lin(c):
    return tuple((x / 12.92) if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c)


def mat_color(nombre, color, rough=0.7, metal=0.0, emision=None):
    m = bpy.data.materials.get(nombre)
    if m is None:
        m = bpy.data.materials.new(nombre)
        m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF") or next(n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if emision:
        b.inputs["Emission Color"].default_value = (*emision, 1)
        b.inputs["Emission Strength"].default_value = 1.0
    m.diffuse_color = (*color, 1)
    return m


def cargar_img(archivo, color=True):
    ruta = os.path.join(DIR_TEX, archivo)
    img = bpy.data.images.get(archivo)
    if img is None:
        img = bpy.data.images.load(ruta)
    else:
        img.reload()
    img.colorspace_settings.name = 'sRGB' if color else 'Non-Color'
    return img


def mat_img(nombre, archivo, rough=0.8, metal=0.0, m=None):
    """Material con textura de imagen en Base Color (lo que glTF exporta como baseColorTexture)."""
    m = m or bpy.data.materials.get(nombre) or bpy.data.materials.new(nombre)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial"); out.location = (400, 0)
    b = nt.nodes.new("ShaderNodeBsdfPrincipled"); b.location = (100, 0)
    t = nt.nodes.new("ShaderNodeTexImage"); t.location = (-300, 0)
    t.image = cargar_img(archivo)
    nt.links.new(t.outputs[0], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    nt.links.new(b.outputs[0], out.inputs[0])
    return m


M = {}


def preparar_materiales():
    D = bpy.data.materials
    M["goma"] = D["TM_Goma"]
    M["cromo"] = D["TM_Cromo"]
    M["cromo_s"] = D["TM_Cromo_Sucio"]
    M["metal"] = D["TM_Metal_Oscuro"]
    M["resorte"] = D["TM_Resorte"]
    M["rojo"] = D["TM_Aguja_Roja"]
    M["dial"] = D["TM_Dial"]
    M["hueco"] = D["TM_Hueco"]
    M["cuero"] = D["TM_Asiento_Cuero"]
    M["tela"] = D["TM_Asiento_Tela"]
    M["plastico"] = mat_color("TM_Plastico_Negro", (0.045, 0.04, 0.035), 0.65)
    M["cinta"] = mat_color("TM_Cinta_Negra", (0.025, 0.025, 0.03), 0.55)
    M["costura"] = mat_color("TM_Costura", (0.2, 0.1, 0.05), 0.9)
    M["rejilla"] = mat_color("TM_Rejilla_Hueco", (0.015, 0.015, 0.018), 0.9)
    M["foco"] = mat_color("TM_Foco", (1.0, 0.93, 0.7), 0.3, emision=(1.0, 0.85, 0.5))
    M["vidrio_faro"] = mat_color("TM_Vidrio_Faro", (0.9, 0.92, 0.8), 0.05)
    M["radio_dial"] = mat_img("TM_Radio_Dial", "radio_dial.png", 0.4)
    M["radio_bocina"] = mat_img("TM_Radio_Bocina", "radio_bocina.png", 0.8)
    M["techo"] = mat_img("TM_Techo_Tela", "techo_tela.png", 0.95)
    M["tapete"] = mat_img("TM_Tapete", "tapete_hule.png", 0.9)
    M["antiderrapante"] = mat_img("TM_Pedal_Antiderrapante", "pedal_antiderrapante.png", 0.55, 0.6)
    M["dial_vel"] = mat_img("TM_Dial_Velocimetro", "dial_velocimetro.png", 0.5)
    M["dial_gas"] = mat_img("TM_Dial_Gasolina", "dial_gasolina.png", 0.5)
    M["dial_temp"] = mat_img("TM_Dial_Temperatura", "dial_temperatura.png", 0.5)
    M["dial_freno"] = mat_img("TM_Dial_Freno", "dial_freno.png", 0.5)
    M["dial_bruj"] = mat_img("TM_Dial_Brujula", "dial_brujula.png", 0.5)
    # los existentes pasan a usar textura (mismo nombre: no se rompe nada en Godot)
    mat_img("", "mapa_dibujado.png", 0.95, m=D["TM_Papel_Mapa"])
    mat_img("", "asiento_cuero.png", 0.75, m=D["TM_Asiento_Cuero"])
    mat_img("", "asiento_tela.png", 0.95, m=D["TM_Asiento_Tela"])


# ---------------------------------------------------------------- constructor de mallas
def alinear_z(d):
    """Matriz 3x3 que lleva el eje Z local a la dirección d."""
    d = Vector(d).normalized()
    return d.to_track_quat('Z', 'Y').to_matrix()


class Pieza:
    """Acumula primitivas (en coordenadas de mundo) y crea un solo objeto hijo de `padre`."""

    def __init__(self, nombre, padre):
        self.nombre = nombre
        self.padre = bpy.data.objects[padre] if isinstance(padre, str) else padre
        self.bm = bmesh.new()
        self.uv = self.bm.loops.layers.uv.new("UVMap")
        self.mats = []
        self.con_uv = set()

    def _mi(self, mat):
        if mat not in self.mats:
            self.mats.append(mat)
        return self.mats.index(mat)

    def _caras_de(self, verts):
        vs = set(verts)
        return [f for f in self.bm.faces if all(v in vs for v in f.verts)]

    def _asignar(self, verts, mat):
        i = self._mi(mat)
        for f in self._caras_de(verts):
            f.material_index = i
            f.smooth = True

    def caja(self, centro, tam, mat, rot=None):
        mtx = Matrix.Translation(Vector(centro)) @ (rot.to_4x4() if rot else Matrix.Identity(4)) @ \
            Matrix.Diagonal((*tam, 1))
        r = bmesh.ops.create_cube(self.bm, size=1.0, matrix=mtx)
        self._asignar(r["verts"], mat)
        for f in self._caras_de(r["verts"]):
            f.smooth = False
        return r["verts"]

    def cilindro(self, p0, p1, r0, mat, r1=None, seg=16, tapas=True):
        p0, p1 = Vector(p0), Vector(p1)
        d = p1 - p0
        mtx = Matrix.Translation((p0 + p1) / 2) @ alinear_z(d).to_4x4()
        res = bmesh.ops.create_cone(self.bm, cap_ends=tapas, cap_tris=False, segments=seg, radius1=r0,
                                    radius2=r1 if r1 is not None else r0, depth=d.length, matrix=mtx)
        self._asignar(res["verts"], mat)
        return res["verts"]

    def esfera(self, centro, r, mat, esc=(1, 1, 1), rot=None, seg=16, anillos=8, mitad=None):
        mtx = Matrix.Translation(Vector(centro)) @ (rot.to_4x4() if rot else Matrix.Identity(4)) @ \
            Matrix.Diagonal((*esc, 1))
        res = bmesh.ops.create_uvsphere(self.bm, u_segments=seg, v_segments=anillos, radius=r, matrix=mtx)
        vs = res["verts"]
        if mitad is not None:   # conserva solo el hemisferio hacia `mitad` (vector de mundo)
            c = Vector(centro)
            borrar = [v for v in vs if (v.co - c).dot(Vector(mitad)) < -1e-5]
            bmesh.ops.delete(self.bm, geom=borrar, context='VERTS')
            vs = [v for v in vs if v.is_valid]
        self._asignar(vs, mat)
        return vs

    def toro(self, centro, eje, R, r, mat, seg=24, seg_r=8):
        c = Vector(centro)
        rot = alinear_z(eje)
        anillos = []
        for i in range(seg):
            a = 2 * math.pi * i / seg
            radial = Vector((math.cos(a), math.sin(a), 0))
            anillo = []
            for j in range(seg_r):
                b = 2 * math.pi * j / seg_r
                p = radial * (R + r * math.cos(b)) + Vector((0, 0, r * math.sin(b)))
                anillo.append(self.bm.verts.new(c + rot @ p))
            anillos.append(anillo)
        vs = [v for a in anillos for v in a]
        for i in range(seg):
            a, b = anillos[i], anillos[(i + 1) % seg]
            for j in range(seg_r):
                self.bm.faces.new((a[j], b[j], b[(j + 1) % seg_r], a[(j + 1) % seg_r]))
        self._asignar(vs, mat)
        return vs

    def tubo(self, puntos, r, mat, cerrado=False, seg=8):
        P = [Vector(p) for p in puntos]
        n = len(P)
        anillos = []
        prev_normal = None
        for i in range(n):
            if cerrado:
                t = (P[(i + 1) % n] - P[i - 1]).normalized()
            else:
                t = (P[min(i + 1, n - 1)] - P[max(i - 1, 0)]).normalized()
            if prev_normal is None:
                aux = Vector((0, 0, 1)) if abs(t.z) < 0.9 else Vector((1, 0, 0))
                nrm = t.cross(aux).normalized()
            else:
                nrm = (prev_normal - t * prev_normal.dot(t)).normalized()
            prev_normal = nrm
            bin_ = t.cross(nrm)
            anillos.append([self.bm.verts.new(P[i] + r * (math.cos(2 * math.pi * j / seg) * nrm +
                                                         math.sin(2 * math.pi * j / seg) * bin_)) for j in range(seg)])
        tramos = n if cerrado else n - 1
        for i in range(tramos):
            a, b = anillos[i], anillos[(i + 1) % n]
            for j in range(seg):
                self.bm.faces.new((a[j], b[j], b[(j + 1) % seg], a[(j + 1) % seg]))
        if not cerrado:
            for a in (anillos[0], anillos[-1]):
                self.bm.faces.new(a if a is anillos[-1] else list(reversed(a)))
        vs = [v for a in anillos for v in a]
        self._asignar(vs, mat)
        return vs

    def quad(self, esquinas, mat, uvs=((0, 0), (1, 0), (1, 1), (0, 1))):
        vs = [self.bm.verts.new(Vector(p)) for p in esquinas]
        f = self.bm.faces.new(vs)
        f.material_index = self._mi(mat)
        for loop, uv in zip(f.loops, uvs):
            loop[self.uv].uv = uv
        self.con_uv.add(f)
        return vs

    def crear(self, escala_uv=3.0):
        bm = self.bm
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
        bm.normal_update()
        # UV de caja para lo que no trae UV propio
        for f in bm.faces:
            if f in self.con_uv:
                continue
            n = f.normal
            ax = max(range(3), key=lambda i: abs(n[i]))
            u_i, v_i = [(1, 2), (0, 2), (0, 1)][ax]
            for l in f.loops:
                l[self.uv].uv = (l.vert.co[u_i] * escala_uv, l.vert.co[v_i] * escala_uv)
        viejo = bpy.data.objects.get(self.nombre)
        if viejo:
            me_v = viejo.data
            bpy.data.objects.remove(viejo, do_unlink=True)
            if me_v and me_v.users == 0:
                bpy.data.meshes.remove(me_v)
        me = bpy.data.meshes.new(self.nombre)
        # a coordenadas locales del padre
        inv = self.padre.matrix_world.inverted()
        for v in bm.verts:
            v.co = inv @ v.co
        bm.normal_update()
        bm.to_mesh(me)
        bm.free()
        for m in self.mats:
            me.materials.append(m)
        ob = bpy.data.objects.new(self.nombre, me)
        for col in self.padre.users_collection:
            col.objects.link(ob)
        ob.parent = self.padre
        ob.matrix_parent_inverse = Matrix.Identity(4)
        ob.matrix_basis = Matrix.Identity(4)
        vl = bpy.context.window.view_layer
        for o in vl.objects:
            o.select_set(False)
        ob.select_set(True)
        vl.objects.active = ob
        try:
            bpy.ops.object.shade_auto_smooth(angle=math.radians(40))
        except Exception:
            pass
        LOG[self.nombre] = len(me.vertices)
        return ob


# ---------------------------------------------------------------- utilidades sobre mallas existentes
def islas(ob):
    me = ob.data
    bm = bmesh.new(); bm.from_mesh(me); bm.faces.ensure_lookup_table()
    vis, res = set(), []
    for f in bm.faces:
        if f.index in vis:
            continue
        st, grp = [f], []
        vis.add(f.index)
        while st:
            g = st.pop(); grp.append(g.index)
            for e in g.edges:
                for h in e.link_faces:
                    if h.index not in vis:
                        vis.add(h.index); st.append(h)
        res.append(grp)
    bm.free()
    return res


def bbox_mundo(ob, caras):
    mw = ob.matrix_world
    pts = [mw @ ob.data.vertices[i].co for fi in caras for i in ob.data.polygons[fi].vertices]
    return Vector([min(p[k] for p in pts) for k in range(3)]), Vector([max(p[k] for p in pts) for k in range(3)])


def caras_isla(ob, mat_nombre, cerca=None):
    """Caras con material mat_nombre, agrupadas por isla; si `cerca`, la isla con centro más cercano."""
    me = ob.data
    idx = [i for i, m in enumerate(me.materials) if m and m.name == mat_nombre]
    grupos = []
    for g in islas(ob):
        sel = [fi for fi in g if me.polygons[fi].material_index in idx]
        if sel:
            grupos.append(sel)
    if cerca is None:
        return grupos
    c = Vector(cerca)
    return min(grupos, key=lambda g: (sum(bbox_mundo(ob, g), Vector()) / 2 - c).length)


def asignar_mat(ob, caras, mat):
    me = ob.data
    if mat.name not in [m.name for m in me.materials if m]:
        me.materials.append(mat)
    i = [m.name if m else "" for m in me.materials].index(mat.name)
    for fi in caras:
        me.polygons[fi].material_index = i


def uv_capa(ob):
    me = ob.data
    if not me.uv_layers:
        me.uv_layers.new(name="UVMap")
    return me.uv_layers.active


def uv_plano(ob, caras, vista, ajustar=True, aspecto=1.0):
    """Proyección plana mirando desde `vista` (vector de mundo hacia el espectador)."""
    me = ob.data
    mw = ob.matrix_world
    nm = mw.to_3x3().inverted().transposed()
    vista = Vector(vista).normalized()
    mejor = max(caras, key=lambda fi: me.polygons[fi].area * max(0.0, (nm @ me.polygons[fi].normal).normalized().dot(vista)))
    n = (nm @ me.polygons[mejor].normal).normalized()
    arriba = Vector((0, 0, 1)) if abs(n.z) < 0.8 else Vector((0, 1, 0)) * -1
    u = arriba.cross(n).normalized() if abs(n.z) < 0.8 else Vector((-1, 0, 0))
    v = n.cross(u).normalized()
    pts = {i: mw @ me.vertices[i].co for fi in caras for i in me.polygons[fi].vertices}
    c = sum(pts.values(), Vector()) / len(pts)
    us = [(p - c).dot(u) for p in pts.values()]
    vs = [(p - c).dot(v) for p in pts.values()]
    cu, cv = (max(us) + min(us)) / 2, (max(vs) + min(vs)) / 2
    if ajustar:
        su, sv = max(us) - min(us), max(vs) - min(vs)
        s = max(su, sv / aspecto) if aspecto != 1.0 else max(su, sv)
        su, sv = (s, s * aspecto) if aspecto != 1.0 else (s, s)
    capa = uv_capa(ob)
    for fi in caras:
        for li in me.polygons[fi].loop_indices:
            p = mw @ me.vertices[me.loops[li].vertex_index].co
            capa.data[li].uv = (0.5 + ((p - c).dot(u) - cu) / su, 0.5 + ((p - c).dot(v) - cv) / sv)


def uv_caja_obj(ob, escala=2.0):
    me = ob.data
    capa = uv_capa(ob)
    for p in me.polygons:
        n = p.normal
        ax = max(range(3), key=lambda i: abs(n[i]))
        u_i, v_i = [(1, 2), (0, 2), (0, 1)][ax]
        for li in p.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            capa.data[li].uv = (co[u_i] * escala, co[v_i] * escala)


# ================================================================= EXTERIOR
def exterior():
    # ---- llantas con relieve y birlos (un solo objeto por rueda: vuela junto con la rueda)
    for clave in ("DI", "DD", "TI", "TD"):
        rueda = bpy.data.objects["DET_Rueda_" + clave]
        mn, mx = bbox_mundo(rueda, range(len(rueda.data.polygons)))
        c = (mn + mx) / 2
        s = 1 if c.x > 0 else -1
        R = (mx.z - mn.z) / 2
        p = Pieza("ART_Rueda_%s_Detalle" % clave, rueda)
        N = 30
        for fila, dx in ((0, 0.085), (1, -0.085)):
            for i in range(N):
                a = 2 * math.pi * (i + 0.5 * fila) / N
                radial = Vector((0, math.cos(a), math.sin(a)))
                tang = Vector((0, -math.sin(a), math.cos(a)))
                eje = Vector((1, 0, 0))
                base = Matrix((eje, tang, radial)).transposed()       # columnas: x=eje, y=tangente, z=radial
                giro = Matrix.Rotation(math.radians(14 if fila == 0 else -14), 3, 'Z')
                p.caja(Vector((c.x + dx, c.y, c.z)) + radial * (R - 0.006), (0.13, 0.05, 0.024), M["goma"],
                       rot=base @ giro)
        cara = (mx.x - 0.027) if s > 0 else (mn.x + 0.027)
        for i in range(5):
            a = 2 * math.pi * i / 5 + 0.3
            q = Vector((0, math.cos(a), math.sin(a))) * 0.115
            p0 = Vector((cara - s * 0.006, c.y + q.y, c.z + q.z))
            p.cilindro(p0, p0 + Vector((s * 0.03, 0, 0)), 0.018, M["cromo"], seg=6)
        p.toro(Vector((cara + s * 0.004, c.y, c.z)), (1, 0, 0), 0.2, 0.012, M["cromo_s"], seg=32, seg_r=6)
        p.crear()

    # ---- faros con lente abombado, reflector y foco
    for lado in ("I", "D"):
        faro = bpy.data.objects["DET_Faro_" + lado]
        cx = 0.9 if lado == "I" else -0.9
        p = Pieza("ART_Faro_%s_Detalle" % lado, faro)
        y0 = -2.417
        # reflector (cono abierto, normales hacia adentro)
        vs = p.cilindro((cx, y0, 1.02), (cx, y0 - 0.036, 1.02), 0.035, M["cromo"], r1=0.128, seg=24, tapas=False)
        bmesh.ops.reverse_faces(p.bm, faces=p._caras_de(vs))
        p.esfera((cx, y0 - 0.014, 1.02), 0.022, M["foco"], seg=12, anillos=6)
        p.esfera((cx, y0 - 0.036, 1.02), 0.136, M["vidrio_faro"], esc=(1, 0.3, 1), seg=24, anillos=12,
                 mitad=(0, -1, 0))
        p.toro((cx, y0 - 0.036, 1.02), (0, 1, 0), 0.138, 0.014, M["cromo_s"], seg=32, seg_r=8)
        # tornillos del bisel
        for k in range(4):
            a = math.pi / 4 + k * math.pi / 2
            q = Vector((math.cos(a), 0, math.sin(a))) * 0.138
            p.esfera(Vector((cx, y0 - 0.05, 1.02)) + q, 0.007, M["cromo"], seg=8, anillos=4)
        p.crear()

    carro = bpy.data.objects["Carroceria"]
    # ---- rejilla con profundidad: fondo negro + rejillas verticales (tipo panal)
    fondo = [g for g in caras_isla(carro, "TM_Metal_Oscuro") if (lambda b: b[0].y < -2.29 and b[1].y < -2.28 and b[0].z > 0.7 and b[1].z < 1.23)(bbox_mundo(carro, g))]
    for g in fondo:
        asignar_mat(carro, g, M["rejilla"])
    p = Pieza("ART_Rejilla", carro)
    for x in (-0.52, -0.39, -0.26, -0.13, 0.13, 0.26, 0.39, 0.52):
        p.caja((x, -2.38, 0.975), (0.016, 0.05, 0.46), M["cromo_s"])
    # emblema
    p.cilindro((0, -2.42, 1.17), (0, -2.428, 1.17), 0.032, M["cromo"], seg=20)
    p.cilindro((0, -2.428, 1.17), (0, -2.431, 1.17), 0.022, M["rojo"], seg=20)
    p.crear()

    # ---- manijas 3D de las puertas
    p = Pieza("ART_Manijas_Exterior", carro)
    for s in (1, -1):
        p.caja((s * 1.013, 0.52, 1.225), (0.008, 0.13, 0.036), M["cromo_s"])
        for y in (0.47, 0.57):
            p.caja((s * 1.027, y, 1.225), (0.024, 0.014, 0.016), M["cromo"])
        p.cilindro((s * 1.04, 0.445, 1.225), (s * 1.04, 0.595, 1.225), 0.011, M["cromo"], seg=10)
        p.cilindro((s * 1.012, 0.625, 1.225), (s * 1.024, 0.625, 1.225), 0.012, M["cromo"], seg=12)
        p.cilindro((s * 1.024, 0.625, 1.225), (s * 1.026, 0.625, 1.225), 0.006, M["hueco"], seg=8)
    p.crear()

    # ---- empaques de goma negros en ventanas y parabrisas
    p = Pieza("ART_Empaques_Goma", carro)
    for s in (1, -1):
        x = s * 0.95
        p.tubo([(x, -0.69, 1.315), (x, 0.725, 1.315), (x, 0.725, 1.995), (x, -0.54, 1.995)], 0.012, M["goma"],
               cerrado=True)
    pb = bpy.data.objects["DET_Parabrisas"]
    pts = [pb.matrix_world @ v.co for v in pb.data.vertices]
    centro = sum(pts, Vector()) / len(pts)
    esquinas = []
    for sx in (1, -1):
        for sz in (1, -1):
            grupo = [q for q in pts if (q.x - centro.x) * sx > 0 and (q.z - centro.z) * sz > 0]
            esquinas.append(sum(grupo, Vector()) / len(grupo))
    # esquinas: 0 (+x,+z) 1 (+x,-z) 2 (-x,+z) 3 (-x,-z) -> recorrido en anillo
    loop = [esquinas[i] + (esquinas[i] - centro).normalized() * 0.004 for i in (1, 0, 2, 3)]
    p.tubo(loop, 0.014, M["goma"], cerrado=True)
    p.tubo([(0.615, 0.83, 1.44), (0.615, 0.83, 1.96), (-0.615, 0.83, 1.96), (-0.615, 0.83, 1.44)], 0.013, M["goma"],
           cerrado=True)
    p.crear()


# ================================================================= INTERIOR
def tablero():
    tab = bpy.data.objects["Tablero"]
    p = Pieza("ART_Tablero_Detalle", tab)
    # visera curva sobre los instrumentos del conductor (media caña con grosor)
    cx, cz, R, ex = 0.5, 1.215, 0.17, 2.3
    seg = 20
    y0, y1 = -0.432, -0.345
    ext, inn = [], []
    for i in range(seg + 1):
        a = math.pi * i / seg
        for rr, lst in ((R, ext), (R - 0.012, inn)):
            lst.append([p.bm.verts.new((cx + math.cos(a) * rr * ex, y, cz + math.sin(a) * rr)) for y in (y0, y1)])
    caras = []
    for i in range(seg):
        caras.append(p.bm.faces.new((ext[i][0], ext[i + 1][0], ext[i + 1][1], ext[i][1])))
        caras.append(p.bm.faces.new((inn[i][1], inn[i + 1][1], inn[i + 1][0], inn[i][0])))
        caras.append(p.bm.faces.new((ext[i][1], ext[i + 1][1], inn[i + 1][1], inn[i][1])))
    for k in (0, seg):
        caras.append(p.bm.faces.new((ext[k][0], ext[k][1], inn[k][1], inn[k][0]) if k == 0 else
                                    (inn[k][0], inn[k][1], ext[k][1], ext[k][0])))
    for f in caras:
        f.material_index = p._mi(M["plastico"])
        f.smooth = True
    # radio antigua
    p.caja((-0.05, -0.425, 1.205), (0.33, 0.04, 0.135), M["cromo_s"])
    p.caja((-0.05, -0.403, 1.205), (0.31, 0.006, 0.115), M["plastico"])
    yq = -0.3995
    p.quad([(0.045, yq, 1.212), (-0.145, yq, 1.212), (-0.145, yq, 1.2595), (0.045, yq, 1.2595)], M["radio_dial"])
    p.quad([(-0.03, yq, 1.155), (-0.145, yq, 1.155), (-0.145, yq, 1.2), (-0.03, yq, 1.2)], M["radio_bocina"],
           uvs=((0, 0), (1, 0), (1, 0.39), (0, 0.39)))
    for i, x in enumerate((-0.005, 0.015, 0.035, 0.055 - 0.01)):
        p.caja((x - 0.012, -0.392 if i != 1 else -0.396, 1.177), (0.016, 0.018, 0.03), M["dial"])
    for x in (-0.178, 0.078):
        p.cilindro((x, -0.40, 1.205), (x, -0.378, 1.205), 0.024, M["plastico"], seg=16)
        p.cilindro((x, -0.378, 1.205), (x, -0.375, 1.205), 0.015, M["cromo"], seg=16)
        p.caja((x, -0.3745, 1.218), (0.004, 0.002, 0.012), M["dial"])
    # interruptores de palanca y jalador del ahogador
    for x in (0.27, 0.33, 0.67, 0.73):
        p.cilindro((x, -0.432, 1.105), (x, -0.42, 1.105), 0.013, M["cromo"], seg=12)
        p.cilindro((x, -0.42, 1.105), (x, -0.392, 1.126), 0.0045, M["cromo"], seg=8)
        p.esfera((x, -0.391, 1.127), 0.007, M["plastico"], seg=8, anillos=4)
    p.cilindro((0.84, -0.432, 1.11), (0.84, -0.40, 1.11), 0.005, M["cromo"], seg=8)
    p.cilindro((0.84, -0.40, 1.11), (0.84, -0.385, 1.11), 0.017, M["plastico"], seg=16)
    p.caja((0.84, -0.433, 1.14), (0.05, 0.004, 0.016), M["dial"])
    # forro de la columna de dirección + palanca de direccionales
    c = Vector((0.5, -0.2, 1.42))
    n = Vector((0, 0.866, 0.5))
    p.cilindro(c - n * 0.13, c - n * 0.33, 0.05, M["plastico"], r1=0.062, seg=16)
    a = c - n * 0.15
    p.cilindro(a + Vector((0.045, 0, 0)), a + Vector((0.2, 0.03, -0.03)), 0.007, M["metal"], seg=8)
    p.esfera(a + Vector((0.2, 0.03, -0.03)), 0.014, M["plastico"], esc=(1.6, 1, 1), seg=10, anillos=6)
    # cables extra colgando bajo el tablero (manojo con cinta)
    for k, (x, col) in enumerate(((-0.25, "TM_Cable_Rojo"), (-0.27, "TM_Cable_Amarillo"), (-0.23, "TM_Cable_Azul"))):
        m = bpy.data.materials[col]
        p.tubo([(x, -0.5, 1.075), (x + 0.01, -0.47, 0.99 - k * 0.01), (x - 0.03, -0.43, 0.93 - k * 0.02),
                (x - 0.06, -0.47, 0.96)], 0.006, m)
    p.cilindro((-0.25, -0.49, 1.05), (-0.25, -0.485, 1.02), 0.02, M["cinta"], seg=10)
    p.crear()


def instrumentos():
    # tablero / asientos: UV de caja para las texturas de cuero y tela (antes de los UV de las carátulas)
    for n, e in (("Interior_Fijo", 2.5), ("Tablero", 2.5), ("Asiento_Conductor_Roto", 3.0)):
        uv_caja_obj(bpy.data.objects[n], e)
    vel = bpy.data.objects["Velocimetro"]
    g = caras_isla(vel, "TM_Dial")[0]
    asignar_mat(vel, g, M["dial_vel"]); uv_plano(vel, g, (0, 1, 0))
    tab = bpy.data.objects["Tablero"]
    for cerca, m in (((0.18, -0.43, 1.22), M["dial_gas"]), ((0.82, -0.43, 1.22), M["dial_temp"])):
        g = caras_isla(tab, "TM_Dial", cerca=cerca)
        asignar_mat(tab, g, m); uv_plano(tab, g, (0, 1, 0))
    man = bpy.data.objects["Manometro_Freno"]
    g = caras_isla(man, "TM_Dial")[0]
    asignar_mat(man, g, M["dial_freno"]); uv_plano(man, g, (0, 1, 0.3))
    bru = bpy.data.objects["Brujula"]
    g = caras_isla(bru, "TM_Dial")[0]
    asignar_mat(bru, g, M["dial_bruj"]); uv_plano(bru, g, (0, 0, 1))
    mapa = bpy.data.objects["Mapa"]
    g = list(range(len(mapa.data.polygons)))
    uv_plano(mapa, g, (0, 0.66, 0.75), aspecto=1024 / 896)


def volante():
    vol = bpy.data.objects["Volante"]
    mw = vol.matrix_world
    c = mw.translation.copy()
    n = (mw.to_3x3() @ Vector((0, 0, 1))).normalized()
    a = (mw.to_3x3() @ Vector((1, 0, 0))).normalized()
    b = n.cross(a).normalized()
    p = Pieza("ART_Volante_Detalle", vol)
    # claxon
    p.cilindro(c + n * 0.068, c + n * 0.09, 0.062, M["goma"], seg=24)
    p.toro(c + n * 0.09, n, 0.058, 0.007, M["cromo"], seg=28, seg_r=6)
    p.cilindro(c + n * 0.089, c + n * 0.094, 0.03, M["rojo"], seg=20)
    p.cilindro(c + n * 0.094, c + n * 0.096, 0.012, M["cromo"], seg=12)
    # cinta aislante enrollada en el aro (lejos de donde agarran las manos: 3 y 9)
    abajo = Vector((0, 0, -1))
    d = (abajo - n * abajo.dot(n)).normalized()
    th0 = math.atan2(d.dot(b), d.dot(a))
    for dth in (0.0, math.radians(135), math.radians(-135)):
        th = th0 + dth
        for k in range(-2, 3):
            t = th + k * 0.038
            radial = a * math.cos(t) + b * math.sin(t)
            tang = -a * math.sin(t) + b * math.cos(t)
            eje = (tang + n * 0.12 * (1 if k % 2 else -1)).normalized()
            p.toro(c + radial * 0.30, eje, 0.039, 0.0055, M["cinta"], seg=14, seg_r=6)
        # puntita de cinta despegada
        t = th + 3 * 0.038
        radial = a * math.cos(t) + b * math.sin(t)
        tang = -a * math.sin(t) + b * math.cos(t)
        q0 = c + radial * 0.339
        p.quad([q0, q0 + tang * 0.025, q0 + tang * 0.03 + radial * 0.025, q0 + radial * 0.02], M["cinta"])
    p.crear()


def pedales():
    fre = bpy.data.objects["Pedal_Freno"]
    g = max(caras_isla(fre, "TM_Oxido"), key=lambda gg: sum(fre.data.polygons[fi].area for fi in gg))
    asignar_mat(fre, g, M["antiderrapante"])
    me = fre.data
    capa = uv_capa(fre)
    for fi in g:
        for li in me.polygons[fi].loop_indices:
            co = fre.matrix_world @ me.vertices[me.loops[li].vertex_index].co
            capa.data[li].uv = (co.x * 5.0, (co.y + co.z) * 3.6)
    for nombre, x, alto in (("Pedal_Freno", 0.15, 0.0), ("Pedal_Acelerador", -0.15, 0.0)):
        ped = bpy.data.objects[nombre]
        p = Pieza("ART_%s_Varilla" % nombre, ped)
        p.cilindro((x, -0.53, 0.86), (x, -0.43, 0.67), 0.008, M["cromo_s"], seg=10)
        p.cilindro((x, -0.53, 0.86), (x, -0.545, 0.885), 0.014, M["metal"], seg=10)
        p.crear()
    p = Pieza("ART_Pedales_Piso", "Interior")
    p.caja((0, -0.50, 0.7035), (0.84, 0.44, 0.007), M["tapete"])
    for x in (0.15, -0.15):
        p.cilindro((x, -0.43, 0.70), (x, -0.432, 0.745), 0.032, M["goma"], r1=0.012, seg=14)
    p.crear()
    tap = bpy.data.objects["ART_Pedales_Piso"]
    me = tap.data
    capa = uv_capa(tap)
    for poly in me.polygons:
        if poly.material_index == [m.name for m in me.materials].index("TM_Tapete"):
            for li in poly.loop_indices:
                co = tap.matrix_world @ me.vertices[me.loops[li].vertex_index].co
                capa.data[li].uv = ((co.x + 0.42) / 0.84, (co.y + 0.72) / 0.44)


def cabina():
    p = Pieza("ART_Cabina_Detalle", "Interior")
    # cielo / techo interior con tapiz
    p.quad([(0.89, -0.53, 2.042), (-0.89, -0.53, 2.042), (-0.89, 0.8, 2.042), (0.89, 0.8, 2.042)], M["techo"],
           uvs=((0, 0), (3.6, 0), (3.6, 2.7), (0, 2.7)))
    for y in (-0.15, 0.3):
        p.caja((0, y, 2.036), (1.76, 0.03, 0.012), M["techo"])
    p.cilindro((0, 0.45, 2.042), (0, 0.45, 2.025), 0.045, M["dial"], seg=20)
    p.cilindro((0, 0.45, 2.042), (0, 0.45, 2.03), 0.052, M["cromo_s"], seg=20)
    # agarradera frente al navegante (en el techo)
    x = -0.62
    p.tubo([(x, -0.42, 2.04), (x, -0.40, 1.975), (x, -0.36, 1.96), (x, -0.18, 1.96), (x, -0.14, 1.975),
            (x, -0.12, 2.04)], 0.013, M["goma"])
    for y in (-0.42, -0.12):
        p.caja((x, y, 2.036), (0.04, 0.05, 0.012), M["cromo_s"])
    # puertas por dentro
    for s in (1, -1):
        xp = s * 0.906
        p.caja((xp, 0.12, 1.045), (0.008, 0.96, 0.42), M["tela"])
        xs = s * 0.9015
        p.tubo([(xs, -0.355, 0.835), (xs, 0.595, 0.835), (xs, 0.595, 1.255), (xs, -0.355, 1.255)], 0.006, M["costura"],
               cerrado=True)
        p.caja((s * 0.873, 0.06, 1.145), (0.06, 0.5, 0.05), M["cuero"])
        p.caja((s * 0.89, 0.06, 1.105), (0.03, 0.4, 0.04), M["plastico"])
        p.caja((s * 0.898, -0.30, 1.235), (0.008, 0.075, 0.038), M["cromo_s"])
        p.caja((s * 0.884, -0.285, 1.235), (0.012, 0.085, 0.014), M["cromo"])
        p.cilindro((s * 0.902, 0.40, 0.98), (s * 0.884, 0.40, 0.98), 0.016, M["cromo"], seg=14)
        p.caja((s * 0.882, 0.435, 0.968), (0.008, 0.08, 0.015), M["cromo"],
               rot=Matrix.Rotation(math.radians(-25 * s), 3, 'X'))
        p.cilindro((s * 0.878, 0.47, 0.953), (s * 0.845, 0.47, 0.953), 0.011, M["plastico"], seg=12)
        p.cilindro((s * 0.9, 0.55, 1.29), (s * 0.9, 0.55, 1.335), 0.008, M["cromo_s"], seg=10)
        p.esfera((s * 0.9, 0.55, 1.337), 0.011, M["cromo_s"], seg=10, anillos=5)
    p.crear()


def asientos():
    fijo = bpy.data.objects["Interior_Fijo"]
    for m in fijo.modifiers:
        if m.type == 'BEVEL':
            m.width = 0.028
            m.segments = 4
            m.angle_limit = math.radians(40)
            m.use_clamp_overlap = True
    p = Pieza("ART_Asientos_Costuras", "Interior")
    cojines = [((0.24, 0.1, 0.88), (0.76, 0.6, 1.02)), ((-0.76, 0.1, 0.88), (-0.24, 0.6, 1.02)),
               ((-0.21, -0.27, 0.77), (0.21, 0.23, 0.91))]
    e, r = 0.011, 0.0065
    for mn, mx in cojines:
        mn, mx = Vector(mn), Vector(mx)
        z = mx.z - e
        p.tubo([(mn.x + e, mn.y + e, z), (mx.x - e, mn.y + e, z), (mx.x - e, mx.y - e, z), (mn.x + e, mx.y - e, z)],
               r, M["costura"], cerrado=True, seg=6)
        for t in (1 / 3, 2 / 3):
            x = mn.x + (mx.x - mn.x) * t
            p.tubo([(x, mn.y + 0.03, mx.z + 0.001), (x, mx.y - 0.03, mx.z + 0.001)], 0.004, M["costura"], seg=6)
    # respaldos: costuras en la cara delantera (inclinada)
    respaldos = [((0.24, 0.538, 0.995), (0.76, 0.762, 1.625)), ((-0.76, 0.538, 0.995), (-0.24, 0.762, 1.625)),
                 ((-0.21, 0.171, 0.888), (0.21, 0.389, 1.512))]
    fijo_m = fijo.data
    for mn, mx in respaldos:
        mn, mx = Vector(mn), Vector(mx)
        # cara delantera: la de mayor área con normal hacia -Y dentro de la caja
        mejor = None
        for poly in fijo_m.polygons:
            cen = fijo.matrix_world @ poly.center
            if all(mn[k] - 0.01 <= cen[k] <= mx[k] + 0.01 for k in range(3)):
                nn = (fijo.matrix_world.to_3x3() @ poly.normal).normalized()
                if nn.y < -0.8 and (mejor is None or poly.area > mejor[0]):
                    mejor = (poly.area, poly, nn)
        if mejor is None:
            continue
        _, poly, nn = mejor
        vs = [fijo.matrix_world @ fijo_m.vertices[i].co for i in poly.vertices]
        cen = sum(vs, Vector()) / len(vs)
        ins = [q + (cen - q).normalized() * 0.016 + nn * 0.002 for q in vs]
        p.tubo(ins, r, M["costura"], cerrado=True, seg=6)
        abajo = sorted(vs, key=lambda q: q.z)[:2]
        arriba = sorted(vs, key=lambda q: q.z)[2:]
        abajo.sort(key=lambda q: q.x); arriba.sort(key=lambda q: q.x)
        for t in (1 / 3, 2 / 3):
            q0 = abajo[0].lerp(abajo[1], t) + nn * 0.003 + Vector((0, 0, 0.03))
            q1 = arriba[0].lerp(arriba[1], t) + nn * 0.003 - Vector((0, 0, 0.03))
            p.tubo([q0, q1], 0.004, M["costura"], seg=6)
    # resorte salido en el respaldo del navegante + hoyo
    base = Vector((-0.70, 0.66, 1.626))
    p.cilindro(base - Vector((0, 0, 0.002)), base + Vector((0, 0, 0.001)), 0.03, M["hueco"], seg=14)
    pts = []
    for i in range(60):
        t = i / 59
        a = t * 4.5 * 2 * math.pi
        pts.append(base + Vector((math.cos(a) * 0.018 - 0.025 * t, math.sin(a) * 0.018 - 0.01 * t, 0.085 * t)))
    p.tubo(pts, 0.0035, M["resorte"], seg=6)
    p.crear()


def correr():
    bpy.context.window.scene = SC
    preparar_materiales()
    exterior()
    tablero()
    instrumentos()
    volante()
    pedales()
    cabina()
    asientos()
    return LOG
