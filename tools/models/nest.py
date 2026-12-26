# tools/models/nest.py
# A sample of the new look: a nest from the side, as behind glass, with a store, the brood, the queen, clay and resin. The cut is at y = 0,
# and one looks along +y. args: out.png scale samples [ant]
import os, sys, time; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from parts import *
out, scale, samples = sys.argv[1], float(sys.argv[2]), int(sys.argv[3]); alone = "ant" in sys.argv[4:]
clean(); t0 = time.time(); rnd = random.Random(3); npr = np.random.default_rng(3)
def smooth(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def field(x, y, sc, seed, octaves=4):
    r = np.random.default_rng(seed); s = np.zeros_like(x); a = 1.0; total = 0
    for o in range(octaves):
        for k in range(5): w = r.uniform(0, 2 * np.pi); f = sc * 2 ** o * r.uniform(0.7, 1.3); s += a * np.sin((x * np.cos(w) + y * np.sin(w)) * f + r.uniform(0, 6.28) + 0.9 * np.sin((x * np.sin(w) - y * np.cos(w)) * f * 0.7)); total += a
        a *= 0.5
    return s / total * 1.6
SHAFT = [(-1.3, 3.9), (-1.05, 2.4), (-1.45, 0.9), (-1.05, -0.7), (-1.35, -2.0), (-1.15, -4.0)]
def line(x, z, a, b): px, pz = x - a[0], z - a[1]; dx, dz = b[0] - a[0], b[1] - a[1]; t = np.clip((px * dx + pz * dz) / (dx * dx + dz * dz), 0, 1); return np.hypot(px - t * dx, pz - t * dz)
def box(x, z, cx, cz, hx, hz, r): qx, qz = np.abs(x - cx) - hx + r, np.abs(z - cz) - hz + r; return np.hypot(np.maximum(qx, 0), np.maximum(qz, 0)) + np.minimum(np.maximum(qx, qz), 0) - r
def join2(a, b, k=0.35): h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1); return b * (1 - h) + a * h - k * h * (1 - h)
FLOOR_UP, FLOOR_DOWN = 1.12, -1.72
def sd(x, z):
    d = np.full_like(x, 99.0)
    for a, b in zip(SHAFT, SHAFT[1:]): d = np.minimum(d, line(x, z, a, b) - 0.63)
    d = join2(d, box(x, z, -3.75, FLOOR_UP + 0.8, 2.65, 0.8, 0.55)); d = join2(d, box(x, z, 2.35, FLOOR_DOWN + 0.85, 3.45, 0.85, 0.6)); return d + 0.035 * field(x, z, 2.6, 5, 3)
def depth(x, z): s = np.maximum(-sd(x, z), 0); return 1.3 * np.sqrt(1 - (1 - np.minimum(s / 0.62, 1)) ** 2)
def clay_top(x): return -2.35 + 0.16 * np.sin(x * 0.7 + 1) + 0.09 * np.sin(x * 1.9)
W, H, D = 14.8, 7.6, 34; nx, nz = int(W * D), int(H * D); gx, gz = np.meshgrid(np.linspace(-W / 2, W / 2, nx), np.linspace(-H / 2, H / 2, nz)); s = sd(gx, gz)
gy = depth(gx, gz) - 0.05 * field(gx, gz, 3.0, 6, 4) * smooth(0.0, 0.3, s) - 0.03 * smooth(0.12, 0.0, np.abs(s))
verts = np.stack([gx.ravel(), gy.ravel(), gz.ravel()], 1); idx = np.arange(nx * nz).reshape(nz, nx); faces = np.stack([idx[:-1, :-1].ravel(), idx[:-1, 1:].ravel(), idx[1:, 1:].ravel(), idx[1:, :-1].ravel()], 1)
me = bpy.data.meshes.new("cut"); me.from_pydata(verts.tolist(), [], faces.tolist()); me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
for n, v in (("open", smooth(0.03, -0.14, s)), ("clay", smooth(0.05, -0.05, gz - clay_top(gx) + 0.09 * field(gx, gz, 4.0, 9, 4)))): a = me.attributes.new(n, "FLOAT", "POINT"); a.data.foreach_set("value", v.ravel().astype(np.float32))
ob = bpy.data.objects.new("cut", me); bpy.context.scene.collection.objects.link(ob)
m = Mat("earth"); m.set(Roughness=0.95); is_open = m.node("ShaderNodeAttribute", attribute_name="open").outputs["Fac"]; is_clay = m.node("ShaderNodeAttribute", attribute_name="clay").outputs["Fac"]
soil = m.ramp(m.noise(3.4, 9.0, 0.66), [(0.25, (0.085, 0.045, 0.022)), (0.5, (0.17, 0.094, 0.047)), (0.78, (0.28, 0.165, 0.088))]); wall = m.ramp(m.noise(4.6, 8.0, 0.6), [(0.25, (0.3, 0.185, 0.1)), (0.75, (0.5, 0.34, 0.2))])
clay = m.ramp(m.noise(1.7, 8.0, 0.6), [(0.3, (0.15, 0.036, 0.017)), (0.55, (0.22, 0.062, 0.03)), (0.7, (0.31, 0.17, 0.11))]); m.colour(m.mix(is_open, m.mix(is_clay, soil, clay), m.mix(is_clay, wall, (0.3, 0.13, 0.075))))
m.bump(m.math("ADD", m.noise(16.0, 9.0, 0.7), m.math("MULTIPLY", m.noise(60.0, 3.0), 0.35)), 0.9, 0.05); me.materials.append(m.m)
# Grains that stick out of the cut and out of the walls
tones = []
for c in [(0.2, 0.112, 0.056), (0.3, 0.18, 0.1), (0.12, 0.065, 0.032), (0.4, 0.27, 0.16), (0.24, 0.075, 0.038), (0.17, 0.048, 0.023)]:
    g = Mat("grain"); g.set(Roughness=0.95); g.colour(g.mix(g.noise(3.0), tuple(v * 0.7 for v in c), tuple(min(v * 1.25, 1) for v in c))); g.bump(g.noise(6.0), 0.6, 0.1); tones.append(g.m)
