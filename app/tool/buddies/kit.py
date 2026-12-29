"""Shapes, skins and lights that the five buddies are made of. Needs `pip install bpy`."""
import math

import bpy
import numpy as np
from mathutils import Matrix, Vector

import addon_utils  # only there once bpy is

TAU = 2 * math.pi


def rgb(h):
    v = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return np.array([x / 12.92 if x <= .04045 else ((x + .055) / 1.055) ** 2.4 for x in v])


def mix(a, b, t):
    t = np.asarray(t)[..., None] if np.ndim(t) else t
    return a * (1 - t) + b * t


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def unit(v):
    v = np.asarray(v, float)
    return v / (np.linalg.norm(v) + 1e-9)


# Scene

def scene(w, h, span, ground, samples):
    """[span] is how many units the picture is wide, [ground] how far down the feet are."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    addon_utils.enable('cycles', default_set=True)
    s = bpy.context.scene
    s.render.engine = 'CYCLES'
    c = s.cycles
    c.device, c.samples, c.use_denoising, c.max_bounces = 'CPU', samples, True, 8
    c.transparent_max_bounces, c.caustics_reflective, c.caustics_refractive = 12, False, False
    s.render.film_transparent = True
    s.render.resolution_x, s.render.resolution_y = w, h
    s.render.image_settings.file_format, s.render.image_settings.color_mode = 'PNG', 'RGBA'
    s.view_settings.view_transform = 'Standard'
    s.render.use_persistent_data = True

    world = s.world = bpy.data.worlds.new('w')
    world.use_nodes = True
    back = world.node_tree.nodes.get('Background') or world.node_tree.nodes.new('ShaderNodeBackground')
    back.inputs[0].default_value = (.75, .72, .9, 1)
    back.inputs[1].default_value = .32

    turn, lift, far = math.radians(38), math.radians(14), 14
    eye = Vector((math.sin(turn) * math.cos(lift), -math.cos(turn) * math.cos(lift), math.sin(lift))) * far
    cam = bpy.data.cameras.new('c')
    cam.type, cam.ortho_scale = 'ORTHO', span
    if h > w:
        cam.sensor_fit = 'HORIZONTAL'
    cam.shift_y = 0
    o = bpy.data.objects.new('c', cam)
    s.collection.objects.link(o)
    s.camera = o
    look = -eye.normalized()
    o.rotation_euler = look.to_track_quat('-Z', 'Y').to_euler()
    up = o.rotation_euler.to_matrix() @ Vector((0, 1, 0))
    tall = span * h / w
    o.location = eye + up * (tall * (ground - .5))

    def lamp(at, size, power, color, to=(0, 0, .5), size_y=None):
        l = bpy.data.lights.new('l', 'AREA')
        l.energy, l.color, l.size = power, color, size
        if size_y:
            l.shape, l.size_y = 'RECTANGLE', size_y
        k = bpy.data.objects.new('l', l)
        k.location = at
        k.rotation_euler = (Vector(to) - Vector(at)).to_track_quat('-Z', 'Y').to_euler()
        s.collection.objects.link(k)
        return k

    lamp((1.6, -4.2, 4.6), 2.6, 270, (1, .95, .88))
    lamp((5, -2.5, 1.2), 3, 70, (.82, .8, 1))
    lamp((-3.4, 3.8, 2.4), 1.6, 165, (1, .84, .62), size_y=3.4)
    lamp((3.6, 4.0, 2.2), 1.4, 120, (.80, .76, 1), size_y=3.4)
    return s


def floor():
    bpy.ops.mesh.primitive_plane_add(size=12)
    o = bpy.context.object
    o.name = 'floor'
    o.is_shadow_catcher = True
    o.visible_glossy = o.visible_diffuse = False
    return o


def clear():
    for o in list(bpy.data.objects):
        if o.type not in ('CAMERA', 'LIGHT') and o.name != 'floor':
            bpy.data.objects.remove(o, do_unlink=True)
    for pool in (bpy.data.meshes, bpy.data.hair_curves):
        for m in list(pool):
            if m.users == 0:
                pool.remove(m)


# Skins

_skins = {}


def skin(name, color=None, rough=.5, sss=0, sheen=0, coat=0, glow=0, bump=0, bump_size=40, clear_=0, soft=0, spec=.5, reach=.12, tint=(1, .45, .2)):
    """Colour comes from the shape's own paint unless [color] is given."""
    if name in _skins:
        try:
            _skins[name].name
            return _skins[name]
        except ReferenceError:
            pass
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    n, l = m.node_tree.nodes, m.node_tree.links
    b = next(x for x in n if x.type == 'BSDF_PRINCIPLED')
    put = lambda k, v: setattr(b.inputs[k], 'default_value', v)
    if color is None:
        a = n.new('ShaderNodeAttribute')
        a.attribute_name = 'Col'
        l.new(a.outputs['Color'], b.inputs['Base Color'])
        if glow:
            l.new(a.outputs['Color'], b.inputs['Emission Color'])
    else:
        put('Base Color', (*color, 1))
        put('Emission Color', (*color, 1))
    put('Roughness', rough)
    put('Specular IOR Level', spec)
    if sss:
        put('Subsurface Weight', sss)
        put('Subsurface Radius', tint)
        put('Subsurface Scale', reach)
    if sheen:
        put('Sheen Weight', sheen)
        put('Sheen Roughness', .4)
    if coat:
        put('Coat Weight', coat)
        put('Coat Roughness', .08)
    if glow:
        put('Emission Strength', glow)
    if clear_:
        put('Transmission Weight', clear_)
        put('IOR', 1.35)
    normal = None
    if soft:
        v = n.new('ShaderNodeBevel')
        v.samples = 6
        v.inputs['Radius'].default_value = soft
        normal = v.outputs['Normal']
    if bump:
        t = n.new('ShaderNodeTexNoise')
        t.inputs['Scale'].default_value = bump_size
        t.inputs['Detail'].default_value = 3
        k = n.new('ShaderNodeBump')
        k.inputs['Strength'].default_value = bump
        k.inputs['Distance'].default_value = .02
        l.new(t.outputs[0], k.inputs['Height'])
        if normal:
            l.new(normal, k.inputs['Normal'])
        normal = k.outputs['Normal']
    if normal:
        l.new(normal, b.inputs['Normal'])
    _skins[name] = m
    return m


