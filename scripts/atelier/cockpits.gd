extends RefCounted
## COCKPITS (11/12/2026, demande de Gwenaël : « plusieurs cockpits, de plusieurs tailles et de plusieurs
## formes, et/ou une fonctionnalité qui permet de créer des cockpits »).
##
## Le poste du pilote (siège, manche, levier des gaz, écrans, boutons : modèle cockpit.glb) ne change pas :
## le pilote a toujours la même taille. Ce qui change, c'est ce qu'il y a AUTOUR : la coque du cockpit, sa
## verrière et ses arceaux. Ils sont FABRIQUÉS ici à partir de quelques réglages :
##   forme    : bulle, goutte, facettes, cabine, panoramique (FORMES)
##   longueur, largeur, hauteur (de la verrière au-dessus du rebord), en mètres
##   arceaux  : nombre d'arceaux de la verrière (en plus de ceux du pare-brise et de l'arrière)
##   matiere  : matière de la coque
## Les trois pièces fabriquées sont des coques lisses (pièces « panneau » à triangles, comme le fuselage
## « Habiller ») : leur masse, leur centre et leur inertie, l'air qui les freine, la pression de la cabine et
## leur dessin se calculent avec le même code que le reste du vaisseau. Le volume d'air de la cabine est
## celui que la coque enferme.
##
## Repère du plan : +X droite, +Y haut, -Z avant ; l'œil du pilote est en (0 ; 0,58 ; 0,38).
## Dans le plan : donnees["cockpit"] = {réglages…, "avant": ce que le cockpit d'origine avait (pour revenir)}.
## Sans « cockpit » : le cockpit d'origine (celui du chasseur), inchangé.

const Catalogue = preload("res://scripts/atelier/catalogue.gd")

const IDS := ["Cockpit_coque", "Cockpit_vitrage", "Cockpit_arceaux"]
## Pièces du cockpit d'origine remplacées par les trois pièces fabriquées (verrière, cadre).
const IDS_REMPLACES := ["Cockpit_verriere", "Cockpit_cadre", "Verriere", "Verriere_cadre"]
## Maillages du modèle cockpit.glb qui ne sont plus dessinés (l'ancienne verrière et son cadre).
const MAILLAGES_CACHES := ["Cockpit_verriere", "Cockpit_cadre"]

const FORMES := {
	"bulle": {"nom": "Bulle", "description": "Verrière ronde d'une seule pièce : on voit tout autour."},
	"goutte": {"nom": "Goutte", "description": "Verrière en goutte d'eau qui s'affine vers l'arrière : glisse mieux dans l'air."},
	"facettes": {"nom": "Facettes", "description": "Vitres plates et arêtes vives, comme un vaisseau furtif."},
	"cabine": {"nom": "Cabine", "description": "Toit de métal, grand pare-brise et fenêtres sur les côtés (navette, cargo)."},
	"panoramique": {"nom": "Panoramique", "description": "Vitrée jusqu'au bas des côtés : la plus grande vue, et la plus lourde."},
}
const ORDRE_FORMES := ["bulle", "goutte", "facettes", "cabine", "panoramique"]
const LIMITES := {"longueur": [5.0, 10.0], "largeur": [1.95, 3.4], "hauteur": [0.8, 1.8], "arceaux": [0, 6]}
const MATIERES_COQUE := ["aluminium_lithium", "titane", "composite_carbone", "acier"]
const EPAISSEUR_COQUE := {"aluminium_lithium": 0.002, "titane": 0.0015, "composite_carbone": 0.003, "acier": 0.0015}
const DEFAUT := {"forme": "bulle", "longueur": 5.2, "largeur": 2.0, "hauteur": 0.95, "arceaux": 1, "matiere": "aluminium_lithium"}

