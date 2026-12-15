# Arte del exterior de la camioneta: UVs, bisel + suavizado y pintura procedural horneada.
# Se ejecuta dentro de Blender (camioneta.blend, escena "Camioneta").
import bpy, os, math

SC = bpy.data.scenes["Camioneta"]
DIR_TEX = os.path.join(os.path.dirname(bpy.data.filepath), "texturas")
os.makedirs(DIR_TEX, exist_ok=True)

PINTADAS = {  # objeto -> resolución del horneado
    "Carroceria": 2048,
    "DET_Capo": 1024,
    "DET_PuertaTrasera": 1024,
}
BISEL = ["Carroceria", "DET_Capo", "DET_PuertaTrasera", "DET_Parachoques_Del", "DET_Retrovisor_I", "DET_Retrovisor_D",
         "Chasis", "Tablero", "Guantera_Puerta", "Interior_Fijo", "Portapapeles", "Retrovisor_Interior"]


def activar(objs):
    vl = bpy.context.window.view_layer
    for o in vl.objects:
        if o:
            o.select_set(False)
    for o in objs:
        o.hide_set(False)
        o.select_set(True)
    vl.objects.active = objs[0]


def uv_inteligente(ob):
    if ob.data.uv_layers:
        return
    ob.data.uv_layers.new(name="UVMap")
    activar([ob])
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.006)
    bpy.ops.object.mode_set(mode='OBJECT')


def bisel(ob, ancho=0.012):
    if any(m.type == 'BEVEL' for m in ob.modifiers):
        return
    b = ob.modifiers.new("Bisel", 'BEVEL')
    b.width = ancho
    b.segments = 2
    b.limit_method = 'ANGLE'
    b.angle_limit = math.radians(35)
    b.use_clamp_overlap = True
    b.harden_normals = False
    activar([ob])
    try:
        bpy.ops.object.shade_auto_smooth(angle=math.radians(35))
    except Exception:
        ob.data.shade_smooth()


# ---------------------------------------------------------------- material de pintura procedural
def nodo(nt, tipo, x, y, **props):
    n = nt.nodes.new(tipo)
    n.location = (x, y)
    for k, v in props.items():
        setattr(n, k, v)
    return n


