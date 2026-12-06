extends RefCounted
## Ce que l'air VOIT d'un vaisseau construit dans l'atelier (06/12/2026, « construire son vaisseau de A à Z »).
##
## Le chasseur a son fuselage mesuré sur le modèle 3D (réglages « air » de son plan : surfaces de face, de
## côté, de dessus, centre, nez). Un vaisseau construit n'a pas ces mesures : son fuselage, c'est la coque
## qu'on a posée sur le châssis (panneaux de l'armature, plats ou lisses), plus les pièces posées (boîtes,
## poutres, moteurs…) et le cockpit. On mesure donc ici, sur sa vraie forme, les mêmes grandeurs que pour le
## chasseur, et la même loi de l'air s'en sert (scripts/physique/aerodynamique.gd) :
##   - surfaces vues de face, de côté et de dessus : l'OMBRE de la forme sur un plan (une grille de petits
##     carrés : une case est comptée une fois, même si deux pièces se cachent l'une l'autre) ;
##   - centre de ces surfaces ;
##   - nez : section de chaque tranche le long du vaisseau (largeur vue de dessus × hauteur vue de côté,
##     ellipse : π/4 · l · h), plus grande section, et point où la section grandit (moyenne des places pesée
##     par la croissance de la section, comme pour le chasseur) ;
##   - train : les roues posées (environ 0,25 m² de roue et de jambe face au vent pour chacune) ;
##   - longueur (pour l'air très rare).
## Les panneaux qui « portent dans l'air » (surfaces d'aile) n'y sont pas : l'air les voit déjà comme des
## plaques.
## Vaisseau qui garde le fuselage du chasseur : ses mesures restent, la coque construite s'y ajoute.

const Catalogue = preload("res://scripts/atelier/catalogue.gd")

const CASES := 240               # cases sur le plus grand côté de la grille
const CASE_MIN := 0.02           # m
const SURFACE_ROUE := 0.25       # m² face au vent, par roue (roue + jambe)
## Cockpit seul (vaisseau neuf) : sa boîte, mesurée sur le modèle v27 (baignoire, verrière).
const BOITE_COCKPIT := [Vector3(-0.78, -0.45, -1.6), Vector3(0.78, 0.75, 0.9)]


## Ce qui change dans l'air du plan : {} (rien : le chasseur tel qu'il est), ou {"face", "cote", "dessus",
## "centre", "nez", "section_max", "train_point", "train_surface", "longueur", "remplace" (vrai : ces
## mesures remplacent celles du plan ; faux : face, côté et dessus s'ajoutent)}.
static func calculer(plan) -> Dictionary:
	var a_fuselage := false
	var a_cockpit := false
	for p in plan.pieces:
		var m := String(p.get("module", ""))
		if m == "fuselage":
			a_fuselage = true
		elif m == "cockpit":
			a_cockpit = true
	var portants := {}
	for p in plan.pieces:
		if String(p.get("type", "")) == "surface_air" and p.has("groupe"):
			portants[String(p["groupe"])] = true
	var tris := []
	for p in plan.pieces:
		if String(p.get("type", "")) != "panneau":
			continue
		var id := String(p.get("id", ""))
		var ens := id.get_slice("/", 0) if id.contains("/") else id
		if portants.has(ens) or portants.has(id.get_base_dir()):
			continue
		var pts := (p["sommets"] as Array).map(func(x): return Catalogue.vecteur(x))
		for t in Catalogue.triangles_panneau(pts, p.get("triangles", [])):
			tris.append([pts[t[0]], pts[t[1]], pts[t[2]]])
	if a_fuselage:
		if tris.is_empty():
			return {}
		var r := _mesurer(tris)
		r["remplace"] = false
		return r
	# pas de fuselage du chasseur : tout ce qui est posé, et le cockpit
	for p in plan.pieces:
		match String(p.get("type", "")):
			"bloc", "poutre", "plaque":
				var dims := Vector3.ZERO
				var t := String(p["type"])
				if t == "bloc":
					var d: Array = p["dimensions_m"]
					match String(p["forme"]):
						"cylindre":
							dims = Vector3(float(d[0]), float(d[0]), float(d[1]))
						"boule":
							dims = Vector3(float(d[0]), float(d[0]), float(d[0]))
						_:
							dims = Vector3(float(d[0]), float(d[1]), float(d[2]))
				elif t == "poutre":
					dims = Vector3(float(p["largeur_m"]), float(p["hauteur_m"]), float(p["longueur_m"]))
				else:
					dims = Vector3(float(p["largeur_m"]), float(p["epaisseur_m"]), float(p["longueur_m"]))
				var base: Basis = p.get("base", Basis.IDENTITY)
				_boite(tris, Transform3D(base, Catalogue.vecteur(p["position"])), dims)
	if a_cockpit:
		var b0: Vector3 = BOITE_COCKPIT[0]
		var b1: Vector3 = BOITE_COCKPIT[1]
		_boite(tris, Transform3D(Basis.IDENTITY, (b0 + b1) * 0.5), b1 - b0)
	if tris.is_empty():
		return {}
	var r2 := _mesurer(tris)
	r2["remplace"] = true
	var roues: Array = plan.pieces_de_type("roue")
	var pt := Vector3.ZERO
	for p in roues:
		pt += Catalogue.vecteur(p["point"])
	r2["train_point"] = pt / float(maxi(roues.size(), 1))
	r2["train_surface"] = SURFACE_ROUE * roues.size()
	return r2