## Les cockpits tout faits (le catalogue du bouton « Cockpit ▾ »).
const MODELES := [
	{"id": "bulle_compacte", "nom": "Bulle compacte", "reglages": {"forme": "bulle", "longueur": 5.0, "largeur": 1.96, "hauteur": 0.88, "arceaux": 0}},
	{"id": "bulle_chasseur", "nom": "Bulle de chasseur", "reglages": {"forme": "bulle", "longueur": 5.8, "largeur": 2.05, "hauteur": 0.98, "arceaux": 1}},
	{"id": "goutte_longue", "nom": "Goutte longue", "reglages": {"forme": "goutte", "longueur": 6.8, "largeur": 2.0, "hauteur": 1.0, "arceaux": 2}},
	{"id": "facettes", "nom": "Facettes furtives", "reglages": {"forme": "facettes", "longueur": 5.6, "largeur": 2.2, "hauteur": 0.95, "arceaux": 1, "matiere": "titane"}},
	{"id": "panoramique", "nom": "Panoramique", "reglages": {"forme": "panoramique", "longueur": 5.8, "largeur": 2.4, "hauteur": 1.15, "arceaux": 2}},
	{"id": "cabine_navette", "nom": "Cabine de navette", "reglages": {"forme": "cabine", "longueur": 6.6, "largeur": 2.7, "hauteur": 1.45, "arceaux": 1}},
	{"id": "grand_poste", "nom": "Grand poste de cargo", "reglages": {"forme": "cabine", "longueur": 9.0, "largeur": 3.3, "hauteur": 1.75, "arceaux": 2, "matiere": "acier"}},
]

const OEIL := Vector3(0.0, 0.58, 0.38)
## Le poste du pilote tient entre ces deux plans (baignoire d'origine, de z −2,0 à +1,2, et le haut de
## son dossier) : la partie droite du cockpit (sans le nez ni la queue) les dépasse toujours.
const Z_AVANT_POSTE := -2.15
const Z_ARRIERE_POSTE := 1.5
const FOND := -0.62           # m : dessous du cockpit (le fond de la baignoire est à −0,45)
const PONT := 0.1             # m : hauteur du dessus de la coque (nez, queue) au-dessus du rebord
const LARGEUR_ARCEAU := 0.05
const EPAISSEUR_ARCEAU := 0.025
const EQUIPEMENT_M3 := 1.2    # le pilote, son siège, les consoles : pas de l'air
## Points du poste qui doivent rester DANS la coque (haut du dossier, avant de la baignoire, rebords,
## tête du pilote). Le test vérifie tous les sommets du modèle ; ceux-ci servent à hausser la verrière.
const POINTS_POSTE := [Vector3(0.56, 0.96, 1.2), Vector3(0.41, 0.61, -2.0), Vector3(0.21, 0.92, 0.9), Vector3(0.82, 0.36, 1.2),
	Vector3(0.83, -0.46, -1.98), Vector3(0.83, -0.46, 1.18), Vector3(0.82, 0.36, -0.6), Vector3(0.0, 0.88, 0.38),
	Vector3(0.22, 0.84, 0.38), Vector3(0.62, 0.31, -1.45), Vector3(0.82, 0.22, -1.8), Vector3(0.82, 0.22, 1.1)]


# =====================================================================
# RÉGLAGES
# =====================================================================
static func reglages_complets(r: Dictionary) -> Dictionary:
	var c := DEFAUT.duplicate()
	for k in r:
		if DEFAUT.has(k):
			c[k] = r[k]
	if not FORMES.has(String(c["forme"])):
		c["forme"] = "bulle"
	if not MATIERES_COQUE.has(String(c["matiere"])):
		c["matiere"] = "aluminium_lithium"
	for k in ["longueur", "largeur", "hauteur"]:
		c[k] = snappedf(clampf(float(c[k]), LIMITES[k][0], LIMITES[k][1]), 0.01)
	c["arceaux"] = clampi(int(c["arceaux"]), LIMITES["arceaux"][0], LIMITES["arceaux"][1])
	# la verrière monte assez pour la tête du pilote et le dossier de son siège
	var h := float(c["hauteur"])
	for i in 30:
		var cc := c.duplicate()
		cc["hauteur"] = h
		if _tout_dedans(cc):
			break
		h += 0.03
	c["hauteur"] = snappedf(minf(h, LIMITES["hauteur"][1] + 0.6), 0.01)
	return c


static func _tout_dedans(r: Dictionary) -> bool:
	var g := _gabarit(r)
	for p in POINTS_POSTE:
		for s in [1.0, -1.0]:
			if not _dedans(g, Vector3(p.x * s, p.y, p.z)):
				return false
	return true


static func modele(id: String) -> Dictionary:
	for m in MODELES:
		if String(m["id"]) == id:
			return m
	return {}