def add(name, verts, faces, mat, col=None):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], faces)
    if col is not None:
        a = me.attributes.new('Col', 'FLOAT_COLOR', 'POINT')
        a.data.foreach_set('color', np.concatenate([col, np.ones((len(col), 1))], 1).astype(np.float32).ravel())
    me.polygons.foreach_set('use_smooth', np.ones(len(me.polygons), bool))
    me.materials.append(mat)
    me.update()
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    return o


# Shapes

def sweep(points, n):
    """Evenly spaced smooth points through [points]."""
    p = np.asarray(points, float)
    q = np.concatenate([[2 * p[0] - p[1]], p, [2 * p[-1] - p[-2]]])
    out = []
    for i in range(1, len(q) - 2):
        for t in np.linspace(0, 1, 24, endpoint=False):
            a, b, c, d = q[i - 1:i + 3]
            out.append(.5 * ((2 * b) + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    out.append(p[-1])
    out = np.array(out)
    s = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(out, axis=0), axis=1))])
    want = np.linspace(0, s[-1], n)
    return np.stack([np.interp(want, s, out[:, k]) for k in range(3)], 1)


def frames(path, up=(0, 0, 1)):
    t = np.gradient(path, axis=0)
    t /= np.linalg.norm(t, axis=1)[:, None] + 1e-9
    side = np.cross(np.asarray(up, float), t)
    bad = np.linalg.norm(side, axis=1) < .15
    side[bad] = np.cross(np.array([1.0, 0, 0]), t[bad])
    for i in range(1, len(side)):
        if side[i] @ side[i - 1] < 0:
            side[i] = -side[i]
    side /= np.linalg.norm(side, axis=1)[:, None]
    return t, side, np.cross(t, side)


