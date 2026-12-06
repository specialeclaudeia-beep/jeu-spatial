extends RefCounted
## LES ASTÉROÏDES ET LES CEINTURES (fil « Ajouter astéroïdes, ceintures et anneaux », 06/12/2026).
## Étude : https://claude.ai/artifact/5Wj1jhKr5Y3kpMF2zRCvYh (plan A-B-C, choix de Gwenaël : ceintures vides
## comme en vrai, champ dense seulement dans les anneaux, qui viendront à l'étape C).
##
## Comme pour les planètes, la graine ne choisit que les ingrédients ; le reste se DÉDUIT des lois :
##  - Une ceinture ne reste que là où une géante a empêché les cailloux de faire une planète : entre la
##    résonance 4:1 et la résonance 2:1 de la première géante (chez nous : 2,06 à 3,28 UA, Jupiter à 5,2 UA),
##    et hors de la zone que vident les planètes rocheuses voisines.
##  - Les TROUS DE KIRKWOOD se calculent : là où un caillou ferait 3 tours (ou 5, ou 7) pendant que la géante
##    en fait 1 (ou 2, ou 3), elle tire toujours au même endroit et le chasse. a = a_géante × (q/p)^(2/3).
##  - Les HILDA s'accumulent à la résonance 3:2 (elle protège au lieu de chasser) ; les TROYENS suivent chaque
##    géante sur son orbite, 60° devant (L4) et 60° derrière (L5).
##  - La CEINTURE DE KUIPER est au-delà de la dernière géante, entre ses résonances 3:2 et 2:1 (Neptune :
##    30 UA → 39 à 48 UA). Elle est glacée.
##  - Les tailles suivent la loi des collisions : N(> D) ∝ D^-1,85 (ceinture principale, Bottke 2005) ; il y a
##    environ 200 cailloux de plus de 100 km et un million de plus de 1 km pour 5·10⁻⁴ Terre de masse.
##  - La matière : type C (carbone, sombre, 3 à 9 % de la lumière renvoyée) surtout dehors, type S (pierre,
##    15 à 30 %) surtout dedans, type M (métal, rare et lourd). Sous 10 km : des tas de gravats (vides dedans,
##    densité plus faible) qui ne peuvent pas tourner en moins de 2,2 h sans se défaire.
##  - Au-dessus de quelques centaines de km, la gravité les rend ronds (Cérès, 940 km) ; sinon, patates.
##
## Chaque gros astéroïde est une fiche qui a les mêmes clés qu'une planète (planetes.gd) : orbite de Kepler,
## gravité, sol, pas d'air. On peut donc y aller, en faire le tour et s'y poser comme sur une planète (sa
## pesanteur est minuscule : quelques cm/s suffisent pour repartir dans l'espace).
##
## Les petits cailloux ne sont fabriqués qu'autour du vaisseau, par cases, avec une graine (comme les étoiles
## de la galaxie) : voisins(). Ils tournent autour de l'étoile à la vitesse de leur orbite. Une vraie ceinture
## est presque vide : le plus proche est en général à des dizaines de milliers de km.

const Planetes = preload("res://scripts/galaxie/planetes.gd")
const Galaxie = preload("res://scripts/galaxie/galaxie.gd")
const Anneaux = preload("res://scripts/galaxie/anneaux.gd")

const UA := 1.495978707e11
const G_SI := 6.6743e-11
const M_TERRE := 5.9722e24
const R_TERRE := 6.371e6
const M_SOLEIL_EN_TERRES := 332946.0

const ASTEROIDE := "astéroïde"
const PLANETE_NAINE := "planète naine"
const TROYEN := "astéroïde troyen"
const HILDA := "astéroïde Hilda"
const KUIPER := "objet de Kuiper"

## Masse typique d'une ceinture principale (Terres) : la nôtre fait 3 % de la Lune (DeMeo et Carry 2013).
const MASSE_CEINTURE := 4.0e-4
const MASSE_KUIPER := 0.02
## Pente des tailles : N(> D) = N100 × (D / 100 km)^-PENTE.
const PENTE := 1.85
## 200 cailloux de plus de 100 km pour MASSE_CEINTURE.
const N100 := 200.0
## Plus petite taille comptée dans le champ autour du vaisseau (m).
const D_CHAMP := 10.0
## Limite de rotation des tas de gravats (s).
const ROTATION_MIN := 2.2 * 3600.0

## Résonances qui vident la ceinture : [tours du caillou, tours de la géante, largeur relative].
const RESONANCES := [[3, 1, 1.0], [5, 2, 0.6], [7, 3, 0.4]]