## Les 12 triangles d'une boîte (centre et orientation xf, côtés dims).
static func _boite(tris: Array, xf: Transform3D, dims: Vector3) -> void:
	var h := dims * 0.5
	var c := []
	for k in 8:
		c.append(xf * Vector3(h.x if k & 1 else -h.x, h.y if k & 2 else -h.y, h.z if k & 4 else -h.z))
	for f in [[0, 1, 3, 2], [4, 5, 7, 6], [0, 1, 5, 4], [2, 3, 7, 6], [0, 2, 6, 4], [1, 3, 7, 5]]:
		tris.append([c[f[0]], c[f[1]], c[f[2]]])
		tris.append([c[f[0]], c[f[2]], c[f[3]]])


## Ombres de la forme vue de face (le long de Z), de côté (X) et de dessus (Y), et le nez.
static func _mesurer(tris: Array) -> Dictionary:
	var bb := AABB(tris[0][0], Vector3.ZERO)
	for t in tris:
		for p in t:
			bb = bb.expand(p)
	var cote := maxf(maxf(bb.size.x, bb.size.y), bb.size.z)
	var h := maxf(cote / CASES, CASE_MIN)
	# face : plan (x, y) ; côté : plan (z, y) ; dessus : plan (x, z)
	var face := _ombre(tris, 0, 1, bb, h)
	var lat := _ombre(tris, 2, 1, bb, h)
	var haut := _ombre(tris, 0, 2, bb, h)
	var aire_f: float = face["aire"]
	var aire_c: float = lat["aire"]
	var aire_d: float = haut["aire"]
	var cf: Vector2 = face["centre"]
	var cc: Vector2 = lat["centre"]
	var cd: Vector2 = haut["centre"]
	var centre := Vector3((cf.x * aire_f + cd.x * aire_d) / maxf(aire_f + aire_d, 1e-9),
		(cf.y * aire_f + cc.y * aire_c) / maxf(aire_f + aire_c, 1e-9),
		(cc.x * aire_c + cd.y * aire_d) / maxf(aire_c + aire_d, 1e-9))
	# tranches le long de Z (du nez, z petit, vers l'arrière) : largeur (dessus) × hauteur (côté)
	var largeurs: PackedFloat64Array = haut["par_v"]   # par case de z (deuxième axe du dessus)
	var hauteurs: PackedFloat64Array = lat["par_u"]    # par case de z (premier axe du côté)
	var n := mini(largeurs.size(), hauteurs.size())
	var smax := 0.0
	var poids := 0.0
	var z_nez := 0.0
	var precedente := 0.0
	for k in n:
		var s := PI * 0.25 * largeurs[k] * hauteurs[k]
		smax = maxf(smax, s)
		if s > precedente:
			poids += s - precedente
			z_nez += (s - precedente) * (bb.position.z + (k + 0.5) * h)
		precedente = maxf(s, precedente)
	return {"face": aire_f, "cote": aire_c, "dessus": aire_d, "centre": centre,
		"nez": Vector3(0.0, centre.y, z_nez / poids if poids > 0.0 else bb.position.z), "section_max": smax,
		"longueur": bb.size.z}