def material_pintura(nombre, base=(0.22, 0.50, 0.48)):
    """Pintura teal con óxido orgánico, bordes despintados, suciedad abajo y parches de color.
    Devuelve (material, nodo_color_final, nodo_rugosidad_final)."""
    m = bpy.data.materials.get(nombre) or bpy.data.materials.new(nombre)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    L = nt.links
    salida = nodo(nt, "ShaderNodeOutputMaterial", 1400, 0)
    bsdf = nodo(nt, "ShaderNodeBsdfPrincipled", 1100, 0)
    L.new(bsdf.outputs[0], salida.inputs[0])
    coord = nodo(nt, "ShaderNodeTexCoord", -1400, 0)
    # -- óxido: ruido grande + detalle, recortado con rampa
    n1 = nodo(nt, "ShaderNodeTexNoise", -1100, 300)
    n1.inputs["Scale"].default_value = 2.2
    n1.inputs["Detail"].default_value = 12.0
    n1.inputs["Roughness"].default_value = 0.62
    n1.inputs["Distortion"].default_value = 0.35
    L.new(coord.outputs["Object"], n1.inputs["Vector"])
    r1 = nodo(nt, "ShaderNodeValToRGB", -850, 300)
    r1.color_ramp.elements[0].position = 0.565
    r1.color_ramp.elements[1].position = 0.635
    L.new(n1.outputs["Fac"], r1.inputs["Fac"])
    # color del óxido: café con manchas oscuras
    n2 = nodo(nt, "ShaderNodeTexNoise", -1100, 600)
    n2.inputs["Scale"].default_value = 14.0
    n2.inputs["Detail"].default_value = 6.0
    L.new(coord.outputs["Object"], n2.inputs["Vector"])
    r2 = nodo(nt, "ShaderNodeValToRGB", -850, 600)
    r2.color_ramp.elements[0].color = (0.20, 0.07, 0.03, 1)
    r2.color_ramp.elements[1].color = (0.58, 0.25, 0.08, 1)
    L.new(n2.outputs["Fac"], r2.inputs["Fac"])
    # -- bordes despintados: diferencia entre la normal biselada y la real
    bev = nodo(nt, "ShaderNodeBevel", -1100, -100)
    bev.samples = 8
    bev.inputs["Radius"].default_value = 0.03
    geo = nodo(nt, "ShaderNodeNewGeometry", -1100, -300)
    dot = nodo(nt, "ShaderNodeVectorMath", -850, -150, operation='DOT_PRODUCT')
    L.new(bev.outputs[0], dot.inputs[0])
    L.new(geo.outputs["Normal"], dot.inputs[1])
    n3 = nodo(nt, "ShaderNodeTexNoise", -1100, -500)
    n3.inputs["Scale"].default_value = 30.0
    n3.inputs["Detail"].default_value = 4.0
    L.new(coord.outputs["Object"], n3.inputs["Vector"])
    mezcla_b = nodo(nt, "ShaderNodeMath", -650, -250, operation='SUBTRACT')
    mezcla_b.inputs[0].default_value = 1.0
    L.new(dot.outputs["Value"], mezcla_b.inputs[1])            # 0 plano … >0 en el borde
    borde_ruido = nodo(nt, "ShaderNodeMath", -450, -300, operation='MULTIPLY')
    L.new(mezcla_b.outputs[0], borde_ruido.inputs[0])
    L.new(n3.outputs["Fac"], borde_ruido.inputs[1])
    r3 = nodo(nt, "ShaderNodeValToRGB", -250, -300)
    r3.color_ramp.elements[0].position = 0.010
    r3.color_ramp.elements[1].position = 0.045
    L.new(borde_ruido.outputs[0], r3.inputs["Fac"])
    # -- suciedad abajo (altura en coordenadas del objeto) + oclusión
    sep = nodo(nt, "ShaderNodeSeparateXYZ", -1100, -750)
    L.new(coord.outputs["Object"], sep.inputs[0])
    r4 = nodo(nt, "ShaderNodeMapRange", -850, -750)
    r4.inputs["From Min"].default_value = -0.55
    r4.inputs["From Max"].default_value = 0.15
    r4.inputs["To Min"].default_value = 1.0
    r4.inputs["To Max"].default_value = 0.0
    L.new(sep.outputs["Z"], r4.inputs["Value"])
    ao = nodo(nt, "ShaderNodeAmbientOcclusion", -1100, -950)
    ao.inputs["Distance"].default_value = 0.25
    ao.samples = 8
    inv_ao = nodo(nt, "ShaderNodeMath", -850, -950, operation='SUBTRACT')
    inv_ao.inputs[0].default_value = 1.0
    L.new(ao.outputs["AO"], inv_ao.inputs[1])
    n5 = nodo(nt, "ShaderNodeTexNoise", -1100, -1150)
    n5.inputs["Scale"].default_value = 6.0
    L.new(coord.outputs["Object"], n5.inputs["Vector"])
    sucio = nodo(nt, "ShaderNodeMath", -650, -800, operation='MAXIMUM')
    L.new(r4.outputs[0], sucio.inputs[0])
    L.new(inv_ao.outputs[0], sucio.inputs[1])
    sucio2 = nodo(nt, "ShaderNodeMath", -450, -850, operation='MULTIPLY')
    L.new(sucio.outputs[0], sucio2.inputs[0])
    L.new(n5.outputs["Fac"], sucio2.inputs[1])
    sucio3 = nodo(nt, "ShaderNodeMath", -250, -850, operation='MULTIPLY', use_clamp=True)
    sucio3.inputs[1].default_value = 1.4
    L.new(sucio2.outputs[0], sucio3.inputs[0])
    # -- parches de color (pintura retocada) con voronoi
    vor = nodo(nt, "ShaderNodeTexVoronoi", -1100, 900)
    vor.inputs["Scale"].default_value = 1.6
    L.new(coord.outputs["Object"], vor.inputs["Vector"])
    r6 = nodo(nt, "ShaderNodeValToRGB", -850, 900)
    r6.color_ramp.interpolation = 'CONSTANT'
    r6.color_ramp.elements[0].color = (0, 0, 0, 1)
    r6.color_ramp.elements[1].position = 0.86
    r6.color_ramp.elements[1].color = (1, 1, 1, 1)
    L.new(vor.outputs["Color"], r6.inputs["Fac"])
    # -- pintura base con variación sutil
    n7 = nodo(nt, "ShaderNodeTexNoise", -1100, 1150)
    n7.inputs["Scale"].default_value = 3.0
    L.new(coord.outputs["Object"], n7.inputs["Vector"])
    r7 = nodo(nt, "ShaderNodeValToRGB", -850, 1150)
    r7.color_ramp.elements[0].color = (base[0] * 0.85, base[1] * 0.85, base[2] * 0.85, 1)
    r7.color_ramp.elements[1].color = (min(base[0] * 1.12, 1), min(base[1] * 1.08, 1), min(base[2] * 1.08, 1), 1)
    L.new(n7.outputs["Fac"], r7.inputs["Fac"])
    parche = nodo(nt, "ShaderNodeMix", -450, 1000, data_type='RGBA', blend_type='MIX')
    parche.inputs[0].default_value = 0.0
    L.new(r6.outputs["Color"], parche.inputs[0])
    L.new(r7.outputs["Color"], parche.inputs[6])
    parche.inputs[7].default_value = (base[0] * 0.70, base[1] * 0.92, base[2] * 0.80, 1)   # retoque verdoso
    # capas: pintura -> bordes (primer gris claro) -> óxido -> suciedad
    c_borde = nodo(nt, "ShaderNodeMix", -50, 600, data_type='RGBA', blend_type='MIX')
    L.new(r3.outputs["Color"], c_borde.inputs[0])
    L.new(parche.outputs[2], c_borde.inputs[6])
    c_borde.inputs[7].default_value = (0.74, 0.72, 0.66, 1)
    c_oxido = nodo(nt, "ShaderNodeMix", 200, 600, data_type='RGBA', blend_type='MIX')
    L.new(r1.outputs["Color"], c_oxido.inputs[0])
    L.new(c_borde.outputs[2], c_oxido.inputs[6])
    L.new(r2.outputs["Color"], c_oxido.inputs[7])
    c_sucio = nodo(nt, "ShaderNodeMix", 450, 600, data_type='RGBA', blend_type='MULTIPLY')
    L.new(sucio3.outputs[0], c_sucio.inputs[0])
    L.new(c_oxido.outputs[2], c_sucio.inputs[6])
    c_sucio.inputs[7].default_value = (0.42, 0.33, 0.24, 1)
    color_final = c_sucio
    # rugosidad: pintura 0.45, borde 0.35, óxido 0.9, suciedad 0.85
    rg1 = nodo(nt, "ShaderNodeMix", 200, -300, data_type='FLOAT')
    L.new(r1.outputs["Color"], rg1.inputs[0])
    rg1.inputs[2].default_value = 0.45
    rg1.inputs[3].default_value = 0.92
    rg2 = nodo(nt, "ShaderNodeMix", 450, -300, data_type='FLOAT')
    L.new(sucio3.outputs[0], rg2.inputs[0])
    L.new(rg1.outputs[0], rg2.inputs[2])
    rg2.inputs[3].default_value = 0.85
    rug_final = rg2
    L.new(color_final.outputs[2], bsdf.inputs["Base Color"])
    L.new(rug_final.outputs[0], bsdf.inputs["Roughness"])
    return m, color_final, rug_final, bsdf, salida