# =====================================================================
# LE SYSTÈME : CEINTURES ET GROS ASTÉROÏDES
# =====================================================================
## Les ceintures et les gros astéroïdes de l'étoile e, dont les planètes sont `planetes` (planetes.systeme).
## {"ceintures": [...], "asteroides": [...]}. Toujours les mêmes pour la même graine.
static func du_systeme(e: Dictionary, planetes: Array, graine: int) -> Dictionary:
	var res := {"ceintures": [], "asteroides": []}
	if planetes.is_empty():
		return res
	# étape C : les anneaux des géantes (anneaux.gd), rangés dans la fiche de chaque planète
	for p in planetes:
		Anneaux.de_planete(p, graine)
	var r := RandomNumberGenerator.new()
	r.seed = Galaxie._melange([graine, String(e.get("id", e.get("nom", "?"))).hash(), 0x41535445])
	var m_etoile := float(e.get("masse", 1.0))
	var plan: Vector3 = planetes[0]["plan_systeme"]
	var geantes := []
	for k in planetes.size():
		var p: Dictionary = planetes[k]
		if not bool(p["sol"]) and float(p["masse"]) >= 10.0 and float(p["a"]) > 0.5:
			geantes.append(k)
	if geantes.is_empty():
		return res   # pas de géante : les cailloux ont fini en planètes (ou ont été dispersés)
	var nom_et := String(e.get("nom", "?"))
	# --- la ceinture principale : en dedans de la première géante assez lourde
	var kg := -1
	for k in geantes:
		if float(planetes[k]["masse"]) >= 30.0:
			kg = k
			break
	if kg >= 0:
		var g: Dictionary = planetes[kg]
		var ag := float(g["a"])
		var mu := float(g["masse"]) / (m_etoile * M_SOLEIL_EN_TERRES)
		var a_min := ag * pow(0.25, 2.0 / 3.0)       # 4:1
		var a_max := ag * pow(0.5, 2.0 / 3.0)        # 2:1
		for k in kg:
			var p: Dictionary = planetes[k]
			var ap := float(p["a"])
			var h := pow(float(p["masse"]) / (3.0 * m_etoile * M_SOLEIL_EN_TERRES), 1.0 / 3.0)
			var dehors := ap * (1.0 + 8.0 * h) * (1.0 + float(p["excentricite"]))
			if dehors > a_min:
				a_min = dehors   # une planète rocheuse vide sa zone (Mars : la ceinture commence après elle)
		if a_max - a_min > 0.08 * ag:
			var masse := MASSE_CEINTURE * pow(10.0, r.randfn(0.0, 0.5))
			var trous := []
			for res_pq in RESONANCES:
				var a_t := ag * pow(float(res_pq[1]) / float(res_pq[0]), 2.0 / 3.0)
				if a_t > a_min and a_t < a_max:
					trous.append({"a": a_t, "largeur": ag * 0.006 * sqrt(mu / 9.55e-4) * float(res_pq[2]),
						"resonance": "%d:%d" % [res_pq[0], res_pq[1]]})
			var c := _ceinture("ceinture principale", "principale", a_min, a_max, masse, deg_to_rad(8.0), plan, kg, trous)
			res["ceintures"].append(c)
			_gros(r, res["asteroides"], c, e, g, nom_et, 4, 2)
			# les Hilda : à la résonance 3:2, en triangle avec la géante
			var a_h := ag * pow(2.0 / 3.0, 2.0 / 3.0)
			var hil := _ceinture("Hilda (résonance 3:2)", "hilda", a_h * 0.97, a_h * 1.03, masse * 0.01, deg_to_rad(8.0), plan, kg, [])
			res["ceintures"].append(hil)
	# --- les troyens de chaque géante
	for k in geantes:
		var g: Dictionary = planetes[k]
		var ag := float(g["a"])
		var m_tr := 1.5e-5 * float(g["masse"]) / 317.83 * pow(10.0, r.randfn(0.0, 0.4))
		for point in ["L4", "L5"]:
			var c := _ceinture("troyens %s de %s" % [point, g["nom"]], point, ag * 0.93, ag * 1.07, m_tr, deg_to_rad(12.0), plan, k, [])
			c["decalage"] = PI / 3.0 if point == "L4" else -PI / 3.0
			res["ceintures"].append(c)
			_gros(r, res["asteroides"], c, e, g, nom_et, 1, 0)
	# --- la ceinture de Kuiper : au-delà de la dernière géante
	var ko: int = geantes[geantes.size() - 1]
	var go: Dictionary = planetes[ko]
	var ao := float(go["a"])
	var k_min := ao * pow(1.5, 2.0 / 3.0)              # 3:2
	var k_max := ao * pow(2.0, 2.0 / 3.0) * 1.03       # 2:1 et un peu au-delà
	var dernier := float(planetes[planetes.size() - 1]["a"])
	if dernier < k_min:
		# glacée seulement si elle est assez froide (sous ~150 K, la glace d'eau ne s'évapore plus)
		var froide := Planetes.temperature_equilibre(float(e.get("temperature", 5772.0)), float(e.get("rayon", 1.0)), k_min, 0.1) < 150.0
		var kui := _ceinture("ceinture de Kuiper" if froide else "ceinture extérieure", "kuiper" if froide else "exterieure",
			k_min, k_max, MASSE_KUIPER * pow(10.0, r.randfn(0.0, 0.5)) * (1.0 if froide else 0.1), deg_to_rad(10.0), plan, ko, [])
		res["ceintures"].append(kui)
		_gros(r, res["asteroides"], kui, e, go, nom_et, 3, 1)
	return res