shapes = []
for i in range(18): o = stone("grain%d" % i, 1.0, tones[i % 6], 20 + i, 0.85, 3); shapes.append(o.data); bpy.data.objects.remove(o)
earth_ones = [k for i, k in enumerate(shapes) if i % 6 < 4]; clay_ones = [k for i, k in enumerate(shapes) if i % 6 >= 4]
xs = npr.uniform(-7.1, 7.1, 15000); zs = npr.uniform(-3.6, 3.6, 15000); ds = sd(xs, zs); ys = depth(xs, zs); tops = clay_top(xs)
for x, z, d, y, top in zip(xs, zs, ds, ys, tops):
    if d < -0.3 and rnd.random() < 0.72: continue
    k = 0.012 + 0.04 * rnd.random() ** 3 + (0.07 * rnd.random() if rnd.random() < 0.006 and d > 0.1 else 0); o = bpy.data.objects.new("g", rnd.choice(clay_ones if z < top else earth_ones)); bpy.context.scene.collection.objects.link(o)
    o.matrix_world = Matrix.Translation((x, y - k * 0.2, z)) @ Matrix.Rotation(rnd.uniform(0, 6.28), 4, rnd.choice("XYZ")) @ Matrix.Rotation(rnd.uniform(0, 6.28), 4, "Z") @ Matrix.Diagonal((k, k, k, 1))
gran = granite()
for x, z, r in [(-5.6, -1.4, 0.55), (4.9, 1.75, 0.8), (1.0, 2.35, 0.34), (-3.6, -2.7, 0.3)]: o = stone("rock", r, gran, int(r * 100), 0.75, 6); o.matrix_world = Matrix.Translation((x, 0.12, z)) @ Matrix.Rotation(1.3, 4, "X")
# Clay pressed on the wall of the shaft
coat = Mat("coat"); coat.set(Roughness=0.62); coat.colour(coat.mix(coat.noise(3.0, 6.0), (0.27, 0.1, 0.052), (0.42, 0.19, 0.11))); coat.bump(coat.noise(9.0, 6.0), 0.4, 0.05); lump = stone("lump", 1.0, coat.m, 71, 0.9, 5); lump.hide_render = True
for i in range(120):
    z = rnd.uniform(-1.0 + 1.1, 3.6); inner = [(x, float(sd(np.array([x]), np.array([z]))[0])) for x in np.linspace(-0.9, 0.2, 60)]; edge = next((x for x, d in inner if d > -0.03), None)
    if edge is None: continue
    y = rnd.uniform(-0.03, 0.45); k = rnd.uniform(0.09, 0.15); o = bpy.data.objects.new("coat", lump.data); bpy.context.scene.collection.objects.link(o); o.matrix_world = Matrix.Translation((edge + 0.02 - 0.1 * y, y, z)) @ Matrix.Rotation(rnd.uniform(0, 6.28), 4, "X") @ Matrix.Diagonal((k * 0.5, k, k * 1.1, 1))