def hornear(ob, res):
    """Hornea color y rugosidad de la pintura procedural a PNGs y deja un material con esas imágenes."""
    nombre = "TM_%s_Pintura" % ob.name.replace("DET_", "")
    m, col, rug, bsdf, salida = material_pintura(nombre)
    # las caras teal pasan al material nuevo
    mats = [x.name if x else "" for x in ob.data.materials]
    if nombre not in mats:
        ob.data.materials.append(m)
        mats.append(nombre)
    i_nuevo = mats.index(nombre)
    i_teal = mats.index("TM_Pintura_Teal") if "TM_Pintura_Teal" in mats else -1
    for p in ob.data.polygons:
        if p.material_index == i_teal:
            p.material_index = i_nuevo
    imgs = {}
    for canal, nodo_fin, es_color in (("Color", col, True), ("Rugosidad", rug, False)):
        img_nombre = "%s_%s" % (ob.name, canal)
        img = bpy.data.images.get(img_nombre)
        if img:
            bpy.data.images.remove(img)
        img = bpy.data.images.new(img_nombre, res, res, alpha=False)
        img.colorspace_settings.name = 'sRGB' if es_color else 'Non-Color'
        imgs[canal] = img
        # todos los materiales del objeto necesitan el nodo de imagen activo
        for ms in ob.data.materials:
            if ms is None or not ms.use_nodes:
                continue
            nt = ms.node_tree
            t = nt.nodes.get("_HORNEAR") or nt.nodes.new("ShaderNodeTexImage")
            t.name = "_HORNEAR"
            t.image = img
            nt.nodes.active = t
        # salida: emisión con el canal que se hornea
        nt = m.node_tree
        em = nt.nodes.new("ShaderNodeEmission")
        if es_color:
            nt.links.new(nodo_fin.outputs[2], em.inputs[0])
        else:
            nt.links.new(nodo_fin.outputs[0], em.inputs[0])
        nt.links.new(em.outputs[0], salida.inputs[0])
        activar([ob])
        bpy.ops.object.bake(type='EMIT', margin=8, use_clear=True)
        nt.nodes.remove(em)
        nt.links.new(bsdf.outputs[0], salida.inputs[0])
        ruta = os.path.join(DIR_TEX, img_nombre + ".png")
        img.filepath_raw = ruta
        img.file_format = 'PNG'
        img.save()
    for ms in ob.data.materials:
        if ms and ms.use_nodes and ms.node_tree.nodes.get("_HORNEAR"):
            ms.node_tree.nodes.remove(ms.node_tree.nodes["_HORNEAR"])
    # material final: solo imágenes (lo que exporta glTF)
    nt = m.node_tree
    nt.nodes.clear()
    salida = nt.nodes.new("ShaderNodeOutputMaterial"); salida.location = (500, 0)
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled"); bsdf.location = (200, 0)
    tc = nt.nodes.new("ShaderNodeTexImage"); tc.image = imgs["Color"]; tc.location = (-300, 200)
    tr = nt.nodes.new("ShaderNodeTexImage"); tr.image = imgs["Rugosidad"]; tr.location = (-300, -150)
    nt.links.new(tc.outputs[0], bsdf.inputs["Base Color"])
    nt.links.new(tr.outputs[0], bsdf.inputs["Roughness"])
    bsdf.inputs["Metallic"].default_value = 0.0
    nt.links.new(bsdf.outputs[0], salida.inputs[0])
    m.diffuse_color = (0.30, 0.62, 0.62, 1)
    return m


def correr(hornear_tambien=True):
    win = bpy.context.window
    win.scene = SC
    log = {}
    for n in PINTADAS:
        uv_inteligente(bpy.data.objects[n])
    for n in BISEL:
        ob = bpy.data.objects.get(n)
        if ob:
            uv_inteligente(ob) if n in PINTADAS else None
            bisel(ob, 0.010 if n in ("Carroceria", "DET_Capo", "DET_PuertaTrasera") else 0.006)
    if hornear_tambien:
        SC.render.engine = 'CYCLES'
        SC.cycles.samples = 6
        SC.cycles.device = 'CPU'
        for n, res in PINTADAS.items():
            hornear(bpy.data.objects[n], res)
            log[n] = "horneado %d" % res
        SC.render.engine = 'BLENDER_EEVEE' if 'BLENDER_EEVEE' in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties['engine'].enum_items] else SC.render.engine
    return log