static func _ceinture(nom: String, genre: String, a_min: float, a_max: float, masse: float, incl: float, plan: Vector3,
		geante: int, trous: Array) -> Dictionary:
	# nombre de cailloux de plus de 100 km, proportionnel à la masse ; volume du « beignet »
	var n100 := N100 * masse / MASSE_CEINTURE
	var a_mid := 0.5 * (a_min + a_max) * UA
	var volume := TAU * a_mid * (a_max - a_min) * UA * 2.0 * a_mid * sin(incl)
	if genre == "L4" or genre == "L5":
		volume /= 6.0   # un nuage sur un sixième de l'orbite
	return {"nom": nom, "genre": genre, "a_min": a_min, "a_max": a_max, "masse": masse, "inclinaison": incl,
		"plan": plan, "geante": geante, "trous": trous, "n100": n100, "volume": volume,
		"n_1km": n100 * pow(100.0, PENTE), "decalage": 0.0}


## Nombre de cailloux de plus de d (m) dans la ceinture c.
static func nombre_plus_grands(c: Dictionary, d: float) -> float:
	return float(c["n100"]) * pow(maxf(d, 1.0) / 100000.0, -PENTE)


## Distance moyenne (m) entre deux cailloux de plus de d (m) au cœur de la ceinture c.
static func espacement(c: Dictionary, d: float) -> float:
	return pow(float(c["volume"]) / maxf(nombre_plus_grands(c, d), 1e-30), 1.0 / 3.0)


## Les gros astéroïdes d'une ceinture : les n_gros plus grands, et n_petits « représentants » de quelques km.
static func _gros(r: RandomNumberGenerator, liste: Array, c: Dictionary, e: Dictionary, g: Dictionary, nom_et: String,
		n_gros: int, n_petits: int) -> void:
	var genre := String(c["genre"])
	var glace := genre == "kuiper"
	var rho_moy := 1900.0 if glace else 2600.0
	# le plus gros : environ un tiers de la masse de la ceinture (Cérès : 30 %), un peu moins dans les nuages
	# (Kuiper : Pluton fait environ 10 % de la masse, et aucun n'y dépasse ~2 500 km)
	var part := r.randf_range(0.2, 0.4)
	if genre == "L4" or genre == "L5" or glace:
		part = r.randf_range(0.05, 0.15)
	var m1 := float(c["masse"]) * part * M_TERRE
	var d1 := minf(2.0 * pow(3.0 * m1 / (4.0 * PI * rho_moy), 1.0 / 3.0), 2.5e6)
	var rangs := []
	for k in n_gros:
		rangs.append(k + 1)
	# les représentants : un caillou de quelques km et un de quelques centaines de m (rangs ~ 10⁵ et 10⁷)
	var petits := [pow(10.0, r.randf_range(4.5, 5.5)), pow(10.0, r.randf_range(6.5, 7.5))]
	for k in n_petits:
		rangs.append(petits[k])
	var n0 := liste.size()
	for k in rangs.size():
		var rang: float = rangs[k]
		var d := d1 * pow(rang, -0.6) if rang < 10.0 else 100000.0 * pow(rang / float(c["n100"]), -1.0 / PENTE)
		var a := _fiche(r, c, e, g, d, glace)
		var i := liste.size() - n0
		var prefixe: String = {"principale": "A", "hilda": "H", "L4": "T4-", "L5": "T5-", "kuiper": "K", "exterieure": "E"}[genre]
		a["nom"] = "%s %s%d" % [nom_et, prefixe, i + 1] if genre != "L4" and genre != "L5" \
			else "%s %s%s" % [nom_et, prefixe, String(g["nom"]).get_slice(" ", String(g["nom"]).get_slice_count(" ") - 1)]
		liste.append(a)