static func nom_reglages(r: Dictionary) -> String:
	for m in MODELES:
		if reglages_complets(m["reglages"]) == reglages_complets(r):
			return String(m["nom"])
	return "Cockpit « %s » sur mesure" % String(FORMES[String(r.get("forme", "bulle"))]["nom"]).to_lower()


# =====================================================================
# LA FORME : une suite de sections (coupes) le long de l'axe avant-arrière
# =====================================================================
## Les grandeurs qui ne dépendent que des réglages.
static func _gabarit(r: Dictionary) -> Dictionary:
	var forme := String(r["forme"])
	var l := float(r["longueur"])
	var w0 := float(r["largeur"]) * 0.5
	var h := float(r["hauteur"])
	var ln := clampf(0.2 * l, 0.75, 2.0)           # le nez
	var lt := clampf(0.18 * l, 0.75, 2.2)          # la queue
	if forme == "goutte":
		lt = clampf(0.3 * l, 1.3, 3.2)
	var b := maxf(l - ln - lt, Z_ARRIERE_POSTE - Z_AVANT_POSTE)
	var plus := b - (Z_ARRIERE_POSTE - Z_AVANT_POSTE)
	var za := Z_AVANT_POSTE - 0.35 * plus
	var zb := Z_ARRIERE_POSTE + 0.65 * plus
	var seuil := 0.0 if forme == "panoramique" else 0.25
	var g := {"forme": forme, "w0": w0, "h": h, "zn": za - ln, "za": za, "zb": zb, "zq": zb + lt, "ln": ln, "lt": lt,
		"seuil": seuil, "hb": seuil - FOND,
		"z_descente": (Z_ARRIERE_POSTE - 0.2) if forme == "goutte" else (zb - 0.25),
		"fin_verre": 0.42 if forme == "goutte" else 0.5,
		"montee": 0.85 if forme == "cabine" else minf(1.2, 0.4 * b),
		"nu": {"bulle": 2.0, "goutte": 2.2, "facettes": 2.6, "cabine": 5.0, "panoramique": 2.2}[forme],
		"nl": 8.0 if forme == "facettes" else 6.0,
		"mu": 4 if forme == "facettes" else 16, "ml": 4 if forme == "facettes" else 10}
	if forme == "panoramique":
		g["hb"] = g["seuil"] - FOND
	return g


static func _arrondi(t: float) -> float:
	t = clampf(t, 0.0, 1.0)
	return sqrt(maxf(1.0 - (1.0 - t) * (1.0 - t), 0.0))


## La coupe à l'abscisse z : demi-largeur w, hauteur du dessus au-dessus du rebord ht, profondeur du
## dessous sous le rebord hb, et ce qui est vitré.
static func _coupe(g: Dictionary, z: float) -> Dictionary:
	var forme := String(g["forme"])
	var w0 := float(g["w0"])
	var h := float(g["h"])
	var za := float(g["za"])
	var hb0 := float(g["hb"])
	var c := {"w": w0, "ht": h, "hb": hb0, "verre": false, "fenetre": false}
	if z < za:
		# le nez : plus étroit, plus bas, le dessous remonte
		var e := _arrondi((z - float(g["zn"])) / float(g["ln"]))
		c["w"] = w0 * (0.12 + 0.88 * e)
		c["ht"] = PONT * (0.3 + 0.7 * e)
		c["hb"] = hb0 * (0.3 + 0.7 * e)
		return c
	var e2 := _arrondi((z - za) / float(g["montee"]))
	var ht := PONT + (h - PONT) * e2
	# l'arrière : le dessus redescend (verrière arrondie, puis la queue), la coque se resserre
	var z1 := float(g["z_descente"])
	var zq := float(g["zq"])
	if z > z1:
		var s := clampf((z - z1) / (zq - z1), 0.0, 1.0)
		var p := 2.0 if forme == "goutte" else 1.6
		ht = PONT * 0.6 + (ht - PONT * 0.6) * (1.0 - pow(s, p))
		c["w"] = w0 * (1.0 - 0.55 * s * s)
		c["hb"] = hb0 * (1.0 - 0.5 * s * s)
	c["ht"] = ht
	var vitree := ht >= float(g["fin_verre"]) * h and z <= zq - 0.15
	match forme:
		"cabine":
			# pare-brise devant le pilote, puis toit de métal ; fenêtres sur les côtés jusqu'au dossier
			c["verre"] = z < OEIL.z - 0.95
			c["fenetre"] = z < Z_ARRIERE_POSTE - 0.3
		_:
			c["verre"] = vitree
	return c