# Seeds
def seed_kind(name, long, wide, stops, stripes=0.0, rough=0.5):
    q = Mat(name); q.set(Roughness=rough); v = q.node("ShaderNodeSeparateXYZ"); q.link(q.coords("Object"), v.inputs[0])
    if stripes: w = q.math("SINE", q.math("ADD", q.math("MULTIPLY", v.outputs[1], stripes), q.math("MULTIPLY", q.noise(6.0), 2.0))); q.colour(q.ramp(q.math("ADD", q.math("MULTIPLY", w, 0.5), 0.5), stops))
    else: q.colour(q.ramp(q.noise(5.0 / wide * 0.1, 6.0), stops))
    return body(name, [(-long, 0.002, 0.002, 0), (-long * 0.8, wide * 0.45, wide * 0.36, 0), (-long * 0.2, wide, wide * 0.72, 0), (long * 0.35, wide * 0.86, wide * 0.62, 0), (long * 0.85, wide * 0.3, wide * 0.24, 0), (long, 0.002, 0.002, 0)], q.m, 20, 5)
kinds = [seed_kind("grass_seed", 0.17, 0.048, [(0.3, (0.32, 0.21, 0.09)), (0.7, (0.6, 0.45, 0.22))]), seed_kind("sun_seed", 0.165, 0.075, [(0.35, (0.025, 0.02, 0.018)), (0.6, (0.6, 0.57, 0.5))], 95.0), seed_kind("nut", 0.13, 0.115, [(0.3, (0.24, 0.09, 0.025)), (0.7, (0.46, 0.21, 0.07))], 0.0, 0.3)]
for k in kinds: k.hide_render = True
for i in range(430):
    u = rnd.gauss(0, 0.62); top = 1.02 * max(0.0, 1 - abs(u) / 1.5) ** 1.1; h = top * (i / 430) ** 0.8 * rnd.uniform(0.75, 1.0); o = bpy.data.objects.new("seed", kinds[rnd.choices([0, 1, 2], [7, 2, 1.6])[0]].data); bpy.context.scene.collection.objects.link(o); f = rnd.random()
    o.matrix_world = Matrix.Translation((-4.25 + u, 0.12 + 0.75 * f, FLOOR_UP + 0.09 + h)) @ Matrix.Rotation(rnd.uniform(-0.5, 0.5) - 0.6 * (1 if u > 0 else -1) * min(h, 1), 4, "Y") @ Matrix.Rotation(rnd.uniform(0, 6.28), 4, "Z") @ Matrix.Rotation(rnd.uniform(0, 6.28), 4, "X")
for i, (u, h) in enumerate([(0.55, 0.42), (-0.35, 0.78), (0.95, 0.1)]): b = blueberry((-4.25 + u, 0.1, FLOOR_UP + 0.13 + h), 0.13, i)
# Resin above them
amber = Mat("amber"); amber.set(Roughness=0.04, IOR=1.54, Transmission_Weight=1.0); amber.bsdf.inputs["Base Color"].default_value = (1.0, 0.5, 0.06, 1)
for x, r in [(-4.9, 0.12), (-3.7, 0.165)]:
    top = FLOOR_UP + 1.6; dr = body("resin", [(0.0, r * 0.62, r * 0.62, 0), (r * 0.5, r * 0.36, r * 0.36, 0), (r * 1.4, r * 0.55, r * 0.55, 0), (r * 2.4, r, r, 0), (r * 3.1, r * 0.78, r * 0.78, 0), (r * 3.4, r * 0.05, r * 0.05, 0)], amber.m, 32, 8); dr.matrix_world = Matrix.Translation((x, 0.45, top)) @ Matrix.Rotation(math.pi / 2, 4, "Y")
# The brood
cream = Mat("cream"); cream.set(Roughness=0.32, Subsurface_Weight=0.6, Subsurface_Scale=0.12, Coat_Weight=0.2); cream.bsdf.inputs["Subsurface Radius"].default_value = (1.0, 0.55, 0.3); cream.colour(cream.mix(cream.noise(8.0), (0.66, 0.56, 0.4), (0.78, 0.7, 0.55)))
def larva(x, size, flip=1, y=0.4, seed=0):
    st = []
    for i in range(23): f = i / 22; g = math.sin(math.pi * min(max(f * 0.94 + 0.03, 0), 1)) ** 0.62 * (1 - 0.42 * f) * (1.0 if i % 2 else 0.9); st.append(((f - 0.5) * 0.82, 0.155 * g, 0.155 * g, 0.0))
    o = body("larva", st, cream.m, 24, 4)
    for v in o.data.vertices: a = v.co.x * 2.1; r0 = 0.44 + v.co.z; v.co = Vector((r0 * math.sin(a), v.co.y, 0.44 - r0 * math.cos(a) + 0.0)); 
    low = min(v.co.z for v in o.data.vertices)
    o.matrix_world = Matrix.Translation((x, y, FLOOR_DOWN - low * size + 0.01)) @ Matrix.Diagonal((size * flip, size, size, 1)); return o