## La fiche d'un astéroïde de diamètre d (m) dans la ceinture c.
static func _fiche(r: RandomNumberGenerator, c: Dictionary, e: Dictionary, g: Dictionary, d: float, glace: bool) -> Dictionary:
	var genre := String(c["genre"])
	var a_min: float = c["a_min"]
	var a_max: float = c["a_max"]
	# la distance : au hasard dans la ceinture, mais pas dans un trou de Kirkwood
	var a := r.randf_range(a_min, a_max)
	for _essai in 20:
		var dans_trou := false
		for t in c["trous"]:
			if absf(a - float(t["a"])) < 2.0 * float(t["largeur"]):
				dans_trou = true
		if not dans_trou:
			break
		a = r.randf_range(a_min, a_max)
	var troyen := genre == "L4" or genre == "L5"
	if troyen:
		a = float(g["a"]) * (1.0 + r.randfn(0.0, 0.01))
	# la matière
	var classe := "glace"
	var f := 0.0
	if not glace:
		f = clampf((a - a_min) / maxf(a_max - a_min, 1e-9), 0.0, 1.0)
		var p_s := 0.7 - 0.55 * f
		if troyen or genre == "hilda":
			p_s = 0.05   # troyens et Hilda : sombres (types D et P, proches des C)
		var x := r.randf()
		classe = "M" if x < 0.05 else ("S" if x < 0.05 + p_s else "C")
	var rho := 0.0
	var albedo := 0.0
	match classe:
		"S":
			rho = r.randf_range(2700.0, 3500.0)
			albedo = r.randf_range(0.15, 0.30)
		"M":
			rho = r.randf_range(4500.0, 5500.0)
			albedo = r.randf_range(0.10, 0.20)
		"C":
			rho = r.randf_range(1400.0, 2300.0)
			albedo = r.randf_range(0.03, 0.09)
		_:
			rho = r.randf_range(1000.0, 2000.0)
			albedo = r.randf_range(0.08, 0.5)
	var gravats := d < 10000.0
	if gravats:
		rho *= r.randf_range(0.5, 0.75)   # tas de gravats : 25 à 50 % de vide dedans (Bennu : 1 190 kg/m³)
	var rayon := 0.5 * d
	var masse := 4.0 / 3.0 * PI * pow(rayon, 3.0) * rho
	var gm := G_SI * masse
	# la forme : ronde si la gravité l'emporte sur la solidité (glace : dès ~400 km, roche : ~800 km)
	var ronde := d > (400000.0 if glace else (600000.0 if classe == "C" else 800000.0))
	# la grande forme (dessinée et touchée par le vaisseau : ArbreLumiere.regler_forme) : patate allongée,
	# toupie (petits corps qui tournent vite : Ryugu, Bennu) ou double (deux corps collés : Itokawa, Arrokoth)
	var genre_forme := 1
	var xf := r.randf()
	if not ronde:
		if gravats:
			genre_forme = 2 if xf < 0.35 else (3 if xf < 0.55 else 1)
		elif xf < 0.12:
			genre_forme = 3
	var b_a := r.randf_range(0.55, 0.9) if not ronde else r.randf_range(0.97, 1.0)
	var c_b := r.randf_range(0.65, 0.95) if not ronde else r.randf_range(0.96, 1.0)
	if genre_forme == 2:
		b_a = r.randf_range(0.92, 1.0)
		c_b = r.randf_range(0.92, 1.0)
	elif genre_forme == 3:
		b_a = r.randf_range(0.85, 1.0)
		c_b = r.randf_range(0.85, 1.0)
	var ka := pow(1.0 / (b_a * b_a * c_b), 1.0 / 3.0)   # même volume qu'une boule
	var axes := Vector3(ka, ka * b_a * c_b, ka * b_a)     # Y (axe de rotation) = le plus court
	var bosses_forme := 0.02 if ronde else (r.randf_range(0.03, 0.05) if genre_forme != 1 else r.randf_range(0.06, 0.12))
	var noms_formes := ["", "patate", "toupie (bourrelet à l'équateur)", "double (deux corps collés)"]
	var forme := "ronde (planète naine)" if ronde else ("tas de gravats, " if gravats else "") + String(noms_formes[genre_forme])
	if not ronde and genre_forme == 1:
		forme += " (%s fois plus long que large)" % Planetes._court(1.0 / b_a)
	# les petits détails (rochers, cailloux) : bien moins forts qu'une montagne de planète
	var bosses := r.randf_range(1.0, 2.0) if ronde else (r.randf_range(2.0, 3.0) if gravats else r.randf_range(1.5, 2.5))
	# la rotation
	var jour := 0.0
	if gravats:
		jour = maxf(ROTATION_MIN * r.randf_range(1.0, 1.15), pow(10.0, r.randfn(0.8, 0.35)) * 3600.0)
	else:
		jour = pow(10.0, r.randfn(0.95, 0.2)) * 3600.0
	var t_etoile := float(e.get("temperature", 5772.0))
	var r_etoile := float(e.get("rayon", 1.0))
	var t_eq := Planetes.temperature_equilibre(t_etoile, r_etoile, a, albedo)
	var type := TROYEN if troyen else (HILDA if genre == "hilda" else (KUIPER if glace else ASTEROIDE))
	if ronde:
		type = PLANETE_NAINE
	var m_e := masse / M_TERRE
	var p := {"type": type, "genre_corps": "asteroide", "ceinture": c["nom"], "classe": classe, "forme": forme,
		"diametre": d, "densite": rho, "gravats": gravats, "facteur_relief": bosses,
		"forme_cpp": PackedFloat64Array([genre_forme, axes.x, axes.y, axes.z, bosses_forme, r.randf_range(0.5, 0.9), r.randi() % 100000]),
		"a": a, "masse": m_e, "rayon": rayon / R_TERRE, "albedo": albedo, "eau": 0.3 if glace or classe == "C" else 0.0,
		"sol": true, "pression": 0.0, "air": "", "masse_molaire": 0.0, "eau_liquide": false, "marge_air": -9.0,
		"temperature_equilibre": t_eq, "temperature": t_eq, "lunes": [], "petites_lunes": 0, "meme_face": false,
		"jour": jour, "inclinaison_axe": r.randf_range(0.0, 180.0),
		"gravite": gm / (rayon * rayon), "v_liberation": sqrt(2.0 * gm / rayon) / 1000.0,
		"couleurs": couleurs(classe, r)}
	# l'orbite (vraie ellipse de Kepler, plus penchée et plus allongée que celle des planètes)
	var plan: Vector3 = c["plan"]
	var ecc := clampf(absf(r.randfn(0.0, 0.12)), 0.0, 0.35)
	var incl := absf(r.randfn(0.0, float(c["inclinaison"])))
	if troyen:
		ecc = float(g["excentricite"]) + absf(r.randfn(0.0, 0.03))
	_orbite(r, p, plan, ecc, incl, float(e.get("masse", 1.0)))
	if troyen:
		# L4 / L5 : le triangle étoile-géante-troyen reste équilatéral, même sur une ellipse. Le troyen a donc
		# l'orbite de la géante tournée de 60° (devant ou derrière), au même moment de son tour ; à quelques
		# degrés près (il oscille autour du point de Lagrange : la libration).
		var n_g: Vector3 = g["normale"]
		var ang := float(c["decalage"]) + r.randfn(0.0, deg_to_rad(6.0))
		p["axe_x"] = (g["axe_x"] as Vector3).rotated(n_g, ang)
		p["axe_y"] = (g["axe_y"] as Vector3).rotated(n_g, ang)
		p["normale"] = n_g
		p["excentricite"] = g["excentricite"]
		p["a"] = g["a"]
		p["anomalie_0"] = g["anomalie_0"]
	p["periode"] = TAU * sqrt(pow(float(p["a"]) * UA, 3.0) / float(p["gm_etoile"]))
	p["rayon_hill"] = float(p["a"]) * UA * pow(m_e / (3.0 * float(e.get("masse", 1.0)) * M_SOLEIL_EN_TERRES), 1.0 / 3.0)
	return p


