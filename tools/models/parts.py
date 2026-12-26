# tools/models/parts.py
# Models for the new look (DESIGN.md §15.10), made in Blender by code: an ant, a stone, a sunflower, berries, hairs, and the materials for them.
# One unit is one tile of the game, x to the right, y to the north, z up. See README.md here.
import bpy, math, random, addon_utils
import numpy as np
from mathutils import Vector, Matrix, noise, Quaternion

addon_utils.enable("cycles", default_set=True)


def clean():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    addon_utils.enable("cycles", default_set=True)


# --- Materials -------------------------------------------------------------------------------------

class Mat:
    """A material built step by step out of nodes."""
    def __init__(self, name):
        self.m = bpy.data.materials.new(name); self.m.use_nodes = True
        self.t = self.m.node_tree; self.t.nodes.clear()
        self.out = self.t.nodes.new("ShaderNodeOutputMaterial")
        self.bsdf = self.t.nodes.new("ShaderNodeBsdfPrincipled")
        self.t.links.new(self.bsdf.outputs[0], self.out.inputs[0])

    def node(self, kind, **values):
        n = self.t.nodes.new(kind)
        for key, value in values.items():
            if key in n.inputs.keys(): n.inputs[key].default_value = value
            else: setattr(n, key, value)
        return n

    def link(self, a, b): self.t.links.new(a, b)

    def set(self, **values):
        for key, value in values.items():
            self.bsdf.inputs[key.replace("_", " ")].default_value = value
        return self

    def coords(self, which="Object"):
        return self.node("ShaderNodeTexCoord").outputs[which]

    def noise(self, scale, detail=4.0, rough=0.55, vec=None, distortion=0.0):
        n = self.node("ShaderNodeTexNoise", Scale=scale, Detail=detail, Roughness=rough, Distortion=distortion)
        self.link(vec if vec is not None else self.coords(), n.inputs["Vector"])
        return n.outputs["Fac"] if "Fac" in n.outputs.keys() else n.outputs[0]

    def ramp(self, fac, stops):
        n = self.node("ShaderNodeValToRGB")
        e = n.color_ramp.elements
        while len(e) < len(stops): e.new(0.5)
        for i, (at, colour) in enumerate(stops):
            e[i].position = at; e[i].color = (*colour, 1.0) if len(colour) == 3 else colour
        self.link(fac, n.inputs[0])
        return n.outputs[0]

    def mix(self, fac, a, b):
        n = self.node("ShaderNodeMix", data_type="RGBA")
        for value, socket in ((fac, n.inputs[0]), (a, n.inputs[6]), (b, n.inputs[7])):
            if isinstance(value, (int, float)): socket.default_value = value
            elif isinstance(value, tuple): socket.default_value = (*value, 1.0) if len(value) == 3 else value
            else: self.link(value, socket)
        return n.outputs[2]

    def math(self, op, a, b=0.0):
        n = self.node("ShaderNodeMath", operation=op)
        for value, socket in ((a, n.inputs[0]), (b, n.inputs[1])):
            if isinstance(value, (int, float)): socket.default_value = value
            else: self.link(value, socket)
        return n.outputs[0]

    def bump(self, height, strength=0.4, distance=0.02):
        n = self.node("ShaderNodeBump", Strength=strength, Distance=distance)
        self.link(height, n.inputs["Height"]); self.link(n.outputs[0], self.bsdf.inputs["Normal"])

    def colour(self, socket): self.link(socket, self.bsdf.inputs["Base Color"])


def mesh_object(name, verts, faces, mat=None, smooth=True, uvs=None):
    me = bpy.data.meshes.new(name); me.from_pydata([tuple(v) for v in verts], [], faces); me.update()
    if uvs is not None:
        layer = me.uv_layers.new(name="UVMap")
        for loop in me.loops: layer.data[loop.index].uv = uvs[loop.vertex_index]
    if smooth: me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    ob = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(ob)
    if mat: me.materials.append(mat)
    return ob