## Les points d'une coupe (x, y), dans l'ordre : rebord droit, dessus, rebord gauche, dessous. Les mu
## premiers segments sont ceux du dessus (verrière possible).
static func _points(g: Dictionary, c: Dictionary) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var mu := int(g["mu"])
	var ml := int(g["ml"])
	var nu := float(g["nu"])
	var nl := float(g["nl"])
	var w := float(c["w"])
	var ys := float(g["seuil"])
	for k in mu + 1:
		var th := PI * float(k) / float(mu)
		pts.append(Vector2(w * _sp(cos(th), nu), ys + float(c["ht"]) * _sp(sin(th), nu)))
	for k in range(1, ml):
		var th2 := PI + PI * float(k) / float(ml)
		pts.append(Vector2(w * _sp(cos(th2), nl), ys + float(c["hb"]) * _sp(sin(th2), nl)))
	return pts


static func _sp(v: float, n: float) -> float:
	return signf(v) * pow(absf(v), 2.0 / n)


## Vrai si le point est dans la coque (dans le polygone de sa coupe).
static func _dedans(g: Dictionary, p: Vector3) -> bool:
	if p.z <= float(g["zn"]) or p.z >= float(g["zq"]):
		return false
	return Geometry2D.is_point_in_polygon(Vector2(p.x, p.y), _points(g, _coupe(g, p.z)))


static func contient(r: Dictionary, p: Vector3) -> bool:
	return _dedans(_gabarit(reglages_complets(r)), p)


## Les abscisses des coupes : serrées dans le nez, régulières ensuite, et une à chaque limite de vitre.
static func _stations(g: Dictionary) -> Array:
	var zs := []
	var zn := float(g["zn"])
	var za := float(g["za"])
	var zb := float(g["zb"])
	var zq := float(g["zq"])
	for j in 6:
		zs.append(zn + float(g["ln"]) * (1.0 - cos(PI * 0.5 * float(j) / 5.0)))
	var nb := maxi(int(ceil((zb - za) / 0.3)), 6)
	for j in nb + 1:
		zs.append(lerpf(za, zb, float(j) / float(nb)))
	var montee := float(g["montee"])
	for j in 5:
		zs.append(za + montee * (1.0 - cos(PI * 0.5 * float(j + 1) / 5.0)))
	var nq := maxi(int(ceil((zq - zb) / 0.25)), 4)
	for j in range(1, nq + 1):
		zs.append(lerpf(zb, zq, float(j) / float(nq)))
	var z1 := float(g["z_descente"])
	var nd := maxi(int(ceil((zb - z1) / 0.25)), 1)
	for j in nd:
		zs.append(lerpf(z1, zb, float(j) / float(nd)))
	if String(g["forme"]) == "cabine":
		zs.append(OEIL.z - 0.95)
		zs.append(Z_ARRIERE_POSTE - 0.3)
	else:
		# la fin de la vitre (là où le dessus redescend sous fin_verre × la hauteur)
		var h := float(g["h"])
		var p := 2.0 if String(g["forme"]) == "goutte" else 1.6
		var k := (float(g["fin_verre"]) * h - PONT * 0.6) / (h - PONT * 0.6)
		zs.append(minf(z1 + pow(1.0 - k, 1.0 / p) * (zq - z1), zq - 0.15))
	zs.sort()
	var res := []
	for z in zs:
		if res.is_empty() or float(z) - float(res[-1]) > 0.04:
			res.append(z)
	return res