## Couleurs du sol pour le dessin (ArbreLumiere.regler_aspect) : hauts puis bas (couleur), puis leur clarté.
static func couleurs(classe: String, r: RandomNumberGenerator) -> PackedFloat64Array:
	var v := r.randf_range(0.9, 1.1)
	match classe:
		"S":
			return PackedFloat64Array([1.0, 0.86, 0.7, 0.92, 0.8, 0.68, 0.24 * v, 0.17 * v])
		"M":
			return PackedFloat64Array([0.9, 0.9, 0.92, 0.85, 0.86, 0.9, 0.17 * v, 0.12 * v])
		"C":
			return PackedFloat64Array([0.92, 0.9, 0.88, 0.88, 0.88, 0.88, 0.07 * v, 0.045 * v])
		_:
			# objets de Kuiper : glace salie, rougie par les rayons (Arrokoth)
			return PackedFloat64Array([1.0, 0.78, 0.62, 0.95, 0.86, 0.8, 0.3 * v, 0.12 * v])


static func _orbite(r: RandomNumberGenerator, p: Dictionary, plan: Vector3, ecc: float, incl: float, m_etoile: float) -> void:
	var aide := Vector3.UP if absf(plan.y) < 0.9 else Vector3.RIGHT
	var x := aide.cross(plan).normalized()
	var y := plan.cross(x)
	var noeud := r.randf() * TAU
	var axe_noeud := x * cos(noeud) + y * sin(noeud)
	var n := plan.rotated(axe_noeud, incl).normalized()
	var px := (axe_noeud - n * axe_noeud.dot(n)).normalized()
	var peri := r.randf() * TAU
	var ux := px * cos(peri) + n.cross(px) * sin(peri)
	p["axe_x"] = ux
	p["axe_y"] = n.cross(ux)
	p["normale"] = n
	p["excentricite"] = ecc
	p["anomalie_0"] = r.randf() * TAU
	p["gm_etoile"] = Planetes.GM_SOLEIL * maxf(m_etoile, 0.05)
	p["plan_systeme"] = plan