# A round body along x: at each station (x, half width, half height, how far its middle is up).
def body(name, stations, mat, around=40, between=8):
    xs = np.array([s[0] for s in stations]); t = np.linspace(0, len(stations) - 1, (len(stations) - 1) * between + 1)
    def spline(k):
        ys = np.array([s[k] for s in stations], float); out = []
        for one in t:
            i = min(int(one), len(ys) - 2); f = one - i
            a, b, c, d = ys[max(i - 1, 0)], ys[i], ys[i + 1], ys[min(i + 2, len(ys) - 1)]
            out.append(0.5 * ((2 * b) + (c - a) * f + (2 * a - 5 * b + 4 * c - d) * f * f + (3 * b - a - 3 * c + d) * f ** 3))
        return np.array(out)
    x, w, h, up = spline(0), np.maximum(spline(1), 1e-4), np.maximum(spline(2), 1e-4), spline(3)
    verts = []; faces = []
    for i in range(len(t)):
        for k in range(around):
            a = 2 * math.pi * k / around
            verts.append((x[i], w[i] * math.cos(a), up[i] + h[i] * math.sin(a)))
    for i in range(len(t) - 1):
        for k in range(around):
            j = (k + 1) % around
            faces.append((i * around + k, i * around + j, (i + 1) * around + j, (i + 1) * around + k))
    faces.append(tuple(range(around))[::-1]); faces.append(tuple(range((len(t) - 1) * around, len(t) * around)))
    return mesh_object(name, verts, faces, mat)


# A tube through these points, each (x, y, z, radius).
def tube(name, points, mat, around=10, between=6):
    p = np.array(points, float); n = len(p); path = []
    for i in range(n - 1):
        a, b, c, d = p[max(i - 1, 0)], p[i], p[i + 1], p[min(i + 2, n - 1)]
        for k in range(between):
            f = k / between
            path.append(0.5 * ((2 * b) + (c - a) * f + (2 * a - 5 * b + 4 * c - d) * f * f + (3 * b - a - 3 * c + d) * f ** 3))
    path.append(p[-1]); verts = []; faces = []; side = None
    for i, q in enumerate(path):
        way = Vector(path[min(i + 1, len(path) - 1)][:3] - path[max(i - 1, 0)][:3]).normalized()
        side = way.orthogonal().normalized() if side is None else (side - way * side.dot(way)).normalized()
        other = way.cross(side); r = max(q[3], 1e-4)
        for k in range(around):
            a = 2 * math.pi * k / around; v = Vector(q[:3]) + (side * math.cos(a) + other * math.sin(a)) * r
            verts.append(tuple(v))
    for i in range(len(path) - 1):
        for k in range(around):
            j = (k + 1) % around
            faces.append((i * around + k, i * around + j, (i + 1) * around + j, (i + 1) * around + k))
    faces.append(tuple(range(around))[::-1]); faces.append(tuple(range((len(path) - 1) * around, len(path) * around)))
    return mesh_object(name, verts, faces, mat)


def join(objects, name):
    bpy.ops.object.select_all(action="DESELECT")
    for ob in objects: ob.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.join(); objects[0].name = name
    return objects[0]


# Fine hairs that stand on these places, each (root, way, length).
def hairs(name, roots, mat, thick=0.0012, bend=0.25, points=4):
    curves = bpy.data.hair_curves.new(name); curves.add_curves([points] * len(roots))
    pos = np.zeros((len(roots) * points, 3), np.float32); rad = np.zeros(len(roots) * points, np.float32)
    for i, (root, way, length) in enumerate(roots):
        root = np.array(root, float); way = np.array(way, float); aside = np.array([way[1], -way[0], 0.2])
        for k in range(points):
            f = k / (points - 1)
            pos[i * points + k] = root + way * length * f + aside * length * bend * f * f
            rad[i * points + k] = thick * (1.0 - 0.85 * f)
    curves.attributes["position"].data.foreach_set("vector", pos.ravel())
    (curves.attributes.get("radius") or curves.attributes.new("radius", "FLOAT", "POINT")).data.foreach_set("value", rad)
    ob = bpy.data.objects.new(name, curves); bpy.context.scene.collection.objects.link(ob); curves.materials.append(mat)
    return ob


# --- The ant ---------------------------------------------------------------------------------------