# =====================================================================
# LES PIÈCES FABRIQUÉES
# =====================================================================
## Les trois pièces du cockpit (repère du plan) : {"coque", "vitrage", "arceaux"} → pièce « panneau »
## (sommets, triangles, normales, épaisseur, matière), plus "volume_m3" (l'intérieur de la coque),
## "appuis" (4 points du dessous), "rayon_m" (pour la pression).
static func fabriquer(r: Dictionary) -> Dictionary:
	r = reglages_complets(r)
	var g := _gabarit(r)
	var plat := String(g["forme"]) == "facettes"
	var zs := _stations(g)
	var coupes := []
	var grilles := []
	for z in zs:
		var c := _coupe(g, float(z))
		coupes.append(c)
		var pts := _points(g, c)
		var l := []
		for q in pts:
			l.append(Vector3(q.x, q.y, float(z)))
		grilles.append(l)
	var m := (grilles[0] as Array).size()
	var mu := int(g["mu"])
	var ys := float(g["seuil"])
	# normales lisses de la grille (vers le dehors)
	var normales := []
	for i in grilles.size():
		var l2 := []
		for k in m:
			var p: Vector3 = grilles[i][k]
			var dk: Vector3 = grilles[i][(k + 1) % m] - grilles[i][(k - 1 + m) % m]
			var dz: Vector3 = grilles[mini(i + 1, grilles.size() - 1)][k] - grilles[maxi(i - 1, 0)][k]
			var n := dk.cross(dz)
			if n.dot(Vector3(p.x, p.y - ys, 0.0)) < 0.0:
				n = -n
			l2.append(n.normalized() if n.length() > 1e-9 else Vector3(p.x, p.y - ys, 0.0).normalized())
		normales.append(l2)
	var morceaux := {"coque": _Morceau.new(), "vitrage": _Morceau.new()}
	for i in grilles.size() - 1:
		var zm := (float(zs[i]) + float(zs[i + 1])) * 0.5
		var cm := _coupe(g, zm)
		for k in m:
			var k2 := (k + 1) % m
			var vitre := k < mu and bool(cm["verre"])
			if not vitre and k < mu and bool(cm.get("fenetre", false)):
				# fenêtres de côté de la cabine : la bande du milieu de chaque côté
				vitre = k in [1, 2, mu - 3, mu - 2]
			var mo: _Morceau = morceaux["vitrage" if vitre else "coque"]
			var a: Vector3 = grilles[i][k]
			var b: Vector3 = grilles[i][k2]
			var c2: Vector3 = grilles[i + 1][k2]
			var d: Vector3 = grilles[i + 1][k]
			if plat:
				var nf := (b - a).cross(d - a)
				if nf.length() < 1e-9:
					nf = (c2 - b).cross(d - b)
				if nf.dot(Vector3(a.x + c2.x, a.y + c2.y - 2.0 * ys, 0.0)) < 0.0:
					nf = -nf
				nf = nf.normalized()
				mo.quad([a, b, c2, d], [nf, nf, nf, nf], [])
			else:
				mo.quad([a, b, c2, d], [normales[i][k], normales[i][k2], normales[i + 1][k2], normales[i + 1][k]],
					["%d_%d" % [i, k], "%d_%d" % [i, k2], "%d_%d" % [i + 1, k2], "%d_%d" % [i + 1, k]])
	# les deux bouts fermés (métal)
	for bout in [[0, Vector3.FORWARD], [grilles.size() - 1, Vector3.BACK]]:
		var l3: Array = grilles[bout[0]]
		var centre := Vector3.ZERO
		for p in l3:
			centre += p
		centre /= float(l3.size())
		for k in m:
			(morceaux["coque"] as _Morceau).tri([centre, l3[k], l3[(k + 1) % m]], bout[1])
	# les arceaux : rebords de la verrière, pare-brise, arrière, et les arceaux demandés
	var arc := _Morceau.new()
	var debut := -1
	var fin := -1
	for i in grilles.size():
		if bool(_coupe(g, float(zs[i]) + 0.001)["verre"]) or (i > 0 and bool(_coupe(g, float(zs[i]) - 0.001)["verre"])):
			if debut < 0:
				debut = i
			fin = i
	if debut >= 0 and fin > debut:
		for k in [0, mu]:
			var ligne := []
			var nl := []
			for i in range(debut, fin + 1):
				ligne.append(grilles[i][k])
				nl.append(normales[i][k])
			arc.ruban(ligne, nl)
		var arcs := [debut, fin]
		var n_arc := int(r["arceaux"])
		for j in n_arc:
			var zc := lerpf(float(zs[debut]), float(zs[fin]), float(j + 1) / float(n_arc + 1))
			var meilleur := debut
			for i in range(debut, fin + 1):
				if absf(float(zs[i]) - zc) < absf(float(zs[meilleur]) - zc):
					meilleur = i
			if not arcs.has(meilleur):
				arcs.append(meilleur)
		for i in arcs:
			var ligne2 := []
			var nl2 := []
			for k in mu + 1:
				ligne2.append(grilles[i][k])
				nl2.append(normales[i][k])
			arc.ruban(ligne2, nl2)
	# volume enfermé (somme des tétraèdres, triangles tournés vers le dehors)
	var vol := (morceaux["coque"] as _Morceau).volume() + (morceaux["vitrage"] as _Morceau).volume()
	var mat := String(r["matiere"])
	var w0 := float(g["w0"])
	var h := float(g["h"])
	var e_coque := float(EPAISSEUR_COQUE[mat]) * maxf(1.0, w0 / 1.2)
	var rayon_v := maxf(w0, h)
	var e_verre := snappedf(0.012 * maxf(1.0, rayon_v / 0.95), 0.001)
	var res := {"reglages": r, "volume_m3": absf(vol), "rayon_m": rayon_v, "rayon_coque_m": maxf(w0, float(g["hb"])),
		"coque": (morceaux["coque"] as _Morceau).piece("Cockpit_coque", mat, e_coque,
			"coque du cockpit (%s), fabriquée par l'atelier" % String(FORMES[String(r["forme"])]["nom"]).to_lower()),
		"vitrage": (morceaux["vitrage"] as _Morceau).piece("Cockpit_vitrage", "verre_aluminosilicate", e_verre,
			"verrière du cockpit, fabriquée par l'atelier"),
		"arceaux": arc.piece("Cockpit_arceaux", "aluminium", EPAISSEUR_ARCEAU, "arceaux de la verrière")}
	# appuis au sol : sous la coque, à l'avant et à l'arrière de la partie droite
	var x_appui := w0 * 0.75
	var y_appui := ys - float(g["hb"]) * pow(1.0 - pow(0.75, float(g["nl"])), 1.0 / float(g["nl"]))
	res["appuis"] = {"avant_gauche": [-x_appui, y_appui, float(g["za"]) + 0.3], "avant_droit": [x_appui, y_appui, float(g["za"]) + 0.3],
		"arriere_gauche": [-x_appui, y_appui, float(g["zb"]) - 0.2], "arriere_droit": [x_appui, y_appui, float(g["zb"]) - 0.2]}
	res["longueur_m"] = float(g["zq"]) - float(g["zn"])
	res["avant_z"] = float(g["zn"])
	res["arriere_z"] = float(g["zq"])
	return res