static func est_asteroide(p: Dictionary) -> bool:
	return String(p.get("genre_corps", "")) == "asteroide"


# =====================================================================
# FICHES (carte du système)
# =====================================================================
static func fiche(p: Dictionary) -> String:
	var l := []
	l.append("%s, %s" % [p["type"], p["ceinture"]])
	var d: float = p["diametre"]
	l.append("taille : %s" % (("%s km" % Planetes._milliers(d / 1000.0)) if d >= 10000.0 else ("%s m" % Planetes._milliers(d))))
	l.append("forme : %s" % p["forme"])
	l.append("matière : %s" % {"C": "type C (carbone, très sombre)", "S": "type S (pierre)", "M": "type M (métal)",
		"glace": "glace et roche"}[String(p["classe"])])
	l.append("densité : %s kg/m³%s" % [Planetes._milliers(float(p["densite"])), " (plein de vides)" if bool(p["gravats"]) else ""])
	l.append("lumière renvoyée : %d %%" % int(round(100.0 * float(p["albedo"]))))
	l.append("pesanteur : %s" % pesanteur_texte(float(p["gravite"])))
	l.append("vitesse de libération : %s" % vitesse_texte(float(p["v_liberation"]) * 1000.0))
	l.append("un tour sur lui-même : %s" % Planetes.duree(float(p["jour"])))
	l.append("distance à l'étoile : %s UA (excentricité %s, penché de %d°)" % [Planetes._court(float(p["a"])),
		Planetes._court(float(p["excentricite"])), int(round(rad_to_deg((p["normale"] as Vector3).angle_to(p["plan_systeme"]))))])
	l.append("un tour de l'étoile : %s" % Planetes.duree(float(p["periode"])))
	l.append("température : %d °C" % int(round(float(p["temperature"]) - 273.15)))
	return "\n".join(l)


static func pesanteur_texte(g: float) -> String:
	if g >= 0.1:
		return "%s m/s² (%s g)" % [Planetes._court(g), Planetes._court(g / 9.80665)]
	if g >= 0.001:
		return "%s cm/s² (%s fois moins que sur Terre)" % [Planetes._court(g * 100.0), Planetes._milliers(9.80665 / g)]
	return "%s mm/s² (%s fois moins que sur Terre)" % [Planetes._court(g * 1000.0), Planetes._milliers(9.80665 / g)]


static func vitesse_texte(v: float) -> String:
	if v >= 1000.0:
		return "%s km/s" % Planetes._court(v / 1000.0)
	if v >= 1.0:
		return "%s m/s" % Planetes._court(v)
	return "%s cm/s" % Planetes._court(v * 100.0)