## L'ombre des triangles sur le plan des axes (iu, iv) : {"aire", "centre" (Vector2), "par_u" (longueur
## d'ombre le long de v pour chaque case de u), "par_v" (le long de u pour chaque case de v)}.
static func _ombre(tris: Array, iu: int, iv: int, bb: AABB, h: float) -> Dictionary:
	var u0 := bb.position[iu]
	var v0 := bb.position[iv]
	var nu := maxi(ceili(bb.size[iu] / h), 1)
	var nv := maxi(ceili(bb.size[iv] / h), 1)
	var grille := PackedByteArray()
	grille.resize(nu * nv)
	grille.fill(0)
	for t in tris:
		var a := Vector2((t[0] as Vector3)[iu], (t[0] as Vector3)[iv])
		var b := Vector2((t[1] as Vector3)[iu], (t[1] as Vector3)[iv])
		var c := Vector2((t[2] as Vector3)[iu], (t[2] as Vector3)[iv])
		var aire2 := (b - a).cross(c - a)
		var i0 := clampi(floori((minf(a.x, minf(b.x, c.x)) - u0) / h), 0, nu - 1)
		var i1 := clampi(floori((maxf(a.x, maxf(b.x, c.x)) - u0) / h), 0, nu - 1)
		var j0 := clampi(floori((minf(a.y, minf(b.y, c.y)) - v0) / h), 0, nv - 1)
		var j1 := clampi(floori((maxf(a.y, maxf(b.y, c.y)) - v0) / h), 0, nv - 1)
		if absf(aire2) < 1e-12:
			# vu par la tranche : un trait (une épaisseur de case), pour ne pas perdre une plaque vue de bout
			for i in range(i0, i1 + 1):
				for j in range(j0, j1 + 1):
					var q := Vector2(u0 + (i + 0.5) * h, v0 + (j + 0.5) * h)
					if Geometry2D.get_closest_point_to_segment(q, a, b).distance_to(q) <= h * 0.5 \
							or Geometry2D.get_closest_point_to_segment(q, b, c).distance_to(q) <= h * 0.5:
						grille[j * nu + i] = 1
			continue
		var s := signf(aire2)
		for j in range(j0, j1 + 1):
			var y := v0 + (j + 0.5) * h
			for i in range(i0, i1 + 1):
				var q := Vector2(u0 + (i + 0.5) * h, y)
				if (b - a).cross(q - a) * s >= 0.0 and (c - b).cross(q - b) * s >= 0.0 and (a - c).cross(q - c) * s >= 0.0:
					grille[j * nu + i] = 1
	var nb := 0
	var somme := Vector2.ZERO
	var par_u := PackedFloat64Array()
	par_u.resize(nu)
	par_u.fill(0.0)
	var par_v := PackedFloat64Array()
	par_v.resize(nv)
	par_v.fill(0.0)
	for j in nv:
		for i in nu:
			if grille[j * nu + i] == 1:
				nb += 1
				somme += Vector2(u0 + (i + 0.5) * h, v0 + (j + 0.5) * h)
				par_u[i] += h
				par_v[j] += h
	return {"aire": nb * h * h, "centre": somme / float(maxi(nb, 1)), "par_u": par_u, "par_v": par_v}