def chitin(tint=(0.016, 0.0085, 0.005), rough=0.27):
    m = Mat("chitin"); m.set(Roughness=rough, Coat_Weight=0.35, Coat_Roughness=0.12)
    n = m.noise(26.0, 5.0); m.colour(m.mix(m.noise(7.0), tuple(c * 0.6 for c in tint), tuple(min(c * 2.2, 1.0) for c in tint)))
    fine = m.noise(160.0, 3.0); m.bump(m.math("ADD", n, m.math("MULTIPLY", fine, 0.5)), 0.22, 0.004)
    return m.m


def ant(name, stride=0.0, look=0.0, carries=None, mats=None, seed=1, hairy=True):
    """An ant that faces +x, one long from the tip of its hind part to its jaws, with its feet on z = 0. `stride` from -1 to 1 swings its legs."""
    rnd = random.Random(seed); shell, eye, hair = mats
    up = 0.17; parts = []
    # Hind part: four plates that lie over each other.
    st = [(-0.515, 0.004, 0.004, 0.0)]; plates = [(-0.5, -0.43), (-0.43, -0.35), (-0.35, -0.25), (-0.25, -0.115)]
    def girth(x): u = (x + 0.515) / 0.41; return 0.142 * math.sin(math.pi * min(max(u, 0.0), 1.0) ** 0.86) ** 0.72
    for i, (a, b) in enumerate(plates):
        for f in (0.12, 0.5, 0.88): x = a + (b - a) * f; g = girth(x) * (1.0 + 0.025 * (f - 0.5)); st.append((x, g, g * 0.93, 0.012))
        if i < 3: x = b - 0.002; g = girth(x) * 0.955; st.append((x, g, g * 0.93, 0.012))
    st += [(-0.112, 0.03, 0.03, 0.0)]
    parts.append(body("gaster", st, shell, 48, 5))
    parts.append(body("waist", [(-0.13, 0.02, 0.02, -0.005), (-0.105, 0.042, 0.043, 0.0), (-0.08, 0.036, 0.036, 0.0), (-0.066, 0.02, 0.02, -0.006), (-0.05, 0.03, 0.046, 0.006), (-0.032, 0.022, 0.03, 0.0), (-0.01, 0.017, 0.017, -0.012)], shell, 28, 6))
    parts.append(body("middle", [(-0.02, 0.018, 0.02, -0.008), (0.0, 0.046, 0.05, 0.0), (0.045, 0.05, 0.062, 0.006), (0.085, 0.045, 0.058, 0.004), (0.125, 0.06, 0.068, 0.01), (0.17, 0.066, 0.066, 0.008), (0.205, 0.045, 0.045, 0.004), (0.228, 0.02, 0.022, 0.0)], shell, 40, 7))
    turn = Matrix.Translation((0.225, 0, 0)) @ Matrix.Rotation(look, 4, "Z") @ Matrix.Rotation(0.18, 4, "Y") @ Matrix.Translation((-0.225, 0, 0)); head = []
    head.append(body("head", [(0.215, 0.03, 0.03, 0.0), (0.232, 0.082, 0.06, 0.004), (0.265, 0.103, 0.078, 0.007), (0.31, 0.108, 0.083, 0.006), (0.36, 0.1, 0.075, 0.0), (0.4, 0.08, 0.056, -0.008), (0.425, 0.055, 0.034, -0.014), (0.436, 0.02, 0.016, -0.016)], shell, 44, 7))
    for s in (1, -1):
        e = body("eye", [(0.303, 0.002, 0.002, 0), (0.312, 0.012, 0.016, 0), (0.328, 0.016, 0.021, 0), (0.344, 0.012, 0.016, 0), (0.353, 0.002, 0.002, 0)], eye, 20, 4)
        e.data.transform(Matrix.Translation((0, 0.098 * s, 0.024))); head.append(e)
        # Jaws: broad, bent inward, with teeth.
        verts = []; faces = []; n = 9
        for i in range(n):
            f = i / (n - 1); x = 0.415 + 0.105 * f; out = 0.058 * (1 - f ** 1.7) + 0.004; inn = max(out - 0.034 * (1 - 0.55 * f), 0.0) - (0.007 if i % 2 and f > 0.3 else 0.0)
            th = 0.012 * (1 - 0.6 * f)
            verts += [(x, out * s, th - 0.02), (x + 0.004, inn * s, th * 0.5 - 0.02), (x + 0.004, inn * s, -th * 0.5 - 0.02), (x, out * s, -th - 0.02)]
        for i in range(n - 1):
            for k in range(4): a = i * 4 + k; b = i * 4 + (k + 1) % 4; faces.append((a, b, b + 4, a + 4) if s > 0 else (b, a, a + 4, b + 4))
        head.append(mesh_object("jaw", verts, faces, shell))
        # Feelers: a long first joint, and a chain of small ones.
        w = 0.03 * rnd.uniform(-1, 1); knee = (0.445 + w, 0.172 * s, 0.075)
        head.append(tube("scape", [(0.392, 0.036 * s, 0.03, 0.009), (0.41, 0.075 * s, 0.05, 0.0085), (0.43 + w * 0.5, 0.125 * s, 0.068, 0.0085), (*knee, 0.0095)], shell, 10, 6))
        chain = []; tip = (0.655 + w, 0.115 * s + 0.03 * rnd.uniform(-1, 1), -0.02)
        for i in range(23):
            f = i / 22; q = [knee[k] + (tip[k] - knee[k]) * f for k in range(3)]; q[1] += 0.03 * s * math.sin(f * math.pi); q[2] += 0.02 * math.sin(f * math.pi)
            chain.append((*q, (0.0062 + 0.0038 * f) * (1.0 if i % 2 else 0.72)))
        head.append(tube("funicle", chain, shell, 10, 3))
    for ob in head: ob.data.transform(turn)
    parts += head
    # Legs. Every other one swings the other way.
    for s in (1, -1):
        for i, (x, knee, shin, foot) in enumerate([(0.165, (0.3, 0.19, 0.1), (0.395, 0.315, -0.09), (0.475, 0.36)), (0.1, (0.1, 0.245, 0.125), (0.09, 0.405, -0.08), (0.085, 0.5)), (0.03, (-0.095, 0.225, 0.13), (-0.235, 0.39, -0.08), (-0.33, 0.465))]):
            sw = stride * 0.075 * (1 if (i + (s > 0)) % 2 else -1); hip = Vector((x, 0.043 * s, -0.022)); k = Vector((knee[0] + sw * 0.55, knee[1] * s, knee[2])); t = Vector((shin[0] + sw, shin[1] * s, shin[2])); f = Vector((foot[0] + sw * 1.15, foot[1] * s, -up + 0.004))
            coxa = hip.lerp(k, 0.2) + Vector((0, 0, -0.012))
            parts.append(tube("coxa", [(*hip, 0.02), (*hip.lerp(coxa, 0.6), 0.023), (*coxa, 0.012)], shell, 12, 5))
            mid = coxa.lerp(k, 0.45) + Vector((0, 0, 0.012))
            parts.append(tube("femur", [(*coxa, 0.009), (*coxa.lerp(mid, 0.4), 0.016), (*mid, 0.0195), (*mid.lerp(k, 0.6), 0.014), (*k, 0.0095)], shell, 12, 6))
            parts.append(tube("tibia", [(*k, 0.0095), (*k.lerp(t, 0.25), 0.0105), (*k.lerp(t, 0.7), 0.0125), (*t, 0.009)], shell, 12, 6))
            joints = []
            for j in range(9): g = j / 8; q = t.lerp(f, g); q.z = t.z + (f.z - t.z) * min(g * 1.9, 1.0) ** 0.9; joints.append((*q, (0.0078 - 0.0035 * g) * (1.0 if j % 2 == 0 else 0.72)))
            parts.append(tube("foot", joints, shell, 8, 3))
            way = (f - t).normalized(); aside = Vector((-way.y, way.x, 0))
            for c in (1, -1): parts.append(tube("claw", [(*f, 0.003), (*(f + way * 0.012 + aside * 0.008 * c), 0.0025), (*(f + way * 0.02 + aside * 0.013 * c + Vector((0, 0, -0.004))), 0.0008)], shell, 6, 3))
    whole = join(parts, name); whole.data.transform(Matrix.Translation((0, 0, up)))
    if hairy:
        me = whole.data; roots = []
        for poly in rnd.sample(list(me.polygons), min(len(me.polygons), 1500)):
            c = poly.center; n = poly.normal
            if n.z < -0.2 or poly.area < 1e-6: continue
            long = 0.03 if abs(c.y) < 0.15 else 0.014
            back = Vector((-0.5, 0, 0)); roots.append((c, (n + back * 0.8 + Vector((rnd.uniform(-.3, .3), rnd.uniform(-.3, .3), 0))).normalized(), long * rnd.uniform(0.6, 1.3)))
        h = hairs(name + "_hair", roots[:900], hair, 0.0011); h.parent = whole
    return whole