## Un morceau de coque en construction : points, triangles, normales.
class _Morceau:
	var sommets: Array = []
	var normales: Array = []
	var triangles: Array = []
	var _index := {}

	func _point(p: Vector3, n: Vector3, cle: String) -> int:
		if cle != "" and _index.has(cle):
			return int(_index[cle])
		sommets.append(p)
		normales.append(n)
		if cle != "":
			_index[cle] = sommets.size() - 1
		return sommets.size() - 1

	## Un quadrilatère (deux triangles) ; ses triangles tournent comme sa normale (vers le dehors).
	func quad(pts: Array, ns: Array, cles: Array) -> void:
		var ids := []
		for j in 4:
			ids.append(_point(pts[j], ns[j], String(cles[j]) if not cles.is_empty() else ""))
		for t in [[0, 1, 2], [0, 2, 3]]:
			var a: Vector3 = sommets[ids[t[0]]]
			var b: Vector3 = sommets[ids[t[1]]]
			var c: Vector3 = sommets[ids[t[2]]]
			if (b - a).cross(c - a).length() < 1e-10:
				continue
			var n: Vector3 = normales[ids[t[0]]] + normales[ids[t[1]]] + normales[ids[t[2]]]
			if (b - a).cross(c - a).dot(n) >= 0.0:
				triangles.append_array([ids[t[0]], ids[t[1]], ids[t[2]]])
			else:
				triangles.append_array([ids[t[0]], ids[t[2]], ids[t[1]]])

	func tri(pts: Array, n: Vector3) -> void:
		var a: Vector3 = pts[0]
		var b: Vector3 = pts[1]
		var c: Vector3 = pts[2]
		if (b - a).cross(c - a).length() < 1e-10:
			return
		var i0 := _point(a, n, "")
		var i1 := _point(b, n, "")
		var i2 := _point(c, n, "")
		if (b - a).cross(c - a).dot(n) >= 0.0:
			triangles.append_array([i0, i1, i2])
		else:
			triangles.append_array([i0, i2, i1])

	## Un ruban posé sur la coque le long d'une ligne (arceau) : 2 rangées de points, un peu au-dessus.
	func ruban(ligne: Array, ns: Array) -> void:
		var n := ligne.size()
		if n < 2:
			return
		var demi := 0.025   # (LARGEUR_ARCEAU / 2)
		for j in n - 1:
			var p0: Vector3 = ligne[j]
			var p1: Vector3 = ligne[j + 1]
			var n0: Vector3 = ns[j]
			var n1: Vector3 = ns[j + 1]
			var t := (p1 - p0).normalized()
			var s0 := n0.cross(t).normalized() * demi
			var s1 := n1.cross(t).normalized() * demi
			var o0 := p0 + n0 * 0.015
			var o1 := p1 + n1 * 0.015
			quad([o0 - s0, o0 + s0, o1 + s1, o1 - s1], [n0, n0, n1, n1], [])

	func volume() -> float:
		var v := 0.0
		for k in range(0, triangles.size(), 3):
			var a: Vector3 = sommets[triangles[k]]
			var b: Vector3 = sommets[triangles[k + 1]]
			var c: Vector3 = sommets[triangles[k + 2]]
			v += a.dot(b.cross(c)) / 6.0
		return v

	func surface() -> float:
		var s := 0.0
		for k in range(0, triangles.size(), 3):
			var a: Vector3 = sommets[triangles[k]]
			s += 0.5 * (sommets[triangles[k + 1]] - a).cross(sommets[triangles[k + 2]] - a).length()
		return s

	func piece(id: String, matiere: String, e: float, note: String) -> Dictionary:
		var s := []
		for p in sommets:
			s.append([snappedf(p.x, 0.0001), snappedf(p.y, 0.0001), snappedf(p.z, 0.0001)])
		var nn := []
		for q in normales:
			nn.append([snappedf(q.x, 0.001), snappedf(q.y, 0.001), snappedf(q.z, 0.001)])
		return {"id": id, "type": "panneau", "matiere": matiere, "epaisseur_m": e, "sommets": s, "triangles": triangles.duplicate(),
			"normales": nn, "module": "cockpit", "note": note, "surface_m2": snappedf(surface(), 0.001)}


