"""Muuntaa C-130 Transport -mallin (hjmediastudios, CC BY 3.0) pelin koneeksi (models/c130.glb).

    python build_plane.py "HJ Media Studios - C130 Transport.blend" c130.glb tail.glb

Vaatii Python-paketit bpy ja numpy. Laskutelineet jätetään pois ja luukut suljetaan,
potkurit ja ramppi jäävät omiksi osikseen ja kone skaalataan niin, että lattia on y = 0
ja rampin sarana origossa (scripts/aircraft.gd siirtää sen paikalleen). Blenderin -Y on nokan suunta.
Matkustamosta otetaan vain rampin yläpuolinen sisäpinta (tail.glb), jonka build_cabin.py liittää ruumaan.
"""
import math
import sys

import bpy
import numpy as np
from mathutils import Matrix

SOURCE, OUT, TAIL = sys.argv[1:4]
SCALE = 4.2
HINGE = np.array([0.0, 0.977, 0.222])     # rampin sarana mallin mitoissa
RAMP_SHORTEN = 0.61          # rampin takaosa on oikeassa koneessa erillinen ovi
SKIP = ("Guide Plane", "Shape.", "RampPiston", "Gear.", "Wheels.", "Cube.023", "Wiper", "OilLine")
CABIN = ("Strut", "Interior", "Interior Floor", "Lamp")


def pieces():
    bpy.ops.wm.open_mainfile(filepath=SOURCE, load_ui=False, use_scripts=False)
    pose = bpy.data.objects["PlaneBones"].pose.bones
    for b in pose:
        if b.name.startswith("GearFlap"):
            for c in b.constraints:
                c.mute = True
            b.matrix_basis = Matrix()         # lepoasennossa telineluukut ovat kiinni
    for o in bpy.data.objects:
        if o.name.startswith(("Engine.", "Prop.")):
            for m in o.modifiers:
                if m.type == "SUBSURF":
                    m.levels = 1
    bpy.context.view_layer.update()
    graph = bpy.context.evaluated_depsgraph_get()
    for o in bpy.data.objects:
        if o.type != "MESH" or o.name.startswith(SKIP):
            continue
        e = o.evaluated_get(graph)
        m = e.to_mesh()
        if not len(m.polygons):
            continue
        m.calc_loop_triangles()
        v = np.empty(len(m.vertices) * 3)
        m.vertices.foreach_get("co", v)
        w = np.array(e.matrix_world)
        v = v.reshape(-1, 3) @ w[:3, :3].T + w[:3, 3]
        n = len(m.loop_triangles)
        t, l, k = np.empty(n * 3, int), np.empty(n * 3, int), np.empty(n, int)
        m.loop_triangles.foreach_get("vertices", t)
        m.loop_triangles.foreach_get("loops", l)
        m.loop_triangles.foreach_get("material_index", k)
        uv = np.zeros(len(m.loops) * 2)
        if m.uv_layers:
            m.uv_layers.active.data.foreach_get("uv", uv)
        t, l = t.reshape(-1, 3), l.reshape(-1, 3)
        if np.linalg.det(w[:3, :3]) < 0:
            t, l = t[:, ::-1], l[:, ::-1]
        names = [x.name if x else "Hull" for x in m.materials] or ["Hull"]
        if o.name == "Interior Struts":
            names = ["Strut"]
        yield o.name, v, t, uv.reshape(-1, 2)[l], np.array([names[min(i, len(names) - 1)] for i in k])
        e.to_mesh_clear()


def main():
    groups = {}
    for name, v, t, uv, mat in pieces():
        v = (v - HINGE) * SCALE
        origin = np.array([0, 0, 0])
        if name.startswith("Prop.") and name[5:6].isdigit():
            tip = v[v[:, 1] < v[:, 1].min() + 0.12]          # navan kärki on potkurin akselilla
            origin = np.array([tip[:, 0].mean(), v[:, 1].mean(), tip[:, 2].mean()])
            node = name.replace(".", "_")
            parts = [(node, np.ones(len(t), bool))]
        elif name == "Ramp":
            node = "Ramp"
            a = math.radians(6.95)
            y, z = v[:, 1].copy(), v[:, 2].copy()
            v[:, 1], v[:, 2] = (y * math.cos(a) - z * math.sin(a)) * RAMP_SHORTEN, y * math.sin(a) + z * math.cos(a)
            print("ramppi", v.min(0), v.max(0))
            parts = [(node, np.ones(len(t), bool))]
        else:
            cabin = np.isin(mat, CABIN)
            mid = v[t].mean(1)
            inside = cabin & (np.abs(mid[:, 0]) < 2.1)
            parts = [("Airframe", ~inside), ("Tail", inside & (mat == "Interior") & (mid[:, 1] > -0.02))]
        for node, keep in parts:
            if keep.any():
                g = groups.setdefault(node, {"o": origin, "v": [], "t": [], "uv": [], "m": [], "n": 0})
                g["v"].append(v - origin)
                g["t"].append(t[keep] + g["n"])
                g["uv"].append(uv[keep])
                g["m"] += mat[keep].tolist()
                g["n"] += len(v)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mats = {}
    for node, g in groups.items():
        v, t, uv = (np.concatenate(g[k]) for k in ("v", "t", "uv"))
        used, inv = np.unique(t, return_inverse=True)
        me = bpy.data.meshes.new(node)
        me.from_pydata((v[used] * [-1, -1, 1]).tolist(), [], inv.reshape(-1, 3).tolist())
        o = bpy.data.objects.new(node, me)
        o.location = (-g["o"][0], -g["o"][1], g["o"][2])
        bpy.context.scene.collection.objects.link(o)
        for m in dict.fromkeys(g["m"]):
            mats.setdefault(m, bpy.data.materials.new(m))
            me.materials.append(mats[m])
        slot = {m.name: i for i, m in enumerate(me.materials)}
        me.polygons.foreach_set("material_index", [slot[m] for m in g["m"]])
        me.uv_layers.new(name="UVMap").data.foreach_set("uv", uv.reshape(-1).tolist())
        me.shade_smooth()
        me.set_sharp_from_angle(angle=math.radians(35))
        print(node, len(t), np.round(o.location, 2), v.min(0).round(2), v.max(0).round(2), sorted(slot))
    for path, tail in ((TAIL, True), (OUT, False)):
        for o in bpy.data.objects:
            o.select_set((o.name == "Tail") == tail)
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_animations=False, export_yup=True, use_selection=True)


main()