def tube(name, path, radius, mat, paint=None, wide=1.0, high=1.0, sides=28, up=(0, 0, 1), dent=None):
    """A skin around [path]. [radius], [wide], [high] may vary along it; [paint]
    takes (u, angle) grids and gives colours; angle 0 is the left side, a quarter
    turn is the top. Returns everything fuzz() needs."""
    path = np.asarray(path, float)
    n = len(path)
    u = np.linspace(0, 1, n)
    r = np.broadcast_to(radius(u) if callable(radius) else radius, n).astype(float)
    w = np.broadcast_to(wide(u) if callable(wide) else wide, n)
    h = np.broadcast_to(high(u) if callable(high) else high, n)
    t, side, top = frames(path, up)
    a = np.linspace(0, TAU, sides, endpoint=False)
    U, A = np.meshgrid(u, a, indexing='ij')
    R = np.repeat(r[:, None], sides, 1)
    if dent is not None:
        R = R * dent(U, A)
    v = path[:, None] + side[:, None] * (np.cos(A) * R * w[:, None])[..., None] + top[:, None] * (np.sin(A) * R * h[:, None])[..., None]
    faces = []
    for i in range(n - 1):
        for k in range(sides):
            j = (k + 1) % sides
            faces.append((i * sides + k, i * sides + j, (i + 1) * sides + j, (i + 1) * sides + k))
    # Round ends, so no edge shows.
    ends = np.stack([path[0] - t[0] * r[0] * .55, path[-1] + t[-1] * r[-1] * .55])
    a0, a1 = n * sides, n * sides + 1
    for k in range(sides):
        j = (k + 1) % sides
        faces += [(a0, j, k), (a1, (n - 1) * sides + k, (n - 1) * sides + j)]
    col = None
    if paint is not None:
        col = paint(U, A).reshape(-1, 3)
        col = np.concatenate([col, col[:sides].mean(0)[None], col[-sides:].mean(0)[None]])
    o = add(name, np.concatenate([v.reshape(-1, 3), ends]), faces, mat, col)
    return dict(obj=o, v=v, path=path, t=t, U=U, A=A, col=None if col is None else col[:-2].reshape(n, sides, 3))


def ball(name, at, size, mat, turn=(0, 0, 0), paint=None, fine=(40, 28), shape=None):
    """An ellipsoid pointing along x. [paint] takes the unit directions."""
    a, b = np.meshgrid(np.linspace(0, TAU, fine[0], endpoint=False), np.linspace(0, math.pi, fine[1]), indexing='xy')
    d = np.stack([np.cos(b), np.sin(b) * np.cos(a), np.sin(b) * np.sin(a)], -1)
    size = np.broadcast_to(size, 3)
    p = d * size
    if shape is not None:
        p = shape(d, p)
    m = np.array((Matrix.Rotation(turn[2], 3, 'Z') @ Matrix.Rotation(turn[1], 3, 'Y') @ Matrix.Rotation(turn[0], 3, 'X')))
    v = p @ m.T + np.asarray(at)
    f, k = [], fine[0]
    for i in range(fine[1] - 1):
        for j in range(k):
            f.append((i * k + j, i * k + (j + 1) % k, (i + 1) * k + (j + 1) % k, (i + 1) * k + j))
    col = None if paint is None else np.broadcast_to(paint(d), d.shape).reshape(-1, 3)
    o = add(name, v.reshape(-1, 3), f, mat, col)
    nrm = (d / size) @ m.T
    nrm /= np.linalg.norm(nrm, axis=-1)[..., None] + 1e-9
    return dict(obj=o, m=m, at=np.asarray(at, float), size=size, d=d, v=v, n=nrm)


def strands(name, roots, dirs, length, thick, mat, col, bend=(0, 0, -1), droop=.25, joints=4):
    n = len(roots)
    c = bpy.data.hair_curves.new(name)
    c.add_curves([joints] * n)
    t = np.linspace(0, 1, joints)[None, :, None]
    length = np.broadcast_to(length, n)[:, None, None]
    p = roots[:, None] + dirs[:, None] * t * length + np.asarray(bend, float)[None, None] * (t ** 2) * length * droop
    c.points.foreach_set('position', p.astype(np.float32).ravel())
    c.points.foreach_set('radius', np.broadcast_to(thick * (1 - .75 * t[..., 0]), (n, joints)).astype(np.float32).ravel())
    a = c.attributes.new('Col', 'FLOAT_COLOR', 'CURVE')
    a.data.foreach_set('color', np.concatenate([col, np.ones((n, 1))], 1).astype(np.float32).ravel())
    c.materials.append(mat)
    o = bpy.data.objects.new(name, c)
    bpy.context.scene.collection.objects.link(o)
    return o


def fuzz_ball(b, n, length, thick, mat, paint, seed, comb=(-1, 0, 0), lean=.9, keep=None, light=.25):
    """Fur on a ball that stays put when the ball turns."""
    g = np.random.default_rng(seed)
    d = g.normal(size=(n, 3))
    d /= np.linalg.norm(d, axis=1)[:, None]
    if keep is not None:
        d = d[keep(d)]
    n = len(d)
    p = (d * b['size']) @ b['m'].T + b['at']
    nrm = (d / b['size']) @ b['m'].T
    nrm /= np.linalg.norm(nrm, axis=1)[:, None]
    c = np.asarray(comb, float) @ b['m'].T
    c = c - (nrm @ c)[:, None] * nrm
    way = nrm + c * lean + g.normal(size=(n, 3)) * .22
    way /= np.linalg.norm(way, axis=1)[:, None]
    col = np.broadcast_to(paint(d), (n, 3)) * (1 + g.uniform(-light, light, (n, 1)))
    strands('fur', p, way, length * g.uniform(.6, 1.25, n), thick, mat, col)