# --- A broken stone -------------------------------------------------------------------------------

def granite():
    m = Mat("granite"); v = m.coords(); m.set(Roughness=0.86)
    base = m.ramp(m.noise(1.6, 6.0), [(0.25, (0.12, 0.118, 0.11)), (0.75, (0.27, 0.265, 0.25))])
    specks = m.ramp(m.noise(34.0, 2.0, 0.4), [(0.36, (0.05, 0.05, 0.05)), (0.44, (0.24, 0.235, 0.22)), (0.6, (0.27, 0.26, 0.24)), (0.68, (0.55, 0.53, 0.5))])
    c = m.mix(0.5, base, specks)
    patches = m.ramp(m.noise(1.5, 8.0, 0.62, distortion=0.5), [(0.53, (0, 0, 0)), (0.57, (1, 1, 1))])
    lichen = m.ramp(m.noise(15.0, 4.0), [(0.3, (0.17, 0.2, 0.07)), (0.55, (0.32, 0.34, 0.13)), (0.75, (0.45, 0.45, 0.24))])
    m.colour(m.mix(patches, c, lichen)); m.bump(m.math("ADD", m.noise(9.0, 8.0, 0.65), m.math("MULTIPLY", patches, 0.25)), 0.75, 0.05)
    return m.m


def stone(name, radius, mat, seed=3, flat=0.62, fine=6):
    rnd = random.Random(seed); bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=fine, radius=1.0); ob = bpy.context.object; ob.name = name
    cuts = []
    for i in range(13):
        n = Vector((rnd.gauss(0, 1), rnd.gauss(0, 1), rnd.gauss(0.2, 0.8))).normalized(); cuts.append((n, rnd.uniform(0.62, 0.86)))
    off = Vector((seed * 3.1, seed * 1.7, 0.3))
    for v in ob.data.vertices:
        p = v.co.copy()
        p *= 1.0 + 0.16 * noise.noise(p * 1.2 + off)
        for n, h in cuts:
            d = p.dot(n) - h
            if d > 0: p -= n * d * 0.94
        p *= 1.0 + 0.05 * noise.fractal(p * 2.6 + off, 1.0, 2.0, 4) + 0.012 * noise.noise(p * 17.0 + off)
        v.co = Vector((p.x, p.y, p.z * flat)) * radius
    ob.data.materials.append(mat); bpy.ops.object.shade_smooth()
    return ob


