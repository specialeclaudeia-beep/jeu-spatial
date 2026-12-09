extends RefCounted
## Le DESSIN des fils électriques (09/12/2026, Gwenaël : « rends les fils plus beaux, qu'ils puissent se tordre et
## s'adapter à tout »). Chaque fil est un vrai petit tube qui suit son trajet lissé (scripts/atelier/plan.gd,
## trajet_lisse : une courbe qui passe par tous ses points de passage), avec sa gaine de couleur et son vrai
## diamètre (1 à 3 mm). Le même dessin dans l'atelier et dans le jeu. Pour le PC : tous les fils d'une même
## couleur forment un seul maillage (un seul « appel de dessin »).

const Plan = preload("res://scripts/atelier/plan.gd")
const COTES := 6                 # côtés du tube (un fil de 2 mm n'en demande pas plus)


## Les sommets et les normales d'un tube le long d'un trajet (repère tournant sans vrille : on fait glisser le
## repère d'un tronçon au suivant). Ajoutés à st (SurfaceTool, PRIMITIVE_TRIANGLES).
static func ajouter_tube(st: SurfaceTool, trajet: PackedVector3Array, rayon: float, cotes := COTES) -> void:
	var n := trajet.size()
	if n < 2:
		return
	var anneaux := []
	var t0 := (trajet[1] - trajet[0]).normalized()
	var u := (Vector3.UP if absf(t0.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT).cross(t0).normalized()
	var t_avant := t0
	for k in n:
		var t: Vector3
		if k == 0:
			t = t0
		elif k == n - 1:
			t = (trajet[k] - trajet[k - 1]).normalized()
		else:
			t = (trajet[k + 1] - trajet[k - 1]).normalized()
		if t.length_squared() < 0.5:
			t = t_avant
		# le repère glisse : on enlève à u ce qui va dans le sens du nouveau tronçon
		u = (u - t * u.dot(t)).normalized()
		if u.length_squared() < 0.5:
			u = (Vector3.UP if absf(t.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT).cross(t).normalized()
		var w := t.cross(u)
		var anneau := []
		for j in cotes:
			var a := TAU * float(j) / cotes
			var nrm := u * cos(a) + w * sin(a)
			anneau.append([trajet[k] + nrm * rayon, nrm])
		anneaux.append(anneau)
		t_avant = t
	for k in n - 1:
		var a1: Array = anneaux[k]
		var a2: Array = anneaux[k + 1]
		for j in cotes:
			var j2 := (j + 1) % cotes
			for s in [[a1[j], a2[j], a2[j2]], [a1[j], a2[j2], a1[j2]]]:
				for p in s:
					st.set_normal(p[1])
					st.add_vertex(p[0])


## Nombre de triangles du tube d'un trajet.
static func triangles(trajet: PackedVector3Array, cotes := COTES) -> int:
	return maxi(trajet.size() - 1, 0) * cotes * 2


## Les fils d'un plan (plan.fils_lus) en tubes, un maillage par couleur. rayon_min : pour les voir de loin (atelier).
## grilles : ids des fils grillés (dessinés noircis).
static func noeud(fils_lus: Array, rayon_min := 0.0, grilles := {}) -> Node3D:
	var racine := Node3D.new()
	racine.name = "Fils"
	var par_couleur := {}
	for f in fils_lus:
		var c := String(f.get("couleur", "blanc"))
		if grilles.has(String(f["id"])):
			c = "noir"
		if not par_couleur.has(c):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			par_couleur[c] = st
		ajouter_tube(par_couleur[c], f["trajet"], maxf(float(f["diametre"]) * 0.5, rayon_min))
	for c in par_couleur:
		var mi := MeshInstance3D.new()
		mi.name = "Fils_" + String(c)
		mi.mesh = (par_couleur[c] as SurfaceTool).commit()
		mi.material_override = materiau(Plan.COULEURS_FIL.get(c, Color.WHITE))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.set_meta("fils", true)
		racine.add_child(mi)
	return racine


## Coupe les fils qui vont sur une pièce mobile (aile, train…) : le bout posé sur la pièce mobile suit
## la pièce, le reste reste sur la coque ; la coupure est au point du trajet le plus proche de la charnière.
## arts : id de pièce → articulation ; charnieres : articulation → [point, axe] de la charnière
## (axe nul : un simple point).
## Rend articulation ("" = coque) → liste de morceaux (mêmes clés qu'un fil : id, trajet, diametre, couleur).
static func decouper(fils_lus: Array, arts: Dictionary, charnieres: Dictionary) -> Dictionary:
	var r := {}
	for f in fils_lus:
		var t: PackedVector3Array = f["trajet"]
		var n := t.size()
		var a_de := String(arts.get(String(f["de"]), ""))
		var a_vers := String(arts.get(String(f["vers"]), ""))
		if not charnieres.has(a_de):
			a_de = ""
		if not charnieres.has(a_vers):
			a_vers = ""
		if a_de == a_vers or n < 2:
			_ajouter_morceau(r, a_de, f, t)
			continue
		var kd := _plus_proche(t, charnieres[a_de]) if a_de != "" else 0
		var kv := _plus_proche(t, charnieres[a_vers], true) if a_vers != "" else n - 1
		kv = maxi(kv, kd)
		if a_de != "":
			_ajouter_morceau(r, a_de, f, t.slice(0, kd + 1))
		_ajouter_morceau(r, "", f, t.slice(kd, kv + 1))
		if a_vers != "":
			_ajouter_morceau(r, a_vers, f, t.slice(kv, n))
	return r


static func _plus_proche(t: PackedVector3Array, c: Array, dernier := false) -> int:
	var p: Vector3 = c[0]
	var axe: Vector3 = (c[1] as Vector3).normalized() if (c[1] as Vector3).length() > 0.0 else Vector3.ZERO
	var k := 0
	var d := INF
	for i in t.size():
		var u := t[i] - p
		var di := (u - axe * u.dot(axe)).length_squared()
		if di < d or (dernier and di <= d):
			d = di
			k = i
	return k


static func _ajouter_morceau(r: Dictionary, art: String, f: Dictionary, t: PackedVector3Array) -> void:
	if t.size() < 2:
		return
	if not r.has(art):
		r[art] = []
	var m := f.duplicate()
	m["trajet"] = t
	(r[art] as Array).append(m)


static func materiau(couleur: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = couleur
	m.roughness = 0.5
	m.metallic = 0.0
	return m


## Un trait fin qui suit le trajet, vu à travers la coque (atelier : pour voir les fils cachés dans le vaisseau).
static func trait_a_travers(trajet: PackedVector3Array, couleur: Color) -> MeshInstance3D:
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for p in trajet:
		im.surface_add_vertex(p)
	im.surface_end()
	var mi := MeshInstance3D.new()
	mi.mesh = im
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = couleur
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if couleur.a < 1.0 else BaseMaterial3D.TRANSPARENCY_DISABLED
	m.no_depth_test = true
	m.render_priority = 2
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