def fuzz_tube(t, n, length, thick, mat, seed, lean=.8, light=.25, paint=None):
    g = np.random.default_rng(seed)
    v = t['v']
    rows, sides = v.shape[:2]
    i = g.uniform(0, rows - 1.001, n)
    k = g.uniform(0, sides, n)
    i0, k0 = i.astype(int), k.astype(int) % sides
    fi, fk = (i - i0)[:, None], (k - np.floor(k))[:, None]
    k1 = (k0 + 1) % sides
    p = (v[i0, k0] * (1 - fk) + v[i0, k1] * fk) * (1 - fi) + (v[i0 + 1, k0] * (1 - fk) + v[i0 + 1, k1] * fk) * fi
    mid = t['path'][i0] * (1 - fi) + t['path'][i0 + 1] * fi
    nrm = p - mid
    nrm /= np.linalg.norm(nrm, axis=1)[:, None] + 1e-9
    way = nrm + t['t'][i0] * lean + g.normal(size=(n, 3)) * .2
    way /= np.linalg.norm(way, axis=1)[:, None]
    base = t['col'][i0, k0] if paint is None else np.broadcast_to(paint, (n, 3))
    strands('fur', p, way, length * g.uniform(.6, 1.2, n), thick, mat, base * (1 + g.uniform(-light, light, (n, 1))), droop=.1)


def bend(hip, foot, a, b, up=(0, 0, 1)):
    """Where the knee is, bent towards [up]."""
    hip, foot = np.asarray(hip, float), np.asarray(foot, float)
    d = foot - hip
    long = min(np.linalg.norm(d), a + b - 1e-3)
    along = (a * a - b * b + long * long) / (2 * long)
    out = math.sqrt(max(0, a * a - along * along))
    d = unit(d)
    u = np.asarray(up, float)
    u = unit(u - (u @ d) * d)
    return hip + d * along + u * out


INK, CREAM = rgb('0B0710'), rgb('FFF3DC')


def blink(kind, t):
    """Shut in one picture only, which the app shows for a tenth of a second."""
    return .96 if abs(t - {'idle': .40, 'listen': .20}.get(kind, 9)) < .01 else 0


def eye(at, r, gaze, iris='B4640F', lid=0.0, lid_skin=None, white=True, pupil=.46, wide=.86, lid_paint=None):
    """A wet eye. [lid] goes from 0, open, to 1, shut."""
    gaze = unit(gaze)
    q = Vector(gaze).to_track_quat('X', 'Z').to_euler()
    i = rgb(iris)

    def paint(d):
        a = np.arccos(np.clip(d[..., 0], -1, 1))
        base = mix(np.broadcast_to(CREAM, d.shape), np.broadcast_to(i * .28, d.shape), smooth(wide + .06, wide - .02, a)) if white else np.broadcast_to(INK, d.shape)
        glow = np.clip(1 - (a - pupil) / (wide - pupil), 0, 1) * np.clip(.62 - .55 * d[..., 2], .15, 1.3)
        base = np.where((a < wide - .05)[..., None], i * (.35 + 1.5 * glow[..., None]), base)
        return mix(base, np.broadcast_to(INK, d.shape), smooth(pupil + .05, pupil - .03, a))

    wet = skin('eye', rough=.12, coat=1, spec=.6)
    ball('eye', at, r, wet, turn=(0, q[1], q[2]), paint=paint, fine=(72, 60))
    # The spark that makes an eye look alive.
    side = unit(np.cross((0, 0, 1), gaze))
    top = np.cross(gaze, side)
    for x, z, s in ((-.3, .42, .2), (.3, -.28, .09)):
        w = unit(gaze + side * x + top * z)
        ball('spark', np.asarray(at) + w * r * .985, (r * .04, r * s, r * s), skin('spark', color=(1, 1, 1), glow=1.6, rough=.4), turn=tuple(Vector(w).to_track_quat('X', 'Z').to_euler()), fine=(20, 12))
    if lid > 0 and lid_skin is not None:
        lid = min(1, lid / .92)
        for s in (1, -1):
            hood('lid', at, r * 1.05, gaze, s, (1 - lid) * math.pi / 2 * 1.02 + lid * SEAM[0] * s, lid_skin, lid_paint)
        if lid > .97:
            w = gaze * math.cos(SEAM[0]) + top * math.sin(SEAM[0])
            x = np.linspace(-1.12, 1.12, 24)
            tube('lash', [np.asarray(at) + r * 1.09 * (w * math.cos(k) + side * math.sin(k)) for k in x], lambda u: r * (.030 + .045 * np.sin(np.pi * u)), skin('lash', color=INK * 1.4, rough=.5), sides=10)