for x, z, f, y in [(0.35, 1.0, 1, 0.35), (1.05, 0.82, -1, 0.6), (1.5, 0.95, 1, 0.28), (2.15, 0.7, -1, 0.55)]: larva(x, z, f, y)
for i in range(13): e = body("egg", [(-0.055, 0.002, 0.002, 0), (-0.03, 0.028, 0.028, 0), (0.01, 0.033, 0.033, 0), (0.045, 0.02, 0.02, 0), (0.055, 0.002, 0.002, 0)], cream.m, 14, 4); e.matrix_world = Matrix.Translation((4.75 + rnd.uniform(-.24, .24), 0.3 + rnd.uniform(0, .35), FLOOR_DOWN + 0.03 + 0.045 * (i % 3))) @ Matrix.Rotation(rnd.uniform(0, 3), 4, "Z") @ Matrix.Rotation(rnd.uniform(-.5, .5), 4, "Y")
# Ants
shell = chitin(); eye = Mat("eye"); eye.set(Roughness=0.08); eye.bsdf.inputs["Base Color"].default_value = (0.01, 0.008, 0.008, 1); hair = Mat("hair"); hair.set(Roughness=0.4); hair.bsdf.inputs["Base Color"].default_value = (0.75, 0.55, 0.32, 1); mats = (shell, eye.m, hair.m)
def put(a, x, z, turned=0.0, tilt=0.0, y=0.5, size=1.0): a.matrix_world = Matrix.Translation((x, y, z)) @ Matrix.Rotation(-tilt, 4, "Y") @ Matrix.Rotation(turned, 4, "Z") @ Matrix.Diagonal((size, size, size, 1)); return a
mine = put(ant("mine", 0.8, 0.1, mats=mats, seed=1), -0.71, 0.55, 0.0, math.radians(97), 0.42)
held = stone("held", 0.12, coat.m, 72, 0.95, 5); held.matrix_world = mine.matrix_world @ Matrix.Translation((0.56, 0, 0.13))
put(ant("nurse", -0.5, 0.0, mats=mats, seed=2), -0.42, FLOOR_DOWN, 0.12); put(ant("store", 0.6, 0.0, mats=mats, seed=3), -2.45, FLOOR_UP, math.pi - 0.15); put(ant("roof", -0.8, 0.0, mats=mats, seed=5), 2.3, FLOOR_DOWN + 1.68, 0.1, math.pi, 0.5)
red = chitin((0.075, 0.017, 0.007), 0.24); queen = ant("queen", 0.4, 0.0, mats=(red, eye.m, hair.m), seed=4)
for v in queen.data.vertices:
    if v.co.x < -0.11: d = Vector((v.co.x + 0.11, v.co.y, v.co.z - 0.17)); v.co = Vector((-0.11 + d.x * 1.75, d.y * 1.5, 0.215 + d.z * 1.38))
put(queen, 3.35, FLOOR_DOWN, math.pi, 0.0, 0.55, 1.75)
bpy.data.objects.remove(bpy.data.objects["queen_hair"])
if alone:
    for o in bpy.data.objects:
        if o.type in ("MESH", "CURVES") and not o.name.startswith("mine"): o.hide_render = True
light(2.7, 0.7, 4.0, way=(-0.42, -0.85, 0.72), blue=(0.8, 0.86, 1.0))
day = bpy.data.lights.new("day", "AREA"); day.energy = 160; day.size = 1.0; day.color = (0.85, 0.93, 1.0); o = bpy.data.objects.new("day", day); bpy.context.scene.collection.objects.link(o); o.matrix_world = Matrix.Translation((-1.25, 0.6, 4.6))
cam = bpy.data.cameras.new("cam"); cam.type = "ORTHO"; cam.ortho_scale = 13.2; o = bpy.data.objects.new("cam", cam); bpy.context.scene.collection.objects.link(o); o.matrix_world = Matrix.Translation((0, -12, 0)) @ Matrix.Rotation(math.pi / 2, 4, "X"); sc = bpy.context.scene; sc.camera = o; sc.render.resolution_x = int(1188 * scale); sc.render.resolution_y = int(540 * scale); sc.render.resolution_percentage = 100
sc.cycles.max_bounces = 10; sc.cycles.transmission_bounces = 8
print("built in %.0f s" % (time.time() - t0)); t0 = time.time(); render(out, samples, alone); print("rendered in %.0f s" % (time.time() - t0))
