# tools/models/outside.py
# A sample of the new look: a place outside with an ant, a sunflower, a stone, berries, grass, and the hill with its hole.
# args: out.png scale samples above|low [ant]   "ant" renders only the one in the middle, for the edge around it.
import os, sys, time; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from parts import *
out, scale, samples, view = sys.argv[1], float(sys.argv[2]), int(sys.argv[3]), sys.argv[4]; alone = "ant" in sys.argv[5:]
clean(); t0 = time.time(); rnd = random.Random(7); npr = np.random.default_rng(7)
HOLE = Vector((-0.3, 3.05, 0)); STONE = Vector((4.05, -0.55, 0)); FLOWER = Vector((-4.35, 0.1, 0))
def smooth(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
# Smooth noise on arrays: a few octaves of waves that nobody can tell from chance.
def field(x, y, scale, seed, octaves=4):
    r = np.random.default_rng(seed); s = np.zeros_like(x); a = 1.0; total = 0
    for o in range(octaves):
        for k in range(5):
            w = r.uniform(0, 2 * np.pi); f = scale * 2 ** o * r.uniform(0.7, 1.3); s += a * np.sin((x * np.cos(w) + y * np.sin(w)) * f + r.uniform(0, 6.28) + 0.9 * np.sin((x * np.sin(w) - y * np.cos(w)) * f * 0.7)); total += a
        a *= 0.5
    return s / total * 1.6
def ragged(x, y): return field(x, y, 2.1, 11, 4) * 0.33
def height(x, y):
    r = np.hypot(x - HOLE.x, y - HOLE.y); hill = 0.62 * smooth(2.75, 1.35, r + ragged(x, y)) * (0.86 + 0.25 * field(x, y, 1.6, 12, 3)); rim = smooth(0.62, 1.25, r); base = 0.05 * field(x, y, 0.8, 13, 4)
    return base + hill * rim - 1.6 * smooth(0.78, 0.5, r)
def bare(x, y): return smooth(2.72, 2.3, np.hypot(x - HOLE.x, y - HOLE.y) + ragged(x, y) * 0.9)
# Ground
W, H, D = 17.0, 10.5, 28; nx, ny = int(W * D), int(H * D); gx, gy = np.meshgrid(np.linspace(-W / 2, W / 2, nx), np.linspace(-H / 2, H / 2, ny)); r = np.hypot(gx - HOLE.x, gy - HOLE.y)
path0 = np.exp(-((gx + 0.3 - 0.35 * np.sin(gy * 1.1)) / 0.42) ** 2) * smooth(1.9, 1.0, gy); b = np.maximum(bare(gx, gy), path0 * 0.95); gz = height(gx, gy) + b * (0.03 * field(gx, gy, 7.0, 14, 3))
verts = np.stack([gx.ravel(), gy.ravel(), gz.ravel()], 1); idx = np.arange(nx * ny).reshape(ny, nx); faces = np.stack([idx[:-1, :-1].ravel(), idx[:-1, 1:].ravel(), idx[1:, 1:].ravel(), idx[1:, :-1].ravel()], 1)
me = bpy.data.meshes.new("ground"); me.from_pydata(verts.tolist(), [], faces.tolist()); me.polygons.foreach_set("use_smooth", [True] * len(me.polygons)); att = me.attributes.new("bare", "FLOAT", "POINT"); att.data.foreach_set("value", b.ravel().astype(np.float32)); deep = me.attributes.new("deep", "FLOAT", "POINT"); deep.data.foreach_set("value", smooth(0.95, 0.55, r).ravel().astype(np.float32))
ground = bpy.data.objects.new("ground", me); bpy.context.scene.collection.objects.link(ground)
m = Mat("earth"); m.set(Roughness=0.95); is_bare = m.node("ShaderNodeAttribute", attribute_name="bare").outputs["Fac"]; is_deep = m.node("ShaderNodeAttribute", attribute_name="deep").outputs["Fac"]
soil = m.ramp(m.noise(5.0, 8.0, 0.65), [(0.25, (0.16, 0.088, 0.045)), (0.5, (0.29, 0.17, 0.09)), (0.78, (0.42, 0.27, 0.155))]); under = m.mix(m.noise(4.0, 6.0), (0.13, 0.13, 0.055), (0.24, 0.2, 0.1))
m.colour(m.mix(is_deep, m.mix(is_bare, under, soil), (0.012, 0.007, 0.004))); m.bump(m.math("ADD", m.noise(22.0, 8.0, 0.7), m.math("MULTIPLY", m.noise(70.0, 3.0), 0.4)), 0.8, 0.04); me.materials.append(m.m)
def z_at(x, y): return float(height(np.array([x]), np.array([y]))[0])
# Grains of earth on the hill
if not alone:
    tones = []
    for c in [(0.3, 0.175, 0.095), (0.42, 0.27, 0.155), (0.2, 0.11, 0.058), (0.5, 0.35, 0.21)]:
        g = Mat("grain"); g.set(Roughness=0.95); g.colour(g.mix(g.noise(3.0), tuple(v * 0.7 for v in c), tuple(min(v * 1.25, 1) for v in c))); g.bump(g.noise(6.0), 0.6, 0.1); tones.append(g.m)
    shapes = []
    for i in range(12): o = stone("grain%d" % i, 1.0, tones[i % 4], 20 + i, 0.85, 3); shapes.append(o.data); bpy.data.objects.remove(o)
    count = 0; tries = 0
    while count < 11000 and tries < 90000:
        tries += 1; a = rnd.uniform(0, 6.283); rr = 0.62 + 2.3 * math.sqrt(rnd.random()); x, y = HOLE.x + rr * math.cos(a), HOLE.y + rr * math.sin(a)
        if abs(y) > 3.7 or rnd.random() > float(bare(np.array([x]), np.array([y]))[0]) + 0.012: continue
        s = 0.016 + 0.05 * rnd.random() ** 3.2 + (0.05 if rnd.random() < 0.012 else 0); o = bpy.data.objects.new("g", rnd.choice(shapes)); bpy.context.scene.collection.objects.link(o)
        o.matrix_world = Matrix.Translation((x, y, z_at(x, y) + s * 0.35)) @ Matrix.Rotation(rnd.uniform(0, 6.28), 4, rnd.choice("XYZ")) @ Matrix.Rotation(rnd.uniform(0, 6.28), 4, "Z") @ Matrix.Diagonal((s, s, s, 1)); count += 1
    # Small stones that ants have laid there
    kinds = []
    for c, d, ro in [((0.72, 0.7, 0.64), (0.86, 0.84, 0.78), 0.4), ((0.1, 0.1, 0.105), (0.24, 0.24, 0.24), 0.55), ((0.42, 0.17, 0.11), (0.6, 0.3, 0.2), 0.6), ((0.55, 0.4, 0.22), (0.75, 0.58, 0.36), 0.6), ((0.3, 0.3, 0.29), (0.6, 0.59, 0.56), 0.6)]:
        p = Mat("pebble"); p.set(Roughness=ro); p.colour(p.mix(p.noise(4.0, 6.0), c, d)); p.bump(p.noise(9.0, 5.0), 0.25, 0.05); kinds.append(p.m)
    for i in range(46):
        a = rnd.uniform(0, 6.283); rr = rnd.uniform(0.95, 2.15); x, y = HOLE.x + rr * math.cos(a), HOLE.y + rr * math.sin(a); s = rnd.uniform(0.07, 0.17); o = stone("pebble", s, kinds[i % 5], 50 + i, 0.7, 4); o.matrix_world = Matrix.Translation((x, y, z_at(x, y) + s * 0.35)) @ Matrix.Rotation(rnd.uniform(0, 6.28), 4, "Z")
    st = stone("stone", 1.55, granite(), 4, 0.55, 7); st.matrix_world = Matrix.Translation(STONE + Vector((0, 0, 0.32))) @ Matrix.Rotation(0.5, 4, "Z") @ Matrix.Diagonal((1.12, 0.92, 1, 1))
    st2 = stone("stone2", 0.42, st.data.materials[0], 9, 0.6, 6); st2.matrix_world = Matrix.Translation((2.42, -1.55, 0.12))
    sunflower(FLOWER, 3.6, (-0.12, 0.3, 1.0), 5, 7, 1.0)
    for i, (x, y, s) in enumerate([(1.75, -2.2, 0.3), (2.28, -2.42, 0.27), (1.3, -2.62, 0.25)]): blueberry((x, y, z_at(x, y) + s * 0.8 + 0.05), s, i)
    # Grass, short and dense like moss, in greener and drier patches, and trodden thin where ants go.
    n = 260000; x = npr.uniform(-W / 2 + 0.6, W / 2 - 0.6, n); y = npr.uniform(-3.9, 3.9, n); keep = npr.random(n) > np.clip(bare(x, y) * 1.12, 0, 1); path = np.exp(-((x + 0.3 - 0.35 * np.sin(y * 1.1)) / 0.42) ** 2) * (y < 1.2); keep &= npr.random(n) > 0.93 * path; x, y = x[keep], y[keep]; n = len(x)
    dry = smooth(0.05, 0.75, field(x, y, 0.75, 31, 3)); long = (0.12 + 0.17 * npr.random(n) ** 1.6) * (0.72 + 0.4 * (field(x, y, 1.3, 33, 3) * 0.5 + 0.5)) * (1 - 0.6 * path[keep]); lean = npr.uniform(0, 6.283, n); tilt = npr.uniform(0.25, 1.05, n); P = 5
    pos = np.zeros((n, P, 3), np.float32); rad = np.zeros((n, P), np.float32); z0 = height(x, y)
    for k in range(P):
        f = k / (P - 1); bend = tilt * (0.35 + 0.8 * f); pos[:, k, 0] = x + long * f * np.sin(bend) * np.cos(lean); pos[:, k, 1] = y + long * f * np.sin(bend) * np.sin(lean); pos[:, k, 2] = z0 - 0.01 + long * f * np.cos(bend * 0.9); rad[:, k] = 0.0098 * (1 - 0.8 * f ** 1.5)
    hc = bpy.data.hair_curves.new("grass"); hc.add_curves([P] * n); hc.attributes["position"].data.foreach_set("vector", pos.ravel()); (hc.attributes.get("radius") or hc.attributes.new("radius", "FLOAT", "POINT")).data.foreach_set("value", rad.ravel()); da = hc.attributes.new("dry", "FLOAT", "CURVE"); da.data.foreach_set("value", np.clip(dry + npr.normal(0, 0.13, n), 0, 1).astype(np.float32)); va = hc.attributes.new("own", "FLOAT", "CURVE"); va.data.foreach_set("value", npr.random(n).astype(np.float32))
    g = Mat("grass"); g.set(Roughness=0.55); own = g.node("ShaderNodeAttribute", attribute_name="own").outputs["Fac"]; is_dry = g.node("ShaderNodeAttribute", attribute_name="dry").outputs["Fac"]
    fresh = g.ramp(own, [(0.0, (0.2, 0.31, 0.085)), (0.5, (0.33, 0.45, 0.14)), (1.0, (0.5, 0.6, 0.24))]); old = g.ramp(own, [(0.0, (0.42, 0.4, 0.16)), (0.6, (0.6, 0.56, 0.26)), (1.0, (0.76, 0.68, 0.38))]); g.colour(g.mix(is_dry, fresh, old))
    thin = g.node("ShaderNodeBsdfTranslucent"); g.link(g.mix(is_dry, (0.42, 0.6, 0.13), (0.78, 0.7, 0.3)), thin.inputs[0]); both = g.node("ShaderNodeMixShader"); both.inputs[0].default_value = 0.35; g.link(g.bsdf.outputs[0], both.inputs[1]); g.link(thin.outputs[0], both.inputs[2]); g.link(both.outputs[0], g.out.inputs[0]); hc.materials.append(g.m)
    o = bpy.data.objects.new("grass", hc); bpy.context.scene.collection.objects.link(o); print("grass", n, "grains", count)
# Ants
shell = chitin(); eye = Mat("eye"); eye.set(Roughness=0.08); eye.bsdf.inputs["Base Color"].default_value = (0.01, 0.008, 0.008, 1); hair = Mat("hair"); hair.set(Roughness=0.4); hair.bsdf.inputs["Base Color"].default_value = (0.75, 0.55, 0.32, 1); mats = (shell, eye.m, hair.m)
def stand(a, x, y, turned, up=0.0, normal=None):
    z = z_at(x, y) + up
    if normal is None: e = 0.35; normal = Vector((z_at(x - e, y) - z_at(x + e, y), z_at(x, y - e) - z_at(x, y + e), 2 * e)).normalized()
    a.matrix_world = Matrix.Translation((x, y, z)) @ Vector((0, 0, 1)).rotation_difference(normal).to_matrix().to_4x4() @ Matrix.Rotation(turned, 4, "Z"); return a
mine = stand(ant("mine", 0.8, 0.15, mats=mats, seed=1), 0.05, -0.55, 0.42, 0.1)
if not alone:
    load = blueberry((0, 0, 0), 0.115, 5); load.matrix_world = mine.matrix_world @ Matrix.Translation((0.55, 0.01, 0.16)) @ Matrix.Rotation(0.8, 4, "Y")
    stand(ant("second", -0.7, -0.2, mats=mats, seed=2), 1.05, -1.75, -0.75, 0.1); stand(ant("third", 0.5, 0.1, mats=mats, seed=3), -1.75, 1.75, 0.95, 0.03); stand(ant("fourth", -0.9, 0.2, mats=mats, seed=4), 1.15, 1.55, 2.35, 0.03)
    grain = stone("load", 0.1, tones[1], 77, 0.9, 4); grain.matrix_world = bpy.data.objects["fourth"].matrix_world @ Matrix.Translation((0.54, 0, 0.15))
else:
    for ob in bpy.data.objects:
        if ob.type in ("MESH", "CURVES") and not ob.name.startswith("mine"): ob.hide_render = True
light(3.1, 0.95, 3.0, blue=(0.72, 0.82, 1.0))
w, h = int(1188 * scale), int(540 * scale); camera_above(13.2, h, w)
if view == "low":
    c = bpy.context.scene.camera; c.data.type = "PERSP"; c.data.lens = 58; c.matrix_world = Matrix.Translation((0.3, -9.4, 5.2)) @ Matrix.Rotation(math.radians(61), 4, "X"); c.data.dof.use_dof = True; c.data.dof.focus_distance = 10.2; c.data.dof.aperture_fstop = 0.9
print("built in %.0f s" % (time.time() - t0)); t0 = time.time(); render(out, samples, alone); print("rendered in %.0f s" % (time.time() - t0))