# --- A sunflower ----------------------------------------------------------------------------------

def leaf_material(name, dark, light, vein, veins=8.0, through=0.35):
    m = Mat(name); uv = m.node("ShaderNodeSeparateXYZ"); m.link(m.coords("UV"), uv.inputs[0]); u, v = uv.outputs[0], uv.outputs[1]
    across = m.math("ABSOLUTE", m.math("SUBTRACT", v, 0.5))
    rib = m.math("SMOOTH_MIN", 1.0, m.math("MULTIPLY", across, 26.0))
    wave = m.math("ABSOLUTE", m.math("SINE", m.math("MULTIPLY", m.math("SUBTRACT", m.math("MULTIPLY", u, veins), m.math("MULTIPLY", across, veins * 0.8)), math.pi)))
    side = m.math("MINIMUM", 1.0, m.math("MULTIPLY", wave, 5.0))
    net = m.ramp(m.noise(30.0, 3.0, vec=m.coords("UV")), [(0.4, (0, 0, 0)), (0.6, (1, 1, 1))])
    flesh = m.mix(m.noise(3.0, 4.0), dark, light); flesh = m.mix(m.math("MULTIPLY", net, 0.25), flesh, light)
    lines = m.math("MULTIPLY", m.math("MINIMUM", 1.0, rib), side)
    m.colour(m.mix(lines, vein, flesh)); m.bump(lines, 0.55, 0.03); m.set(Roughness=0.5)
    # Light shines through it.
    thin = m.node("ShaderNodeBsdfTranslucent"); thin.inputs[0].default_value = (light[0] * 2.2, light[1] * 1.9, light[2] * 0.9, 1)
    both = m.node("ShaderNodeMixShader"); both.inputs[0].default_value = through
    m.link(m.bsdf.outputs[0], both.inputs[1]); m.link(thin.outputs[0], both.inputs[2]); m.link(both.outputs[0], m.out.inputs[0])
    return m.m


