# Moteurs du chasseur v27 -> pièces de l'atelier (12/12/2026, demande de Gwenaël : « rajoute les moteurs du
# chasseur aux moteurs disponibles »). Lit vaisseau_v27.blend et écrit, pour Godot, les triangles de chaque
# moteur par matière (repère Godot de la pièce : X droite, Y haut, Z vers l'arrière = sortie du jet).
# Lancer : python extraire_moteurs.py <vaisseau_v27.blend> <dossier de sortie>
import bpy, bmesh, sys, math, json
from mathutils import Vector
src, sortie = sys.argv[-2], sys.argv[-1]
bpy.ops.wm.open_mainfile(filepath=src)

def srgb(c):
    return [round((12.92 * x) if x <= 0.0031308 else (1.055 * x ** (1 / 2.4) - 0.055), 4) for x in c]

def matiere(m):
    b = [n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED'][0]
    return {"nom": m.name.split(".")[0], "couleur": srgb(b.inputs["Base Color"].default_value[:3]),
        "metal": round(b.inputs["Metallic"].default_value, 2), "rugosite": round(b.inputs["Roughness"].default_value, 2)}

def godot(v):   # Blender (x, y, z) -> Godot (x, z, -y)
    return Vector((v.x, v.z, -v.y))

class Morceaux:
    def __init__(self):
        self.par_cle = {}
    def ajouter(self, mat, anneau, a, b, c):
        cle = (mat["nom"], anneau)
        if cle not in self.par_cle:
            self.par_cle[cle] = dict(mat, anneau=anneau, sommets=[])
        n = (b - a).cross(c - a)
        if n.length < 1e-10:
            return
        for p in (a, b, c):
            self.par_cle[cle]["sommets"] += [round(p.x, 4), round(p.y, 4), round(p.z, 4)]
    def liste(self):
        return list(self.par_cle.values())

def trianguler(face_pts):
    return [(face_pts[0], face_pts[i], face_pts[i + 1]) for i in range(1, len(face_pts) - 1)]

# ---------- moteur d'aile : la demi-nacelle de l'aile haut droit, et son miroir ----------
aile = bpy.data.objects["Aile_haut_droit"]
me = aile.data
cx = bpy.data.objects["Point_moteur_haut_droit"].location.x
Y0, Y1, RMAX = -4.1, -0.85, 0.67
mats = [matiere(m) for m in me.materials]
# milieu de la nacelle (repère de la pièce : origine sur l'axe, au milieu de la longueur)
ym = (Y0 + Y1) * 0.5
haut = Morceaux(); bas = Morceaux()
nb = 0
for p in me.polygons:
    vs = [me.vertices[i].co for i in p.vertices]
    if not all(math.hypot(v.x - cx, v.z) <= RMAX and Y0 <= v.y <= Y1 for v in vs):
        continue
    zmax = max(abs(v.z) for v in vs)
    if mats[p.material_index]["nom"] in ("Coque", "Orange") and zmax < 0.13:
        continue    # peau de l'aile
    if zmax < 0.005:
        continue    # fond plat de la demi-nacelle
    nb += 1
    pts = [godot(Vector((v.x - cx, v.y - ym, v.z))) for v in vs]
    for t in trianguler(pts):
        haut.ajouter(mats[p.material_index], -1, *t)
        m = [Vector((q.x, -q.y, q.z)) for q in t]      # miroir (haut <-> bas) : ordre inversé
        bas.ajouter(mats[p.material_index], -1, m[0], m[2], m[1])
print("moteur d'aile :", nb, "faces")
tous = [v for k in haut.liste() for v in [k["sommets"][i:i + 3] for i in range(0, len(k["sommets"]), 3)]]
zs = [v[2] for v in tous]
aile_json = {"source": "chasseur v27, nacelle de l'aile haut droit", "poussee_kn": 200.0,
    "rayon_m": 0.645, "longueur_m": round(Y1 - Y0, 3),
    "sortie_jet_z": round(-(-4.0 - ym), 4), "lueur": {"z": round(-(-3.81 - ym), 4), "rayon": 0.3},
    "haut": haut.liste(), "bas": bas.liste()}
json.dump(aile_json, open(sortie + "/moteur_aile.json", "w"), separators=(",", ":"))

# ---------- moteur central : corps fixe et les trois anneaux de la tuyère ----------
pivot = bpy.data.objects["Pivot_tuyere_centrale"].matrix_world.translation
cen = Morceaux()
for nom, anneau in (("Moteur_central", -1), ("Tuyere_segment_1", 0), ("Tuyere_segment_2", 1), ("Tuyere_segment_3", 2)):
    o = bpy.data.objects[nom]
    ms = [matiere(m) for m in o.data.materials]
    for p in o.data.polygons:
        pts = [godot(o.matrix_world @ o.data.vertices[i].co - pivot) for i in p.vertices]
        for t in trianguler(pts):
            cen.ajouter(ms[p.material_index], anneau, *t)
anneaux = [0.26, 0.26, 0.28]
central = {"source": "chasseur v27, moteur central et tuyère à trois anneaux", "poussee_kn": 200.0,
    "anneaux_m": anneaux, "sortie_jet_z": round(-(-5.05 - pivot.y), 4),
    "lueur": {"z": round(-(-4.82 - pivot.y), 4), "rayon": 0.41}, "morceaux": cen.liste()}
json.dump(central, open(sortie + "/moteur_central.json", "w"), separators=(",", ":"))
for nom, d in (("aile", aile_json["haut"]), ("central", central["morceaux"])):
    print(nom, [(k["nom"], k["anneau"], len(k["sommets"]) // 9) for k in d])