# =====================================================================
# DANS LE PLAN
# =====================================================================
## Met ce cockpit dans le plan (r = null : le cockpit d'origine revient). Les pièces de l'ancienne verrière
## sont gardées dans donnees["cockpit"]["avant"] pour pouvoir revenir.
static func appliquer(donnees: Dictionary, r) -> void:
	var avant: Dictionary = {}
	if donnees.get("cockpit", null) is Dictionary:
		avant = (donnees["cockpit"] as Dictionary).get("avant", {})
	var pieces: Array = donnees.get("pieces", [])
	if avant.is_empty():
		# première fois : on garde ce que le cockpit d'origine avait
		var gardees := []
		var appuis := {}
		for e in pieces:
			if not e is Dictionary:
				continue
			var id := String(e.get("id", ""))
			if IDS_REMPLACES.has(id):
				gardees.append((e as Dictionary).duplicate(true))
			elif id.begins_with("Cockpit_appui_"):
				appuis[id] = (e["point"] as Array).duplicate() if e.get("point", null) is Array else e.get("point")
		avant = {"pieces": gardees, "appuis": appuis}
		var vie = donnees.get("vie", null)
		if vie is Dictionary and (vie as Dictionary).has("cabine"):
			avant["cabine"] = (vie["cabine"] as Dictionary).duplicate(true)
	# on enlève l'ancienne verrière (ou le cockpit fabriqué d'avant)
	var reste := []
	for e in pieces:
		if e is Dictionary and (IDS_REMPLACES.has(String(e.get("id", ""))) or IDS.has(String(e.get("id", "")))):
			continue
		reste.append(e)
	donnees["pieces"] = reste
	var vie2 = donnees.get("vie", null)
	if r == null:
		# retour au cockpit d'origine
		for e in avant.get("pieces", []):
			reste.append((e as Dictionary).duplicate(true))
		var appuis2: Dictionary = avant.get("appuis", {})
		for e in reste:
			if e is Dictionary and appuis2.has(String(e.get("id", ""))):
				e["point"] = appuis2[String(e["id"])]
		if vie2 is Dictionary and avant.has("cabine"):
			vie2["cabine"] = (avant["cabine"] as Dictionary).duplicate(true)
		donnees.erase("cockpit")
		return
	var f := fabriquer(r)
	for k in ["coque", "vitrage", "arceaux"]:
		var p: Dictionary = f[k]
		p.erase("surface_m2")
		reste.append(p)
	for e in reste:
		if e is Dictionary and String(e.get("id", "")).begins_with("Cockpit_appui_"):
			var cote := String(e["id"]).trim_prefix("Cockpit_appui_")
			if (f["appuis"] as Dictionary).has(cote):
				e["point"] = f["appuis"][cote]
	if vie2 is Dictionary and (vie2 as Dictionary).has("cabine"):
		var cab: Dictionary = vie2["cabine"]
		cab["volume_m3"] = snappedf(maxf(float(f["volume_m3"]) - EQUIPEMENT_M3, 1.0), 0.01)
		var s_v := float((f["vitrage"] as Dictionary).get("surface_m2", 0.0))
		var s_c := float((f["coque"] as Dictionary).get("surface_m2", 0.0))
		cab["parois"] = [
			{"piece": "Cockpit_vitrage", "nom": "verrière", "rayon_m": snappedf(float(f["rayon_m"]), 0.001), "normale": [0.0, 1.0, 0.0],
				"surface_m2": s_v, "centre": _centre(f["vitrage"])},
			{"piece": "Cockpit_coque", "nom": "coque du cockpit", "rayon_m": snappedf(float(f["rayon_coque_m"]), 0.001), "normale": [0.0, 0.0, 0.0],
				"surface_m2": s_c, "centre": _centre(f["coque"])}]
	var rr: Dictionary = (f["reglages"] as Dictionary).duplicate()
	rr["avant"] = avant
	donnees["cockpit"] = rr