# A blade that lies along +x from the origin. `width` says how wide it is at each share of its length.
def blade(name, length, width, mat, droop=0.3, fold=0.16, wavy=0.03, teeth=0.0, seed=0, nu=30, nv=15):
    rnd = random.Random(seed); off = Vector((rnd.uniform(0, 50), 0, 0)); verts = []; uvs = []; faces = []
    for i in range(nu + 1):
        u = i / nu; w = width(u) * (1.0 + (teeth * (0.5 - (u * 17 % 1.0))))
        for k in range(nv + 1):
            v = k / nv * 2 - 1; x = length * u; y = v * w
            z = -droop * length * u * u + fold * abs(v) * w + wavy * noise.noise(Vector((u * 5, v * 2.2, 0)) + off) * (0.3 + abs(v))
            verts.append((x, y, z)); uvs.append((u, 0.5 + 0.5 * v))
    for i in range(nu):
        for k in range(nv): a = i * (nv + 1) + k; faces.append((a, a + nv + 1, a + nv + 2, a + 1))
    return mesh_object(name, verts, faces, mat, uvs=uvs)


def sunflower(at, tall, face, seed=5, leaves=7, size=1.0):
    rnd = random.Random(seed); green = leaf_material("sunflower_leaf", (0.035, 0.095, 0.014), (0.1, 0.2, 0.03), (0.3, 0.38, 0.13), 7.0, 0.3)
    yellow = leaf_material("ray", (0.8, 0.4, 0.004), (0.92, 0.58, 0.008), (0.75, 0.38, 0.006), 0.7, 0.3)
    stalk = Mat("stalk"); stalk.set(Roughness=0.6); stalk.colour(stalk.mix(stalk.noise(4.0), (0.09, 0.16, 0.035), (0.2, 0.27, 0.075))); stalk.bump(stalk.noise(40.0), 0.3, 0.01)
    hair = Mat("down"); hair.set(Roughness=0.6); hair.bsdf.inputs["Base Color"].default_value = (0.75, 0.78, 0.6, 1)
    base = Vector(at); top = base + Vector((0.12, -0.05, tall)); made = []
    pts = []
    for i in range(9): f = i / 8; q = base.lerp(top, f) + Vector((0.07 * math.sin(f * 5), 0.06 * math.sin(f * 4 + 1), 0)); pts.append((*q, 0.125 - 0.035 * f))
    made.append(tube("stem", pts, stalk.m, 16, 6)); face = Vector(face).normalized()
    roots = []
    for i in range(900):
        f = rnd.random(); q = pts[min(int(f * 8), 7)]; q2 = pts[min(int(f * 8), 7) + 1]; g = f * 8 % 1; a = rnd.uniform(0, 2 * math.pi); n = Vector((math.cos(a), math.sin(a), 0.1)); r = q[3] + (q2[3] - q[3]) * g
        roots.append((Vector(q[:3]).lerp(Vector(q2[:3]), g) + n * r, n, rnd.uniform(0.04, 0.09)))
    made.append(hairs("stem_hair", roots, hair.m, 0.003))
    # Heart-shaped leaves on stalks of their own, each turned on from the last.
    for i in range(leaves):
        f = 0.16 + 0.66 * i / max(leaves - 1, 1); turn = i * 2.4 + 0.6; root = Vector(pts[int(f * 8)][:3]); out = Vector((math.cos(turn), math.sin(turn), 0)); long = size * rnd.uniform(1.15, 1.45) * (1.0 - 0.25 * f)
        joint = root + out * (0.55 * size) + Vector((0, 0, 0.3)); made.append(tube("leaf_stalk", [(*root, 0.04), (*(root.lerp(joint, 0.5) + Vector((0, 0, 0.06))), 0.032), (*joint, 0.026)], stalk.m, 10, 5))
        one = blade("leaf", long, lambda u: 0.52 * size * max(math.sin(math.pi * min(u + 0.035, 1.0) ** 0.62), 0.0) ** 0.75 * (1 - 0.18 * u), green, rnd.uniform(0.18, 0.36), 0.2, 0.07, 0.07, seed + i, 44, 17)
        one.matrix_world = Matrix.Translation(joint) @ Matrix.Rotation(turn + rnd.uniform(-.2, .2), 4, "Z") @ Matrix.Rotation(rnd.uniform(-0.25, 0.05), 4, "Y") @ Matrix.Rotation(rnd.uniform(-.25, .25), 4, "X"); made.append(one)
    # The head.
    turn = Vector((0, 0, 1)).rotation_difference(face).to_matrix().to_4x4(); put = Matrix.Translation(top) @ turn; R = 0.6 * size
    for row, (count, long, lift, start) in enumerate([(19, 0.86, -0.02, 0.0), (21, 0.78, 0.05, 0.15)]):
        for i in range(count):
            a = 2 * math.pi * (i + rnd.uniform(-.25, .25)) / count + start; l = long * size * rnd.uniform(0.86, 1.1)
            one = blade("ray", l, lambda u: 0.135 * size * math.sin(math.pi * min(u * 0.93 + 0.1, 1.0)) ** 0.7, yellow, rnd.uniform(0.02, 0.3), -0.25, 0.05, 0.0, 100 * row + i, 18, 7)
            one.matrix_world = put @ Matrix.Rotation(a, 4, "Z") @ Matrix.Translation((R * 0.88, 0, lift)) @ Matrix.Rotation(rnd.uniform(-0.3, 0.0) + 0.1 * row, 4, "Y") @ Matrix.Rotation(rnd.uniform(-.35, .35), 4, "X"); made.append(one)
    for i in range(24):
        a = 2 * math.pi * i / 24; one = blade("bract", 0.5 * size, lambda u: 0.13 * size * math.sin(math.pi * min(u * 0.9 + 0.12, 1.0)), green, 0.3, 0.1, 0.03, 0.0, 300 + i, 10, 5)
        one.matrix_world = put @ Matrix.Rotation(a, 4, "Z") @ Matrix.Translation((R * 0.8, 0, -0.1)); made.append(one)
    tones = []
    for colour in [(0.16, 0.17, 0.03), (0.09, 0.045, 0.012), (0.16, 0.065, 0.012), (0.62, 0.3, 0.02)]:
        m = Mat("floret"); m.set(Roughness=0.55); m.colour(m.mix(m.noise(9.0), tuple(c * 0.6 for c in colour), tuple(min(c * 1.5, 1.0) for c in colour))); tones.append(m.m)
    cones = []
    for tone in tones:
        c = body("floret", [(0.0, 0.021, 0.021, 0), (0.05, 0.024, 0.024, 0), (0.085, 0.03, 0.03, 0), (0.1, 0.012, 0.012, 0), (0.115, 0.003, 0.003, 0)], tone, 8, 2); c.data.transform(Matrix.Rotation(-math.pi / 2, 4, "Y")); cones.append(c); c.hide_render = True
    N = 620
    for i in range(N):
        r = R * math.sqrt((i + 0.5) / N); a = i * 2.399963; f = r / R; tone = 0 if f < 0.3 else 1 if f < 0.62 else 2 if f < 0.84 else 3
        ob = bpy.data.objects.new("f", cones[tone].data); bpy.context.scene.collection.objects.link(ob); dome = 0.13 * size * (1 - (1 - f) ** 2 * 1.35 - f ** 6 * 0.8)
        ob.matrix_world = put @ Matrix.Translation((r * math.cos(a), r * math.sin(a), dome)) @ Matrix.Rotation(a, 4, "Z") @ Matrix.Rotation(0.35 * f, 4, "Y") @ Matrix.Diagonal((size, size, size * rnd.uniform(0.85, 1.2), 1)); made.append(ob)
    disc = body("disc", [(-0.16, 0.12, 0.12, 0), (-0.1, 0.45 * R / 0.6, 0.45 * R / 0.6, 0), (0.0, R * 0.98, R * 0.98, 0), (0.06, R * 0.9, R * 0.9, 0), (0.07, 0.01, 0.01, 0)], tones[1], 48, 5); disc.data.transform(Matrix.Rotation(-math.pi / 2, 4, "Y")); disc.matrix_world = put; made.append(disc)
    return made


