# Vaisseau v28 : les 4 moteurs des ailes deviennent de vrais moteurs ronds.
# En v27, chaque aile portait une MOITIÉ de moteur (demi-cylindre) : ailes fermées, les deux moitiés
# formaient un moteur ; ailes ouvertes, chaque moteur se coupait en deux.
# Ici : on garde le dessin de la moitié, on lui ajoute sa moitié miroir (moteur entier), et on le pousse
# vers l'extérieur de l'aile d'un rayon (ailes fermées : deux moteurs l'un sur l'autre, sans se toucher
# l'intérieur), posé sur un mât. Lueur et jet suivent. Physique (points de poussée, masses) inchangée.
# Lancer : python modeliser_v28.py <v27.blend> <glb v27 (liste des objets)> <sortie v28.blend> <sortie .glb>
import bpy, bmesh, sys, math, json, struct
from mathutils import Vector, Matrix
src, ref, out, glb = sys.argv[-4], sys.argv[-3], sys.argv[-2], sys.argv[-1]
bpy.ops.wm.open_mainfile(filepath=src)

DZ = 0.65            # décalage du moteur vers l'extérieur de l'aile (rayon de la nacelle : 0,645 m)
Y0, Y1 = -4.1, -0.85 # longueur de la nacelle (repère de l'aile, Blender : -Y = arrière)
RMAX = 0.67

def dans_nacelle(vs, cx):
    return all(math.hypot(v.x - cx, v.z) <= RMAX and Y0 <= v.y <= Y1 for v in vs)

def boite(bm, c, d, mat):
    r = bmesh.ops.create_cube(bm, size=1.0)
    for v in r['verts']:
        v.co = Vector((c[0] + v.co.x * d[0], c[1] + v.co.y * d[1], c[2] + v.co.z * d[2]))
    for f in {f for v in r['verts'] for f in v.link_faces}:
        f.material_index = mat

def miroir_et_pousser(bm, faces, dz):
    """Copie les faces, ajoute leur miroir (z -> -z), soude la couture, pousse le tout de dz."""
    haut = bmesh.ops.duplicate(bm, geom=faces)
    fh = [g for g in haut['geom'] if isinstance(g, bmesh.types.BMFace)]
    bas = bmesh.ops.duplicate(bm, geom=fh)
    fb = [g for g in bas['geom'] if isinstance(g, bmesh.types.BMFace)]
    vb = [g for g in bas['geom'] if isinstance(g, bmesh.types.BMVert)]
    for v in vb:
        v.co.z = -v.co.z
    bmesh.ops.reverse_faces(bm, faces=fb)
    vs = list({v for f in fh + fb for v in f.verts})
    bmesh.ops.remove_doubles(bm, verts=vs, dist=1e-4)
    return fh, fb

faits = set()
for nom in ("Aile_haut_droit", "Aile_haut_gauche", "Aile_bas_droit", "Aile_bas_gauche"):
    aile = bpy.data.objects[nom]
    cote = nom.split("_", 1)[1]
    cx = bpy.data.objects["Point_moteur_" + cote].location.x
    me = aile.data
    if me.name not in faits:
        faits.add(me.name)
        mats = [m.name for m in me.materials]
        bm = bmesh.new(); bm.from_mesh(me)
        nac = []
        for f in bm.faces:
            vs = [v.co for v in f.verts]
            if not dans_nacelle(vs, cx):
                continue
            zmax = max(abs(v.z) for v in vs)
            if mats[f.material_index] in ("Coque", "Orange") and zmax < 0.13:
                continue      # peau de l'aile sous la nacelle : on la garde
            nac.append(f)
        plats = [f for f in nac if max(abs(v.co.z) for v in f.verts) < 0.005]
        nac_garde = [f for f in nac if f not in plats]
        fh, fb = miroir_et_pousser(bm, nac_garde, DZ)
        bmesh.ops.delete(bm, geom=nac, context='FACES')
        moteur_vs = {v for f in bm.faces if f in set(fh) | set(fb) for v in f.verts}
        for v in moteur_vs:
            v.co.z += DZ
        # mât entre l'aile et le moteur (carénage, couleur de la coque)
        boite(bm, (cx, -2.25, DZ * 0.5), (0.16, 2.3, DZ), mats.index("Coque"))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        bm.to_mesh(me); bm.free(); me.update()
        zs = [v.co.z for v in me.vertices if Y0 <= v.co.y <= Y1 and abs(v.co.x - cx) < 0.7]
        print(nom, me.name, "nacelle", len(nac), "faces ; z moteur", round(min(zs), 3), round(max(zs), 3))
    # lueur : demi-disque -> disque entier, au centre du moteur
    lu = bpy.data.objects["Lueur_moteur_aile_" + cote]
    bm = bmesh.new(); bm.from_mesh(lu.data)
    d = bmesh.ops.duplicate(bm, geom=bm.faces[:])
    fb = [g for g in d['geom'] if isinstance(g, bmesh.types.BMFace)]
    for v in [g for g in d['geom'] if isinstance(g, bmesh.types.BMVert)]:
        v.co.z = -v.co.z
    bmesh.ops.reverse_faces(bm, faces=fb)
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-4)
    for v in bm.verts:
        v.co.z += DZ
    bm.to_mesh(lu.data); bm.free()
    # jet : demi-cône -> cône entier, déplacé au centre du moteur
    pa = bpy.data.objects["Panache_moteur_aile_" + cote]
    bm = bmesh.new(); bm.from_mesh(pa.data)
    if min(v.co.z for v in bm.verts) > -0.01:
        d = bmesh.ops.duplicate(bm, geom=bm.faces[:])
        fb = [g for g in d['geom'] if isinstance(g, bmesh.types.BMFace)]
        for v in [g for g in d['geom'] if isinstance(g, bmesh.types.BMVert)]:
            v.co.z = -v.co.z
        bmesh.ops.reverse_faces(bm, faces=fb)
        bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-4)
    bm.to_mesh(pa.data); bm.free()
    pa.location.z += DZ
    aile["note_moteur"] = "moteur rond entier (v28), pousse de %.2f m vers l'exterieur de l'aile ; point de poussee inchange" % DZ

bpy.context.view_layer.update()
# contrôle : ailes fermées (angle 0), les moteurs haut et bas d'un même côté ne se touchent pas
for cote in ("droit", "gauche"):
    bornes = {}
    for hb in ("haut", "bas"):
        a = bpy.data.objects["Aile_%s_%s" % (hb, cote)]
        cx = bpy.data.objects["Point_moteur_%s_%s" % (hb, cote)].location.x
        vs = [a.matrix_world @ v.co for v in a.data.vertices if Y0 <= v.co.y <= Y1 and abs(v.co.x - cx) < 0.7 and v.co.z > 0.02]
        bornes[hb] = (round(min(v.z for v in vs), 3), round(max(v.z for v in vs), 3))
    print(cote, "ailes ouvertes, z monde des moteurs", bornes)

# export : mêmes objets que vaisseau_exterieur.glb de la v27, mêmes réglages
b = open(ref, 'rb').read(); n = struct.unpack('<I', b[12:16])[0]
noms = {x['name'] for x in json.loads(b[20:20 + n])['nodes']}
for o in bpy.data.objects:
    o.select_set(o.name in noms)
bpy.ops.export_scene.gltf(filepath=glb, export_format='GLB', export_extras=True, use_selection=True)
bpy.ops.wm.save_as_mainfile(filepath=out, compress=True)