static func fiche_ceinture(c: Dictionary) -> String:
	var l := []
	l.append("de %s à %s UA de l'étoile" % [Planetes._court(float(c["a_min"])), Planetes._court(float(c["a_max"]))])
	l.append("masse totale : %s Terre (%s fois la Lune)" % [_sci(float(c["masse"])), _sci(float(c["masse"]) / 0.0123)])
	l.append("cailloux de plus de 1 km : environ %s" % _grand(float(c["n_1km"])))
	l.append("distance moyenne entre deux cailloux de plus de 1 km : %s" % _distance(espacement(c, 1000.0)))
	l.append("… de plus de 10 m : %s" % _distance(espacement(c, 10.0)))
	for t in c["trous"]:
		l.append("trou de Kirkwood %s à %s UA (la géante y chasse les cailloux)" % [t["resonance"], Planetes._court(float(t["a"]))])
	match String(c["genre"]):
		"L4", "L5":
			l.append("ils suivent leur géante sur son orbite, 60° %s elle" % ("devant" if c["genre"] == "L4" else "derrière"))
		"hilda":
			l.append("3 tours pendant que la géante en fait 2 : ils dessinent un triangle avec elle")
		"kuiper":
			l.append("glacée, au-delà de la dernière géante")
	return "\n".join(l)


static func _sci(x: float) -> String:
	if x >= 0.01:
		return Planetes._court(x)
	var e := int(floor(log(x) / log(10.0)))
	return ("%.1f·10^%d" % [x / pow(10.0, e), e]).replace(".", ",")


static func _grand(x: float) -> String:
	if x >= 1.0e9:
		return "%s milliards" % Planetes._court(x / 1.0e9)
	if x >= 1.0e6:
		return "%s millions" % Planetes._court(x / 1.0e6)
	return Planetes._milliers(x)


static func _distance(m: float) -> String:
	if m >= 0.05 * UA:
		return "%s UA" % Planetes._court(m / UA)
	if m >= 1.0e7:
		return "%s km" % Planetes._milliers(m / 1000.0)
	if m >= 10000.0:
		return "%s km" % Planetes._court(m / 1000.0)
	return "%s m" % Planetes._milliers(m)


# =====================================================================
# LE CHAMP AUTOUR DU VAISSEAU (étape B)
# =====================================================================
## Densité (cailloux de plus de d mètres par m³) de la ceinture c au point x (m, centré sur l'étoile, 64 bits),
## à l'heure t (les nuages troyens suivent leur géante : position de la géante gp, ou vide).
static func densite(c: Dictionary, x: PackedFloat64Array, d: float, gp := PackedFloat64Array()) -> float:
	var plan: Vector3 = c["plan"]
	var v := Vector3(x[0], x[1], x[2])
	var z := v.dot(plan)
	var dans := v - plan * z
	var rho := dans.length() / UA
	var a_min: float = c["a_min"]
	var a_max: float = c["a_max"]
	var bord := 0.05 * (a_max - a_min)
	var f := smoothstep(a_min - bord, a_min + bord, rho) * (1.0 - smoothstep(a_max - bord, a_max + bord, rho))
	if f <= 0.0:
		return 0.0
	for t in c["trous"]:
		var w: float = t["largeur"]
		f *= 1.0 - 0.95 * exp(-pow((rho - float(t["a"])) / w, 2.0))
	# épaisseur : les orbites penchées de ±i font une couche de hauteur ~ a·sin(i)
	var h := rho * UA * sin(float(c["inclinaison"]))
	f *= exp(-0.5 * z * z / (h * h)) / 0.8   # (même nombre total que la couche droite du volume)
	var genre := String(c["genre"])
	if (genre == "L4" or genre == "L5") and gp.size() == 3:
		var vg := Vector3(gp[0], gp[1], gp[2])
		vg = (vg - plan * vg.dot(plan)).normalized()
		var ang := vg.signed_angle_to(dans.normalized(), plan)
		var ecart := wrapf(ang - float(c["decalage"]), -PI, PI)
		f *= exp(-0.5 * pow(ecart / 0.25, 2.0)) * 1.0   # nuage de ±15° autour du point de Lagrange
	elif genre == "hilda":
		f *= 1.0
	return f * nombre_plus_grands(c, d) / float(c["volume"])