# --- Berries and other small things ------------------------------------------------------------------

def blueberry(at, r, seed=1):
    m = Mat("berry"); m.set(Roughness=0.42, Coat_Weight=0.15); bloom = m.ramp(m.noise(2.6, 7.0, 0.6), [(0.35, (0.012, 0.014, 0.05)), (0.65, (0.11, 0.15, 0.32))]); m.colour(bloom); m.bump(m.noise(30.0), 0.1, 0.01)
    rnd = random.Random(seed); verts = []; faces = []; na, nb = 48, 40
    for i in range(nb + 1):
        t = math.pi * i / nb
        for k in range(na):
            a = 2 * math.pi * k / na; z = math.cos(t); rr = math.sin(t)
            if t < 0.5: # The crown: five points around a hollow.
                star = 0.5 + 0.5 * math.cos(a * 5); edge = math.exp(-((t - 0.36 - 0.05 * star) / 0.07) ** 2); z += edge * (0.05 + 0.13 * star) - 0.2 * max(0.0, 1 - (t / 0.34) ** 4)
            verts.append((rr * math.cos(a) * r, rr * math.sin(a) * r, z * r * 0.9))
    for i in range(nb):
        for k in range(na): j = (k + 1) % na; faces.append((i * na + k, (i + 1) * na + k, (i + 1) * na + j, i * na + j))
    ob = mesh_object("blueberry", verts, faces, m.m); ob.matrix_world = Matrix.Translation(at) @ Matrix.Rotation(rnd.uniform(0, 6), 4, "Z") @ Matrix.Rotation(rnd.uniform(0.3, 1.0), 4, "Y")
    return ob