# Where closed lids meet: above the middle for a happy eye, below for a sleepy one.
SEAM = [-.2]


def mood(kind):
    SEAM[0] = {'listen': .34, 'sleep': -.46}.get(kind, -.2)


def hood(name, at, r, gaze, s, open_, mat, paint=None):
    """Half of an eyelid, from the top or the bottom edge towards the middle."""
    gaze = unit(gaze)
    side = unit(np.cross((0, 0, 1), gaze))
    top = np.cross(gaze, side) * s
    a = np.linspace(-math.pi / 2, math.pi / 2, 30)
    b = np.linspace(open_, math.pi * .62, 12)
    v = []
    for y in b:
        w = gaze * math.cos(y) + top * math.sin(y)
        for x in a:
            v.append(np.asarray(at) + r * (w * math.cos(x) + side * math.sin(x)))
    f = [(i * 30 + k, i * 30 + k + 1, (i + 1) * 30 + k + 1, (i + 1) * 30 + k) for i in range(11) for k in range(29)]
    col = None if paint is None else np.broadcast_to(paint, (len(v), 3))
    o = add(name, v, f, mat, col)
    k = o.modifiers.new('s', 'SOLIDIFY')
    k.thickness = r * .06
    return o


def headphones(at, m, wide, tall, back=0.0, size=1.0, over=None):
    """For listening. [wide] and [tall] are how far the ears and the top are from [at]."""
    at, m = np.asarray(at, float), np.asarray(m, float)
    violet = skin('violet', color=rgb('8B6CF0'), rough=.28, coat=.8)
    soft_ = skin('cushion', color=rgb('2A2140'), rough=.7)
    a = np.linspace(-.12 * math.pi, 1.12 * math.pi, 40)
    band = np.asarray(over) if over is not None else np.array([at + m @ np.array([back, math.cos(x) * wide * 1.06, max(math.sin(x), -.3) * tall * 1.07]) for x in a])
    tube('band', band, lambda u: .034 * size, violet, sides=16, wide=1.5, high=.75, up=tuple(m @ np.array([1, 0, 0])))
    for q in (1, -1):
        c = at + m @ np.array([back, wide * 1.04 * q, -.02])
        turn = Matrix(m).to_euler()
        ball('cushion', c - m @ np.array([0, .035 * q * size, 0]), (.135 * size, .055 * size, .150 * size), soft_, turn=tuple(turn), fine=(28, 20))
        ball('cup', c + m @ np.array([0, .035 * q * size, 0]), (.118 * size, .065 * size, .132 * size), violet, turn=tuple(turn), fine=(28, 20))


def turned(points, yaw, about=(0, 0)):
    p = np.asarray(points, float)
    c, s = math.cos(yaw), math.sin(yaw)
    x, y = p[..., 0] - about[0], p[..., 1] - about[1]
    return np.stack([about[0] + c * x - s * y, about[1] + s * x + c * y, p[..., 2]], -1)


def turn_all(yaw):
    """Turns the finished buddy where it stands. Negative faces the reader."""
    m = Matrix.Rotation(yaw, 4, 'Z')
    for o in bpy.data.objects:
        if o.type not in ('CAMERA', 'LIGHT') and o.name != 'floor':
            o.matrix_world = m @ o.matrix_world


def shoot(path, shadow=False):
    """The buddy without its shadow, or the shadow by itself, which is soft
    enough for a small picture."""
    s = bpy.context.scene
    keep = s.cycles.samples, s.render.resolution_percentage
    for o in bpy.data.objects:
        if o.type in ('CAMERA', 'LIGHT'):
            continue
        if o.name == 'floor':
            o.hide_render = not shadow
        else:
            o.visible_camera = not shadow
    if shadow:
        s.cycles.samples, s.render.resolution_percentage = 12, 40
    s.render.filepath = path
    bpy.ops.render.render(write_still=True)
    s.cycles.samples, s.render.resolution_percentage = keep