static func _centre(p: Dictionary) -> Array:
	var c := Vector3.ZERO
	var s: Array = p["sommets"]
	for q in s:
		c += Vector3(float(q[0]), float(q[1]), float(q[2]))
	c /= float(maxi(s.size(), 1))
	return [snappedf(c.x, 0.001), snappedf(c.y, 0.001), snappedf(c.z, 0.001)]


## Les réglages du cockpit fabriqué du plan ({} : cockpit d'origine).
static func reglages_du_plan(donnees: Dictionary) -> Dictionary:
	var c = donnees.get("cockpit", null)
	if not c is Dictionary:
		return {}
	var r := (c as Dictionary).duplicate()
	r.erase("avant")
	return r


## Cache l'ancienne verrière et son cadre dans le modèle du poste (cockpit.glb) quand le plan a un cockpit
## fabriqué ; les remet sinon.
static func adapter_modele(cockpit: Node, donnees: Dictionary) -> void:
	if cockpit == null:
		return
	var fabrique := donnees.get("cockpit", null) is Dictionary
	for nom in MAILLAGES_CACHES:
		var mi := cockpit.find_child(nom, true, false) as MeshInstance3D
		if mi == null:
			continue
		if fabrique and mi.mesh != null:
			mi.set_meta("maillage_origine", mi.mesh)
			mi.mesh = null
		elif not fabrique and mi.mesh == null and mi.has_meta("maillage_origine"):
			mi.mesh = mi.get_meta("maillage_origine")


## Résumé chiffré (pour l'atelier) : masse de chaque pièce, air, vitres.
static func resume(r: Dictionary) -> Dictionary:
	var f := fabriquer(r)
	var res := {"longueur_m": f["longueur_m"], "volume_air_m3": maxf(float(f["volume_m3"]) - EQUIPEMENT_M3, 1.0), "masse_kg": 0.0,
		"vitre_m2": float((f["vitrage"] as Dictionary)["surface_m2"]), "hauteur": float((f["reglages"] as Dictionary)["hauteur"])}
	for k in ["coque", "vitrage", "arceaux"]:
		var p: Dictionary = f[k]
		var mp := Catalogue.masse_panneau(Catalogue.MATIERES[p["matiere"]]["densite"], p["sommets"], float(p["epaisseur_m"]), p["triangles"])
		res["masse_" + k] = float(mp.get("masse", 0.0))
		res["masse_kg"] = float(res["masse_kg"]) + float(mp.get("masse", 0.0))
	return res