## Les cailloux de plus de d_min (m) à moins de `rayon` (m) du point x (m, centré sur l'étoile), à l'heure t.
## Chaque ceinture a sa grille de cases, qui tourne avec la ceinture (chaque caillou suit son orbite ronde :
## sa vitesse est celle de l'orbite à sa distance). Toujours les mêmes cailloux au même endroit et à la même
## heure. Liste de {p (m, 64 bits), v (m/s), diametre (m), distance (m), ceinture}, du plus proche au plus loin.
## positions_geantes : position de la géante de chaque ceinture (pour les troyens), même ordre que `ceintures`.
static func voisins(ceintures: Array, x: PackedFloat64Array, t: float, rayon: float, gm_etoile: float, graine: int,
		d_min := D_CHAMP, positions_geantes := [], max_cases := 343) -> Array:
	var sortie := []
	for ic in ceintures.size():
		var c: Dictionary = ceintures[ic]
		var gp: PackedFloat64Array = positions_geantes[ic] if ic < positions_geantes.size() else PackedFloat64Array()
		var n0 := densite(c, x, d_min, gp)
		if n0 <= 0.0:
			continue
		# taille des cases : environ un caillou par case (puissance de 2, pour que la grille ne bouge pas)
		var l := pow(2.0, round(log(pow(n0, -1.0 / 3.0)) / log(2.0)))
		var rayon_c := rayon if rayon > 0.0 else 2.5 * l   # rayon ≤ 0 : assez loin pour trouver le plus proche
		l = maxf(l, rayon_c / 3.0)
		var plan: Vector3 = c["plan"]
		var ex := (Vector3.RIGHT if absf(plan.x) < 0.9 else Vector3.UP)
		ex = (ex - plan * ex.dot(plan)).normalized()
		var ey := plan.cross(ex)
		var v := Vector3(x[0], x[1], x[2])
		var rho := Vector2(v.dot(ex), v.dot(ey)).length()
		var phi := atan2(v.dot(ey), v.dot(ex))
		var omega := sqrt(gm_etoile / pow(rho, 3.0))
		# coordonnées « déroulées » qui tournent avec la ceinture : (s le long de l'orbite, rho, z)
		var phi0 := phi - omega * t
		var s := rho * phi0
		var z := v.dot(plan)
		var n := mini(int(ceil(rayon_c / l)), 3)
		var i0 := int(floor(s / l))
		var j0 := int(floor(rho / l))
		var k0 := int(floor(z / l))
		for di in range(-n, n + 1):
			for dj in range(-n, n + 1):
				for dk in range(-n, n + 1):
					var ci := i0 + di
					var cj := j0 + dj
					var ck := k0 + dk
					var rr := RandomNumberGenerator.new()
					rr.seed = Galaxie._melange([graine, ic, ci, cj, ck, 0x43414C4C])
					var rc := (cj + 0.5) * l
					var sc := (ci + 0.5) * l
					var zc := (ck + 0.5) * l
					var pc := (ex * cos(sc / rc + omega * t) + ey * sin(sc / rc + omega * t)) * rc + plan * zc
					var lam := densite(c, PackedFloat64Array([pc.x, pc.y, pc.z]), d_min, gp) * l * l * l
					var nb := _poisson(rr, lam)
					for q in nb:
						var cr := (cj + rr.randf()) * l
						var cs := (ci + rr.randf()) * l
						var cz := (ck + rr.randf()) * l
						var w := sqrt(gm_etoile / pow(cr, 3.0))
						var ang := cs / rc + w * t
						var dir := ex * cos(ang) + ey * sin(ang)
						var pp := dir * cr + plan * cz
						var dist := (pp - v).length()
						var diam := d_min * pow(maxf(rr.randf(), 1e-12), -1.0 / PENTE)
						if dist > rayon_c:
							continue
						var vit := plan.cross(dir) * (w * cr)
						sortie.append({"p": PackedFloat64Array([pp.x, pp.y, pp.z]), "v": vit, "diametre": diam,
							"distance": dist, "ceinture": c["nom"]})
	sortie.sort_custom(func(a, b): return float(a["distance"]) < float(b["distance"]))
	return sortie


static func _poisson(r: RandomNumberGenerator, lam: float) -> int:
	if lam <= 0.0:
		return 0
	if lam > 30.0:
		return maxi(int(round(r.randfn(lam, sqrt(lam)))), 0)
	var l := exp(-lam)
	var k := 0
	var p := 1.0
	while true:
		p *= r.randf()
		if p <= l:
			return k
		k += 1
	return k


## La ceinture où se trouve le point x (la plus dense), ou {}.
static func ceinture_ici(ceintures: Array, x: PackedFloat64Array, positions_geantes := []) -> Dictionary:
	var meilleur := {}
	var dmax := 0.0
	for ic in ceintures.size():
		var gp: PackedFloat64Array = positions_geantes[ic] if ic < positions_geantes.size() else PackedFloat64Array()
		var d := densite(ceintures[ic], x, 1000.0, gp)
		if d > dmax:
			dmax = d
			meilleur = ceintures[ic]
	return meilleur