def camera_above(width, height_px, width_px, at=(0, 0), tilt=0.0):
    cam = bpy.data.cameras.new("cam"); cam.type = "ORTHO"; cam.ortho_scale = width; ob = bpy.data.objects.new("cam", cam); bpy.context.scene.collection.objects.link(ob)
    ob.matrix_world = Matrix.Translation((at[0], at[1], 0)) @ Matrix.Rotation(tilt, 4, "X") @ Matrix.Translation((0, 0, 24)); sc = bpy.context.scene; sc.camera = ob
    sc.render.resolution_x = width_px; sc.render.resolution_y = height_px; sc.render.resolution_percentage = 100
    return ob


def light(strength=3.6, sky=0.55, soft=2.5, way=(-0.5, 0.62, 0.95), warm=(1.0, 0.93, 0.82), blue=(0.55, 0.7, 1.0)):
    sun = bpy.data.lights.new("sun", "SUN"); sun.energy = strength; sun.angle = math.radians(soft); sun.color = warm; ob = bpy.data.objects.new("sun", sun); bpy.context.scene.collection.objects.link(ob)
    ob.matrix_world = Vector((0, 0, 1)).rotation_difference(Vector(way).normalized()).to_matrix().to_4x4()
    w = bpy.data.worlds.new("sky"); bpy.context.scene.world = w; w.use_nodes = True; w.node_tree.nodes["Background"].inputs[0].default_value = (*blue, 1); w.node_tree.nodes["Background"].inputs[1].default_value = sky
    return ob


def render(path, samples, transparent=False, exposure=0.0):
    sc = bpy.context.scene; sc.render.engine = "CYCLES"; sc.cycles.device = "CPU"; sc.cycles.samples = samples; sc.cycles.use_denoising = True; sc.cycles.use_adaptive_sampling = True; sc.cycles.adaptive_threshold = 0.03
    sc.render.film_transparent = transparent; sc.view_settings.view_transform = "Standard"
    sc.view_settings.exposure = exposure; sc.render.filepath = path; sc.render.image_settings.file_format = "PNG"; sc.render.image_settings.color_mode = "RGBA" if transparent else "RGB"
    bpy.ops.render.render(write_still=True)
