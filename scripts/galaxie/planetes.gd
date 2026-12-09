extends RefCounted
## LES PLANÈTES DES AUTRES ÉTOILES (fil « Donner aux planètes leur vraie taille », étape 2 du plan).
##
## Chaque étoile de la galaxie reçoit son système de planètes, toujours le même pour une même graine et une
## même étoile. La graine ne choisit que les ingrédients de départ (combien de planètes, leurs distances,
## leurs masses, leur eau, leur rotation) ; tout le reste se DÉDUIT par les lois :
##  - la taille vient de la masse (relation mesurée sur des centaines d'exoplanètes, Chen et Kipping 2017) ;
##  - la température vient de la lumière reçue de l'étoile, de ce que la planète renvoie et de son effet de serre ;
##  - l'air est gardé ou perdu selon le « rivage cosmique » (Zahnle et Catling 2017) : une planète garde son air
##    quand sa vitesse de libération puissance 4 l'emporte sur les rayons durs (UV, X) reçus de son étoile ;
##  - l'enveloppe d'hydrogène des « mini-Neptune » est arrachée près de l'étoile (même règle, plus sévère :
##    l'hydrogène est léger), ce qui laisse un cœur de roche (la « vallée des rayons » mesurée par Kepler) ;
##  - l'eau liquide n'existe qu'entre son gel et son ébullition à la pression du sol ;
##  - les géantes se forment surtout au-delà de la ligne des glaces, et plus souvent autour des étoiles riches en
##    métaux (Fischer et Valenti 2005) ; les planètes proches de leur étoile lui montrent toujours la même face.
## Une étoile devenue géante a avalé ses planètes proches ; une naine blanche garde celles du dehors, plus loin
## (l'étoile a perdu de la masse). Les étoiles à neutrons et les trous noirs n'ont pas de planète ici.
##
## Unités : masses en masses de la Terre, rayons en rayons de la Terre, distances en UA, températures en K,
## pressions en bars. Les positions (pour le ciel et la gravité) sont en mètres, en 64 bits.

const Galaxie = preload("res://scripts/galaxie/galaxie.gd")

const UA := 1.495978707e11                # m
const G_SI := 6.6743e-11
const M_TERRE := 5.9722e24                # kg
const R_TERRE := 6.371e6                  # m
const M_SOLEIL_EN_TERRES := 332946.0
const R_SOLEIL_UA := 6.957e8 / 1.495978707e11
const GM_SOLEIL := 1.32712440018e20     # m³/s²
const T_SOLEIL := 5772.0
const MAX_PLANETES := 10
## Rivage cosmique : un corps garde son air si (v_lib / V_RIVAGE)⁴ > rayons durs reçus (Terre = 1). Réglé sur
## le Système solaire : Mars (5,0 km/s, 0,43) est juste dessus, la Terre largement au-dessus, Mercure et la Lune
## au-dessous, Titan (2,6 km/s, 0,011) au-dessus.
const V_RIVAGE := 6.2                     # km/s
## Même règle pour une enveloppe d'hydrogène (bien plus facile à perdre) : Neptune (23,5 km/s) la garde partout
## sauf tout près d'une étoile.
const V_RIVAGE_H := 15.0                  # km/s
const LETTRES := "bcdefghijk"
## Serre qui s'emballe : au-delà d'environ 280 W/m² absorbés (température d'équilibre ≈ 270 K avec un albédo de
## 0,3), l'eau ne peut plus rester liquide (Kasting 1988, Kopparapu 2013 : bord intérieur vers 0,95 UA du Soleil).
const SEUIL_SERRE := 270.0

const SANS_AIR := "rocheuse sans air"
const LAVE := "monde de lave"
const GLACE := "boule de glace sans air"
const VENUS := "brûlante comme Vénus"
const TERRE := "mers et continents"
const OCEAN := "monde-océan"
const GELEE := "planète gelée"
const TITAN := "froide et brumeuse (comme Titan)"
const DESERT := "désert"
const MINI_NEPTUNE := "mini-Neptune"
const GEANTE_GLACE := "géante de glace"
const GEANTE_GAZ := "géante de gaz"
const JUPITER_CHAUD := "Jupiter chaud"


## Le système de planètes de l'étoile e (fiche de galaxie.gd) pour la graine de la galaxie. Liste de fiches,
## de la plus proche à la plus lointaine.
static func systeme(e: Dictionary, graine: int) -> Array:
	var type := String(e.get("type", ""))
	if e.get("trou_noir", false) or type == "étoile à neutrons" or type == "trou noir":
		return []
	var r := RandomNumberGenerator.new()
	r.seed = Galaxie._melange([graine, String(e["id"]).hash(), 0x504C414E])
	var m_init := float(e.get("masse_initiale", e["masse"]))
	var m_now := float(e["masse"])
	var naine_blanche := type == "naine blanche"
	var geante := type.begins_with("géante") or type.begins_with("supergéante")
	if naine_blanche:
		m_init = maxf(m_init, (m_now - 0.394) / 0.109) if m_now > 0.45 else maxf(m_init, 1.0)
	# l'étoile quand ses planètes sont nées (séquence principale)
	var l_jeune := _luminosite_sequence(m_init)
	var t_jeune := _temperature_sequence(m_init)
	# métaux (fer / hydrogène, échelle log, Soleil = 0) selon la population
	var feh := r.randfn(0.0, 0.2)
	match int(e.get("population", Galaxie.DISQUE_MINCE)):
		Galaxie.DISQUE_EPAIS:
			feh += -0.5
		Galaxie.HALO:
			feh += -1.5
	# combien de planètes
	var p_aucune := 0.15 if m_init < 1.6 else (0.4 if m_init < 3.0 else 0.8)
	if feh < -1.0:
		p_aucune = maxf(p_aucune, 0.6)
	if r.randf() < p_aucune:
		return []
	var n := clampi(int(round(r.randfn(4.0 if m_init < 0.6 else 3.5, 1.7))), 1, MAX_PLANETES)
	var ligne_glaces := 2.7 * sqrt(l_jeune)
	var a := pow(10.0, r.randf_range(log(0.03) / log(10.0), log(0.18) / log(10.0))) * pow(m_init, 0.5)
	a = maxf(a, 4.0 * float(e.get("rayon", 1.0)) * R_SOLEIL_UA if not geante else 0.0)
	a = maxf(a, 0.01)
	var a_max := 60.0 * sqrt(maxf(m_init, 0.1))
	if e.has("compagnon"):
		var sep := float(e["compagnon"]["separation_ua"])
		if sep * 0.3 > a:
			a_max = minf(a_max, sep * 0.3)        # planètes autour de la principale seule
		else:
			a = maxf(a, 3.5 * sep)                # planètes autour des deux étoiles
	var bruts := []
	var m_prec := 0.0
	var a_prec := 0.0
	for k in n:
		var m := _tirer_masse(r, a, ligne_glaces, feh, m_init)
		# orbites stables : au moins 9 rayons de Hill mutuels d'écart (Chambers 1996)
		if a_prec > 0.0:
			var rh := pow((m + m_prec) / (3.0 * m_init * M_SOLEIL_EN_TERRES), 1.0 / 3.0)
			var a_min := a_prec * (1.0 + 9.0 * rh * 0.5) / (1.0 - 9.0 * rh * 0.5)
			a = maxf(a, a_min)
		if a > a_max:
			break
		var eau := 0.0
		if a > ligne_glaces:
			eau = r.randf_range(0.15, 0.5)
		elif a > 0.5 * ligne_glaces:
			eau = pow(10.0, r.randf_range(-4.0, -1.3))
		else:
			eau = pow(10.0, r.randf_range(-5.5, -2.5))
		bruts.append({"a_naissance": a, "masse": m, "eau": eau})
		m_prec = m
		a_prec = a
		a *= pow(10.0, r.randf_range(0.12, 0.34))   # 1,3 à 2,2 fois plus loin
	# la vie de l'étoile : une géante avale les planètes proches, une naine blanche éloigne les autres
	var age := float(e.get("age", -1.0))
	if age < 0.0:
		age = 4.6
	var plan := Vector3(r.randfn(), r.randfn(), r.randfn()).normalized()
	var liste := []
	for b in bruts:
		var a_n: float = b["a_naissance"]
		var a_now := a_n
		if naine_blanche:
			if a_n < 3.0 * pow(m_init, 0.5):
				continue
			a_now = a_n * m_init / maxf(m_now, 0.1)
		elif geante:
			if a_n < 3.0 * float(e["rayon"]) * R_SOLEIL_UA:
				continue
		var p := _planete(r, e, b, a_now, l_jeune, t_jeune, age, m_now)
		p["nom"] = "%s %s" % [String(e.get("nom", "?")), LETTRES[liste.size()]]
		_orbite(r, p, plan, m_now)
		var rl := RandomNumberGenerator.new()
		rl.seed = Galaxie._melange([graine, String(e["id"]).hash(), liste.size(), 0x4C554E45])
		_lunes(rl, p, m_now)
		liste.append(p)
	return liste


static func _luminosite_sequence(m: float) -> float:
	if m < 0.43:
		return 0.23 * pow(m, 2.3)
	if m < 2.0:
		return pow(m, 4.0)
	return 1.4 * pow(m, 3.5)


static func _temperature_sequence(m: float) -> float:
	var rad := pow(m, 0.8) if m < 1.0 else pow(m, 0.57)
	return T_SOLEIL * pow(_luminosite_sequence(m) / (rad * rad), 0.25)


## Masse (Terres) d'une planète née à a (UA). Près de l'étoile : surtout des « super-Terres » de 1 à 10 Terres
## (Kepler) ; au-delà de la ligne des glaces : des géantes, plus souvent autour des étoiles riches en métaux et
## des étoiles lourdes ; sinon des géantes de glace et des petits corps glacés.
static func _tirer_masse(r: RandomNumberGenerator, a: float, glaces: float, feh: float, m_etoile: float) -> float:
	if a < 0.1 and r.randf() < 0.012 * pow(10.0, 2.0 * feh):
		return pow(10.0, r.randf_range(log(60.0) / log(10.0), log(1500.0) / log(10.0)))   # Jupiter chaud
	if a < glaces:
		return pow(10.0, clampf(r.randfn(0.45, 0.5), -1.5, 1.35))
	var p_geante := 0.3 * pow(10.0, 2.0 * feh) * clampf(m_etoile, 0.15, 2.0)
	if r.randf() < p_geante:
		return pow(10.0, clampf(r.randfn(2.4, 0.45), 1.5, 3.6))
	return pow(10.0, clampf(r.randfn(0.8, 0.7), -1.5, 1.7))


## Rayon (Terres) à partir de la masse (Chen et Kipping 2017) : rocheuses (puissance 0,279) jusqu'à 2 Terres,
## « Neptune » gonflées de gaz (0,589), puis les géantes gardent presque la taille de Jupiter (−0,044). Leur
## mesure vient surtout de géantes très chaudes, gonflées par leur étoile : une géante froide garde la taille de
## Jupiter (11,2 Terres) ; au-delà de 1 000 K d'équilibre, elle gonfle jusqu'à 1,4 fois (Jupiter chauds).
static func rayon_chen_kipping(m: float, t_eq := 150.0) -> float:
	if m < 2.04:
		return 1.008 * pow(m, 0.279)
	var gonfle := 1.0 + 0.4 * clampf((t_eq - 1000.0) / 1000.0, 0.0, 1.0)
	return minf(0.806 * pow(m, 0.589), 11.2 * pow(m / 317.83, -0.044) * gonfle)


## Marge (log10) du rivage cosmique : > 0, l'air reste. v en km/s, rayons durs reçus (Terre = 1).
static func marge_rivage(v_lib: float, rayons: float, v_rivage := V_RIVAGE) -> float:
	return 4.0 * log(v_lib / v_rivage) / log(10.0) - log(maxf(rayons, 1e-12)) / log(10.0)


## Part des rayons durs dans la lumière d'une étoile, comparée au Soleil : les naines rouges et orange restent
## agitées (éruptions) bien plus longtemps.
static func facteur_rayons_durs(t_etoile: float) -> float:
	if t_etoile < 3500.0:
		return 25.0
	if t_etoile < 4000.0:
		return 8.0
	if t_etoile < 5200.0:
		return 2.5
	return 1.0


## Température d'ébullition de l'eau (K) sous la pression p (bars) : Clausius-Clapeyron.
static func ebullition(p_bar: float) -> float:
	return 1.0 / (1.0 / 373.15 - log(maxf(p_bar, 1e-6) / 1.01325) / 4890.0)


## Température au sol (K) : température d'équilibre réchauffée par l'effet de serre (modèle « gris » à une couche,
## épaisseur optique réglée sur la Terre (1 bar : 15 °C au lieu de −18 °C) et sur Vénus (92 bars : 464 °C)).
static func temperature_sol(t_eq: float, p_bar: float) -> float:
	var tau := 0.83 * pow(maxf(p_bar, 0.0), 1.15)
	return t_eq * pow(1.0 + 0.75 * tau, 0.25)


## Température d'équilibre (K) d'une planète à a UA d'une étoile (température t, rayon en Soleils), albédo A.
static func temperature_equilibre(t_etoile: float, rayon_etoile: float, a: float, albedo: float) -> float:
	return t_etoile * sqrt(rayon_etoile * R_SOLEIL_UA / (2.0 * a)) * pow(1.0 - albedo, 0.25)


static func _planete(r: RandomNumberGenerator, e: Dictionary, b: Dictionary, a: float, l_jeune: float,
		t_jeune: float, age: float, m_etoile: float) -> Dictionary:
	var m: float = b["masse"]
	var eau: float = b["eau"]
	var t_etoile := float(e["temperature"])
	var r_etoile := float(e["rayon"])
	# rayons durs reçus pendant la vie (surtout jeune) : lumière de l'étoile jeune × part de rayons durs
	var rayons := l_jeune / (a * a) * facteur_rayons_durs(t_jeune) * pow(maxf(age, 0.05) / 4.6, 0.3)
	var p := {"a": a, "masse": m, "eau": eau, "rayons_durs": rayons}
	var hydrogene := m >= 2.04
	var t_eq_brut := temperature_equilibre(t_etoile, r_etoile, a, 0.3)
	var rayon := rayon_chen_kipping(m, t_eq_brut)
	var v_lib := sqrt(2.0 * G_SI * m * M_TERRE / (rayon * R_TERRE)) / 1000.0
	if hydrogene and m < 131.6:
		# l'enveloppe d'hydrogène tient-elle ? (la graine fait varier les cas limites)
		if marge_rivage(v_lib, rayons, V_RIVAGE_H) + r.randfn(0.0, 0.3) < 0.0:
			hydrogene = false
			m *= 0.97
			p["masse"] = m
			p["enveloppe_perdue"] = true
	if not hydrogene:
		rayon = 1.008 * pow(m, 0.279) * (1.0 + 0.5 * minf(eau, 0.5))   # l'eau (glace) gonfle un peu
	v_lib = sqrt(2.0 * G_SI * m * M_TERRE / (rayon * R_TERRE)) / 1000.0
	p["rayon"] = rayon
	p["v_liberation"] = v_lib
	p["gravite"] = G_SI * m * M_TERRE / pow(rayon * R_TERRE, 2.0)
	if hydrogene:
		var geante := m >= 50.0
		var type := GEANTE_GAZ if m >= 50.0 else (GEANTE_GLACE if m >= 10.0 and t_eq_brut < 200.0 else MINI_NEPTUNE)
		if geante and t_eq_brut > 700.0:
			type = JUPITER_CHAUD
		p["type"] = type
		p["air"] = "hydrogène et hélium"
		p["sol"] = false
		p["albedo"] = 0.35 if geante else 0.3
		p["pression"] = -1.0     # pas de sol : la pression monte sans fin en descendant
		p["masse_molaire"] = 2.3
	else:
		p["sol"] = true
		var marge := marge_rivage(v_lib, rayons) + r.randfn(0.0, 0.35)
		p["marge_air"] = marge
		if marge > 0.0:
			var pression := minf(pow(10.0, r.randfn(0.0, 0.6)) * pow(m, 0.5) * (1.0 + 4.0 * minf(eau, 0.3)), 50.0)
			if t_eq_brut > SEUIL_SERRE:
				# serre qui s'emballe : l'eau s'évapore, son hydrogène s'enfuit, le gaz carbonique reste (Vénus)
				pression = minf(r.randf_range(30.0, 100.0) * pow(10.0, r.randfn(0.0, 0.3)) * pow(m, 0.5), 300.0)
				p["air"] = "gaz carbonique (épais)"
				p["albedo"] = 0.75
				p["masse_molaire"] = 44.0
			elif t_eq_brut < 120.0:
				p["air"] = "azote et méthane"
				p["albedo"] = 0.25
				p["masse_molaire"] = 28.0
			else:
				p["air"] = "azote, gaz carbonique, vapeur d'eau"
				p["albedo"] = 0.3
				p["masse_molaire"] = 29.0
			p["pression"] = pression
		else:
			p["air"] = ""
			p["pression"] = 0.0
			p["albedo"] = 0.5 if eau > 0.1 else 0.12
			p["masse_molaire"] = 0.0
	var t_eq := temperature_equilibre(t_etoile, r_etoile, a, float(p["albedo"]))
	var pres: float = p["pression"]
	var t_sol := temperature_sol(t_eq, pres) if pres > 0.0 else t_eq
	p["temperature_equilibre"] = t_eq
	p["temperature"] = t_sol
	# l'eau au sol
	p["eau_liquide"] = false
	if bool(p["sol"]):
		var liquide := pres > 0.0061 and t_sol > 273.15 and t_sol < ebullition(pres) and eau > 1e-5
		p["eau_liquide"] = liquide
		var type := DESERT
		if pres <= 0.0:
			type = LAVE if t_sol > 900.0 else (GLACE if eau > 0.05 and t_sol < 200.0 else SANS_AIR)
		elif String(p["air"]).begins_with("gaz carbonique"):
			type = VENUS
		elif liquide:
			# étape 4 (continents et mers) : la mer couvre tout quand son eau, étalée, est plus profonde que
			# les continents ne sont hauts (≈ 6 km × facteur du relief, voir aspect())
			type = OCEAN if profondeur_eau(p) > PROFONDEUR_OCEAN * facteur_relief(p) else TERRE
		elif t_eq < 120.0:
			type = TITAN
		elif eau > 1e-4 and t_sol <= 273.15:
			type = GELEE
		p["type"] = type
		if type == GELEE:
			p["albedo"] = 0.6
		if pres > 0.0:
			p["hauteur_echelle"] = 8.314 * t_sol / (float(p["masse_molaire"]) * 1e-3 * float(p["gravite"]))   # m
	elif pres < 0.0:
		p["hauteur_echelle"] = 8.314 * t_sol / (2.3e-3 * float(p["gravite"]))
	# rotation : marée de l'étoile (même face) ou jour tiré par la graine
	var periode := TAU * sqrt(pow(a * UA, 3.0) / (GM_SOLEIL * maxf(m_etoile, 0.05)))
	p["periode"] = periode
	var a_maree := 0.4 * pow(m_etoile, 1.0 / 3.0) * pow(maxf(age, 0.05) / 4.5, 1.0 / 6.0)
	if bool(p["sol"]) and a < a_maree:
		p["meme_face"] = true
		p["jour"] = periode
		p["inclinaison_axe"] = 0.0
	else:
		p["meme_face"] = false
		if bool(p["sol"]):
			p["jour"] = pow(10.0, r.randf_range(1.0, 1.8)) * 3600.0
		else:
			p["jour"] = r.randf_range(9.0, 18.0) * 3600.0
		p["inclinaison_axe"] = minf(absf(r.randfn(0.0, 25.0)), 179.0)
	return p


## LES LUNES. Une lune ne tient que dans la sphère de Hill de sa planète (là où la planète attire plus que
## l'étoile ne la lui arrache) : au-delà d'environ 0,4 rayon de Hill, les orbites ne sont plus stables
## (Domingos 2006). Plus près que la limite de Roche (≈ 2,5 rayons de la planète), la marée la casse (anneaux).
##  - Les géantes fabriquent leurs lunes dans leur propre disque : quelques grosses lunes régulières, dans le
##    plan de leur équateur, dont la masse totale fait environ 1/10 000 de la planète (Canup et Ward 2006, comme
##    Jupiter et Saturne), plus une foule de petites lunes capturées.
##  - Une planète rocheuse a une grosse lune après un choc géant (comme la Terre), parfois de petites lunes
##    capturées (comme Mars). Une planète qui montre toujours la même face à son étoile n'en garde pas : la marée
##    de l'étoile freine la planète, et la lune finit par tomber ou s'échapper.
## Chaque lune montre toujours la même face à sa planète. Son air est gardé ou perdu par la même règle que les
## planètes (Titan garde un air épais, Ganymède et Callisto non).
const MAX_LUNES := 6


static func _lunes(r: RandomNumberGenerator, p: Dictionary, m_etoile: float) -> void:
	var lunes := []
	var petites := 0
	var m_p: float = p["masse"]
	var r_p: float = float(p["rayon"]) * R_TERRE
	var a_p: float = float(p["a"]) * UA
	var hill := a_p * pow(m_p / (3.0 * maxf(m_etoile, 0.05) * M_SOLEIL_EN_TERRES), 1.0 / 3.0)
	var d_max := 0.4 * hill
	var d_min := 2.5 * r_p
	p["rayon_hill"] = hill
	var glacee := float(p["eau"]) > 0.1 or float(p["temperature_equilibre"]) < 170.0
	if bool(p.get("meme_face", false)) or d_max < 3.0 * d_min:
		p["lunes"] = lunes
		p["petites_lunes"] = 0
		return
	if m_p >= 10.0 and not bool(p["sol"]):
		# lunes régulières d'une géante
		var n := r.randi_range(1, 4) if m_p < 50.0 else r.randi_range(2, MAX_LUNES)
		var masse_totale := m_p * pow(10.0, r.randfn(-4.0, 0.25))
		var d := r_p * r.randf_range(2.8, 6.0)
		var poids := []
		var somme := 0.0
		for k in n:
			var w := pow(10.0, r.randf_range(-1.0, 0.0))
			poids.append(w)
			somme += w
		for k in n:
			if d > d_max:
				break
			lunes.append({"distance": d, "masse": masse_totale * float(poids[k]) / somme, "reguliere": true})
			d *= r.randf_range(1.5, 2.3)
		petites = r.randi_range(5, 80) if m_p >= 50.0 else r.randi_range(2, 25)
	elif bool(p["sol"]):
		if m_p > 0.1 and m_p < 8.0 and r.randf() < 0.25:
			# choc géant : une grosse lune (la Lune fait 1/81 de la Terre, à 60 rayons terrestres)
			var d := r_p * pow(10.0, r.randf_range(log(12.0) / log(10.0), log(80.0) / log(10.0)))
			if d < d_max:
				lunes.append({"distance": d, "masse": m_p * pow(10.0, r.randf_range(-2.7, -1.6)), "reguliere": false})
		if r.randf() < 0.2:
			petites = r.randi_range(1, 2)
	# la fiche de chaque grosse lune
	var axe: Vector3 = p["normale"]
	var tilt := deg_to_rad(float(p.get("inclinaison_axe", 0.0)))
	var x0: Vector3 = p["axe_x"]
	var normale_eq := axe.rotated(x0, tilt).normalized()   # plan de l'équateur de la planète
	var rayons: float = p["rayons_durs"]
	for k in lunes.size():
		var l: Dictionary = lunes[k]
		var m: float = l["masse"]
		var rho := 1900.0 if glacee else 3340.0
		var rayon_m := pow(3.0 * m * M_TERRE / (4.0 * PI * rho), 1.0 / 3.0)
		l["nom"] = "%s %s" % [String(p.get("nom", "?")), ["I", "II", "III", "IV", "V", "VI"][k]]
		l["rayon"] = rayon_m / R_TERRE
		l["glacee"] = glacee
		var v_lib := sqrt(2.0 * G_SI * m * M_TERRE / rayon_m) / 1000.0
		l["v_liberation"] = v_lib
		l["gravite"] = G_SI * m * M_TERRE / (rayon_m * rayon_m)
		var marge := marge_rivage(v_lib, rayons) + r.randfn(0.0, 0.35)
		l["marge_air"] = marge
		var t_eq := float(p["temperature_equilibre"])
		if marge > 0.0 and t_eq < 200.0:
			l["pression"] = pow(10.0, r.randfn(0.0, 0.4))
			l["air"] = "azote et méthane"
			l["type"] = TITAN
			l["albedo"] = 0.25
		elif marge > 0.0:
			l["pression"] = pow(10.0, r.randfn(-1.0, 0.6))
			l["air"] = "azote, gaz carbonique"
			l["type"] = DESERT
			l["albedo"] = 0.3
		else:
			l["pression"] = 0.0
			l["air"] = ""
			l["type"] = GLACE if glacee else SANS_AIR
			l["albedo"] = 0.6 if glacee else 0.12
		l["temperature"] = temperature_sol(t_eq * pow((1.0 - float(l["albedo"])) / (1.0 - float(p["albedo"])), 0.25), float(l["pression"]))
		var gm_p := G_SI * m_p * M_TERRE
		var dist: float = l["distance"]
		l["periode"] = TAU * sqrt(dist * dist * dist / gm_p)
		l["jour"] = l["periode"]
		l["gm_planete"] = gm_p
		# orbite ronde, dans l'équateur de la planète (régulière) ou penchée (capturée, choc)
		var n := normale_eq
		if not bool(l["reguliere"]):
			n = normale_eq.rotated(x0, deg_to_rad(r.randfn(0.0, 10.0))).normalized()
		var ux := (x0 - n * x0.dot(n)).normalized().rotated(n, r.randf() * TAU)
		l["axe_x"] = ux
		l["axe_y"] = n.cross(ux)
		l["anomalie_0"] = r.randf() * TAU
	p["lunes"] = lunes
	p["petites_lunes"] = petites


## Position (m, centrée sur l'étoile) de la lune l de la planète p au temps t.
static func position_lune(p: Dictionary, l: Dictionary, t: float) -> PackedFloat64Array:
	var c := position(p, t)
	var o := position_autour(l, t)
	return PackedFloat64Array([c[0] + o[0], c[1] + o[1], c[2] + o[2]])


## Position (m) de la lune l autour de sa planète au temps t (orbite ronde).
static func position_autour(l: Dictionary, t: float) -> PackedFloat64Array:
	var d: float = l["distance"]
	var ang := float(l["anomalie_0"]) + TAU * t / float(l["periode"])
	var ux: Vector3 = l["axe_x"]
	var uy: Vector3 = l["axe_y"]
	var c := cos(ang) * d
	var s := sin(ang) * d
	return PackedFloat64Array([ux.x * c + uy.x * s, ux.y * c + uy.y * s, ux.z * c + uy.z * s])


## L'orbite : un peu elliptique (moins pour les systèmes serrés), presque dans le plan du système.
static func _orbite(r: RandomNumberGenerator, p: Dictionary, plan: Vector3, m_etoile: float) -> void:
	p["excentricite"] = clampf(absf(r.randfn(0.0, 0.05 if float(p["masse"]) < 50.0 else 0.15)), 0.0, 0.6)
	var aide := Vector3.UP if absf(plan.y) < 0.9 else Vector3.RIGHT
	var x := aide.cross(plan).normalized()
	var y := plan.cross(x)
	var noeud := r.randf() * TAU
	var incl := deg_to_rad(r.randfn(0.0, 1.5))
	var n := (plan * cos(incl) + (x * cos(noeud) + y * sin(noeud)).cross(plan) * sin(incl)).normalized()
	var px := (x * cos(noeud) + y * sin(noeud))
	px = (px - n * px.dot(n)).normalized()
	var peri := r.randf() * TAU
	var ux := px * cos(peri) + n.cross(px) * sin(peri)
	var uy := n.cross(ux)
	p["axe_x"] = ux          # vers le point le plus proche de l'étoile
	p["axe_y"] = uy
	p["normale"] = n
	p["anomalie_0"] = r.randf() * TAU
	p["gm_etoile"] = GM_SOLEIL * maxf(m_etoile, 0.05)
	p["plan_systeme"] = plan


## Position (m, 64 bits, centrée sur l'étoile) de la planète p au temps t (s) : vraie ellipse de Kepler.
static func position(p: Dictionary, t: float) -> PackedFloat64Array:
	var a: float = float(p["a"]) * UA
	var e: float = p["excentricite"]
	var n := sqrt(float(p["gm_etoile"]) / (a * a * a))
	var m_moy := fposmod(float(p["anomalie_0"]) + n * t, TAU)
	var ea := m_moy
	for _i in 8:
		ea -= (ea - e * sin(ea) - m_moy) / (1.0 - e * cos(ea))
	var xo := a * (cos(ea) - e)
	var yo := a * sqrt(1.0 - e * e) * sin(ea)
	var ux: Vector3 = p["axe_x"]
	var uy: Vector3 = p["axe_y"]
	return PackedFloat64Array([ux.x * xo + uy.x * yo, ux.y * xo + uy.y * yo, ux.z * xo + uy.z * yo])


## Vitesse (m/s, 64 bits) de la planète p au temps t : dérivée exacte de position() (mêmes axes).
static func vitesse(p: Dictionary, t: float) -> PackedFloat64Array:
	var a: float = float(p["a"]) * UA
	var e: float = p["excentricite"]
	var n := sqrt(float(p["gm_etoile"]) / (a * a * a))
	var m_moy := fposmod(float(p["anomalie_0"]) + n * t, TAU)
	var ea := m_moy
	for _i in 8:
		ea -= (ea - e * sin(ea) - m_moy) / (1.0 - e * cos(ea))
	var de := n / (1.0 - e * cos(ea))
	var vx := -a * sin(ea) * de
	var vy := a * sqrt(1.0 - e * e) * cos(ea) * de
	var ux: Vector3 = p["axe_x"]
	var uy: Vector3 = p["axe_y"]
	return PackedFloat64Array([ux.x * vx + uy.x * vy, ux.y * vx + uy.y * vy, ux.z * vx + uy.z * vy])


# =====================================================================
# ÉTAPE 3 : Y ALLER (gravité, air, sol, aspect)
# =====================================================================
static func gm(p: Dictionary) -> float:
	return G_SI * float(p["masse"]) * M_TERRE


static func rayon_m(p: Dictionary) -> float:
	return float(p["rayon"]) * R_TERRE


## Rayon (m) autour de la planète où le vaisseau compte depuis elle : sa « sphère d'influence » (Laplace,
## a·(m/M)^(2/5)), au moins 20 rayons de la planète et assez pour ses lunes, jamais plus que sa sphère de Hill.
static func rayon_influence(p: Dictionary) -> float:
	var a: float = float(p["a"]) * UA
	var m_etoile := float(p["gm_etoile"]) / G_SI / M_TERRE
	var soi := a * pow(float(p["masse"]) / m_etoile, 0.4)
	var r := maxf(soi, 20.0 * rayon_m(p))
	for l in p.get("lunes", []):
		r = maxf(r, 1.3 * float(l["distance"]))
	return minf(r, float(p.get("rayon_hill", r)))


## Axe de rotation de la planète (vers le nord) : la normale de son orbite, penchée de son inclinaison.
static func axe_rotation(p: Dictionary) -> Vector3:
	var n: Vector3 = p["normale"]
	return n.rotated(p["axe_x"], deg_to_rad(float(p.get("inclinaison_axe", 0.0)))).normalized()


## Vitesse de rotation (rad/s) autour de cet axe : un tour par jour (jour sidéral), dans le sens de l'orbite.
static func omega(p: Dictionary) -> float:
	return TAU / float(p["jour"])


## L'air vu par la lumière (le ciel) : coefficients au sol (1/m, rouge, vert, bleu) pour la diffusion par
## les molécules (Rayleigh, en 1/λ⁴) et par les poussières, brumes ou nuages (Mie), et leurs hauteurs d'échelle.
##  - Rayleigh : proportionnelle au nombre de molécules par m³ (P / kT) et à leur « taille » pour la lumière :
##    le gaz carbonique diffuse 2,45 fois plus que l'air, l'hydrogène et l'hélium 5 fois moins (Sneep et
##    Ubachs 2005). Sur Terre : (5,8 ; 13,6 ; 33,1)·10⁻⁶ /m, d'où le ciel bleu.
##  - Mie : ce qui flotte dans l'air, selon le monde. Désert : poussière rouge qui absorbe le bleu (Mars :
##    épaisseur 0,4 à 0,5 ; ciel « caramel », couchers bleus). Titan : brume orange de molécules organiques
##    (épaisseur ~4 dans le visible, très absorbante dans le bleu). Vénus : nuages d'acide sulfurique (on n'en
##    garde ici qu'une épaisseur de 6 : la lumière diffusée plusieurs fois n'est pas encore calculée). Géantes :
##    nuages d'ammoniac clairs, ou sombres pour les Jupiter chauds. Ailleurs : les poussières de la Terre.
## Renvoie {} pour une planète sans air.
const N_TERRE := 2.547e25          # molécules par m³ au niveau de la mer sur Terre
const RAYLEIGH_TERRE := Vector3(5.802e-6, 13.558e-6, 33.1e-6)


static func optique(p: Dictionary) -> Dictionary:
	var bar := float(p.get("pression", 0.0))
	if bar == 0.0:
		return {}
	var geante := bar < 0.0
	var pa := 1.0e5 if geante else bar * 1.0e5
	var t := float(p["temperature"])
	var mu := float(p.get("masse_molaire", 29.0))
	var air := String(p.get("air", ""))
	var gaz := 1.0
	if air.begins_with("gaz carbonique"):
		gaz = 2.45
	elif air.begins_with("hydrogène"):
		gaz = 0.2
	elif air.begins_with("azote et méthane"):
		gaz = 1.1
	var n := pa / (1.380649e-23 * t)
	var h := 8.314 * t / (mu * 1.0e-3 * float(p["gravite"]))
	var ray := RAYLEIGH_TERRE * (gaz * n / N_TERRE)
	var type := String(p["type"])
	var tau := Vector3.ONE * (3.996e-6 * 1200.0)      # comme la Terre
	var albedo_simple := Vector3.ONE * (3.996 / 4.40)
	var h_mie := 1200.0
	var g_mie := 0.8
	match type:
		DESERT:
			tau = Vector3.ONE * 0.45
			albedo_simple = Vector3(0.97, 0.88, 0.62)
			h_mie = h
			g_mie = 0.7
		TITAN:
			tau = Vector3(3.0, 4.0, 6.0)
			albedo_simple = Vector3(0.95, 0.82, 0.55)
			h_mie = 1.5 * h
			g_mie = 0.6
		VENUS:
			tau = Vector3.ONE * 6.0
			albedo_simple = Vector3(0.999, 0.995, 0.93)
			h_mie = h
			g_mie = 0.75
		GEANTE_GAZ, GEANTE_GLACE, MINI_NEPTUNE:
			tau = Vector3.ONE * 3.0
			albedo_simple = Vector3(0.995, 0.99, 0.97)
			h_mie = h
			g_mie = 0.7
		JUPITER_CHAUD:
			tau = Vector3.ONE * 2.0
			albedo_simple = Vector3(0.6, 0.45, 0.35)
			h_mie = h
			g_mie = 0.6
	var mie_ext := tau / h_mie
	return {"rayleigh": ray, "h_rayleigh": h, "mie": mie_ext * albedo_simple, "mie_ext": mie_ext, "h_mie": h_mie,
		"g_mie": g_mie, "ozone": Vector3.ZERO, "haut": h * log(maxf(pa / 0.1, 10.0)), "rayon": rayon_m(p)}


## ÉTAPE 4 : CONTINENTS ET MERS (06/12/2026). L'eau d'une planète est surtout cachée dans sa roche (la Terre
## garde dans son manteau à peu près deux fois l'eau de ses océans) : un tiers seulement est à la surface.
## Étalée sur toute la planète, elle ferait une couche de profondeur_eau() mètres (Terre : environ 2,6 km).
## Le niveau de la mer vient de là : l'eau remplit les creux du relief (ArbreLumiere.regler_mers).
const PART_EAU_SURFACE := 1.0 / 3.0
const PROFONDEUR_OCEAN := 6000.0   # m : au-delà, seules quelques îles volcaniques dépassent


static func profondeur_eau(p: Dictionary) -> float:
	var r := float(p["rayon"]) * R_TERRE
	return float(p["eau"]) * float(p["masse"]) * M_TERRE * PART_EAU_SURFACE / 1000.0 / (4.0 * PI * r * r)


static func facteur_relief(p: Dictionary) -> float:
	return clampf(9.81 / maxf(float(p.get("gravite", 9.81)), 0.1), 0.4, 3.0)


## Les plaques et la mer d'une planète, pour ArbreLumiere.regler_mers : {plaques, continents (part de la
## surface), volume (m³), genre (0 pas de mer, 1 liquide, 2 gelée)}. Vide : pas de plaques (pas d'eau).
## Les plaques ne bougent que là où il y a de l'eau : elle rend la roche assez souple pour qu'une plaque
## plonge sous l'autre (Vénus et Mars, sèches, n'ont pas de plaques). Le nombre de plaques et la part de
## continents viennent de la graine du relief (la Terre : une quinzaine de grandes plaques, ~35 % de continents).
static func mers(p: Dictionary) -> Dictionary:
	if not bool(p.get("sol", false)):
		return {}
	var type := String(p["type"])
	if type != TERRE and type != OCEAN and type != GELEE:
		return {}
	var r1 := RandomNumberGenerator.new()
	r1.seed = graine_relief(p) * 7919 + 0x4D455253
	var nb := r1.randi_range(10, 40)
	var cont := r1.randf_range(0.2, 0.45)
	var r := float(p["rayon"]) * R_TERRE
	var volume := profondeur_eau(p) * 4.0 * PI * r * r
	return {"plaques": nb, "continents": cont, "volume": volume, "genre": 2 if type == GELEE else 1}


## ÉTAPE 5 : CLIMAT, RIVIÈRES, LACS, COULEURS DU SOL (08/12/2026). Réglages pour ArbreLumiere.regler_climat :
## [température moyenne (K), écart de température équateur-pôle (fraction de T), cellules de vent par moitié de
## planète, vie (1 : plantes, là où l'eau est liquide), pression (bar)]. L'écart et les cellules viennent du même
## calcul que le vent (vent.gd, Held et Hou) : les pluies suivent les alizés et les vents d'ouest. Vide : pas de
## climat (pas de plaques, donc pas de terres dessinées par l'étape 4).
static func climat(p: Dictionary) -> PackedFloat64Array:
	if mers(p).is_empty() or float(p.get("pression", 0.0)) <= 0.0:
		return PackedFloat64Array()
	var air = load("res://scripts/physique/air_planete.gd").depuis_planete(p, rayon_m(p), omega(p))
	air.activer_vent(graine_relief(p))
	var m = air.meteo
	var vie := 1.0 if bool(p.get("eau_liquide", false)) else 0.0
	return PackedFloat64Array([float(p["temperature"]), float(m.delta), float(m.n_cellules), vie,
		float(p["pression"])])


## L'aspect du sol pour le dessin : [facteur du relief, 8 couleurs] (voir ArbreLumiere.regler_aspect).
## Les montagnes : plus hautes là où la gravité est faible (la roche porte son propre poids jusqu'à une hauteur
## qui va comme 1/g : 9 km sur Terre, 22 km sur Mars). Une géante n'a pas de sol : boule lisse (son niveau de
## 1 bar). Couleurs (albédo, lumière linéaire) : hauts plateaux puis plaines, puis leur clarté.
static func aspect(p: Dictionary) -> Array:
	if p.has("couleurs"):
		# un astéroïde (asteroides.gd) : son relief (patate bosselée ou boule) et la couleur de sa matière
		return [float(p["facteur_relief"]), p["couleurs"]]
	var f := facteur_relief(p)
	var c: Array
	match String(p["type"]):
		LAVE:
			c = [0.9, 0.85, 0.8, 1.0, 0.9, 0.85, 0.06, 0.035]
		GLACE:
			c = [0.95, 0.97, 1.0, 0.85, 0.9, 1.0, 0.55, 0.35]
		VENUS:
			c = [1.0, 0.85, 0.7, 0.9, 0.8, 0.7, 0.12, 0.07]
		TERRE, OCEAN:
			# étape 4 : la mer est maintenant dessinée pour de vrai ; la terre est de la roche et de la terre
			# nue (la vie et ses couleurs viendront avec les climats)
			c = [0.85, 0.8, 0.75, 1.0, 0.85, 0.65, 0.22, 0.13]
		GELEE:
			c = [0.95, 0.97, 1.0, 0.8, 0.85, 0.95, 0.5, 0.3]
		TITAN:
			c = [1.0, 0.7, 0.4, 0.8, 0.6, 0.4, 0.15, 0.06]
		DESERT:
			c = [1.0, 0.62, 0.38, 0.9, 0.55, 0.35, 0.25, 0.12]
		GEANTE_GAZ:
			c = [1.0, 0.9, 0.75, 0.95, 0.75, 0.55, 0.5, 0.35]
			f = 0.0
		GEANTE_GLACE, MINI_NEPTUNE:
			c = [0.7, 0.9, 1.0, 0.6, 0.85, 1.0, 0.45, 0.35]
			f = 0.0
		JUPITER_CHAUD:
			c = [0.6, 0.45, 0.4, 0.5, 0.4, 0.35, 0.05, 0.03]
			f = 0.0
		_:
			c = [1.0, 0.96, 0.9, 0.92, 0.94, 1.0, 0.17, 0.075]
	return [f, PackedFloat64Array(c)]


## Graine du relief de la planète (toujours la même pour la même planète).
static func graine_relief(p: Dictionary) -> int:
	return absi(String(p.get("nom", "?")).hash()) % 1000000007


## Une ligne courte pour la fiche de la carte : « b · 0,05 UA · rocheuse sans air · 1,3 Terre · 820 °C ».
static func resume(p: Dictionary) -> String:
	var lettre := String(p["nom"]).get_slice(" ", String(p["nom"]).get_slice_count(" ") - 1)
	var m: float = p["masse"]
	var masse := ("%s Jupiter" % _court(m / 317.83)) if m >= 50.0 else ("%s Terre" % _court(m))
	var t := "%d °C" % int(round(float(p["temperature"]) - 273.15))
	var air := ""
	if bool(p["sol"]):
		var pr: float = p["pression"]
		air = "" if pr <= 0.0 else " · air %s bar" % _court(pr)
	var n_lunes: int = (p["lunes"] as Array).size() + int(p.get("petites_lunes", 0)) if p.get("lunes") is Array else 0
	var lunes := "" if n_lunes == 0 else (" · 1 lune" if n_lunes == 1 else " · %d lunes" % n_lunes)
	return "%s · %s UA · %s · %s · %s%s%s" % [lettre, _court(float(p["a"])), p["type"], masse, t, air, lunes]


## La fiche complète d'une planète (carte du système), en lignes simples.
static func fiche(p: Dictionary) -> String:
	var m: float = p["masse"]
	var l := []
	l.append(String(p["type"]))
	l.append("masse : %s" % (("%s Jupiter (%s Terre)" % [_court(m / 317.83), _court(m)]) if m >= 50.0 else ("%s Terre" % _court(m))))
	l.append("rayon : %s km (%s Terre)" % [_milliers(float(p["rayon"]) * R_TERRE / 1000.0), _court(float(p["rayon"]))])
	l.append("pesanteur : %s g" % _court(float(p["gravite"]) / 9.80665))
	l.append("vitesse de libération : %s km/s" % _court(float(p["v_liberation"])))
	l.append("distance à l'étoile : %s UA (excentricité %s)" % [_court(float(p["a"])), _court(float(p["excentricite"]))])
	l.append("un tour de l'étoile : %s" % duree(float(p["periode"])))
	if bool(p.get("meme_face", false)):
		l.append("montre toujours la même face à son étoile")
	else:
		l.append("un jour : %s · axe penché de %d°" % [duree(float(p["jour"])), int(round(float(p["inclinaison_axe"])))])
	l.append("température : %d °C (sans air : %d °C)" % [int(round(float(p["temperature"]) - 273.15)), int(round(float(p["temperature_equilibre"]) - 273.15))])
	if bool(p["sol"]):
		if float(p["pression"]) > 0.0:
			l.append("air : %s, %s bar au sol" % [p["air"], _court(float(p["pression"]))])
			l.append("épaisseur de l'air (hauteur d'échelle) : %s km" % _court(float(p.get("hauteur_echelle", 0.0)) / 1000.0))
		else:
			l.append("pas d'air : son étoile l'a arraché (rivage cosmique)")
		var eau: float = p["eau"]
		var prof := profondeur_eau(p)
		if bool(p["eau_liquide"]):
			l.append("eau liquide : " + ("un océan sur toute la planète" if String(p["type"]) == OCEAN else "des mers et des continents"))
			l.append("eau en surface : une couche de %s m si on l'étalait partout" % _milliers(prof))
		elif eau > 1e-4 and float(p["temperature"]) <= 273.15:
			l.append("eau : gelée (banquise sur les mers)")
		elif eau > 1e-4 and float(p["pression"]) > 0.0:
			l.append("eau : en vapeur dans l'air")
		else:
			l.append("eau : presque pas")
		if p.has("part_mer"):
			l.append("mers : %d %% de la surface (vu en y allant)" % int(round(100.0 * float(p["part_mer"]))))
	else:
		l.append("pas de sol : %s, de plus en plus dense en descendant" % p["air"])
	if bool(p.get("enveloppe_perdue", false)):
		l.append("son enveloppe d'hydrogène a été arrachée par l'étoile")
	var lunes: Array = p.get("lunes", [])
	var petites: int = p.get("petites_lunes", 0)
	if lunes.is_empty() and petites == 0:
		l.append("aucune lune")
	else:
		l.append("lunes : %d grosse%s%s" % [lunes.size(), "s" if lunes.size() > 1 else "", (" et %d petites" % petites) if petites > 0 else ""])
		for lu in lunes:
			l.append("  " + resume_lune(lu))
	return "\n".join(l)


static func resume_lune(l: Dictionary) -> String:
	var nom := String(l["nom"]).get_slice(" ", String(l["nom"]).get_slice_count(" ") - 1)
	return "%s · %s km · %s · %s km de rayon · %d °C" % [nom, _milliers(float(l["distance"]) / 1000.0), l["type"],
		_milliers(float(l["rayon"]) * R_TERRE / 1000.0), int(round(float(l["temperature"]) - 273.15))]


static func fiche_lune(l: Dictionary) -> String:
	var t := []
	t.append(String(l["type"]))
	t.append("masse : %s Terre (%s Lune)" % [_court(float(l["masse"])), _court(float(l["masse"]) / 0.0123)])
	t.append("rayon : %s km" % _milliers(float(l["rayon"]) * R_TERRE / 1000.0))
	t.append("pesanteur : %s g" % _court(float(l["gravite"]) / 9.80665))
	t.append("à %s km de sa planète · un tour en %s" % [_milliers(float(l["distance"]) / 1000.0), duree(float(l["periode"]))])
	t.append("montre toujours la même face à sa planète")
	t.append("température : %d °C" % int(round(float(l["temperature"]) - 273.15)))
	if float(l["pression"]) > 0.0:
		t.append("air : %s, %s bar au sol" % [l["air"], _court(float(l["pression"]))])
	else:
		t.append("pas d'air")
	t.append("née %s" % ("dans le disque de sa planète" if bool(l["reguliere"]) else "d'un choc géant"))
	return "\n".join(t)


## Une durée lisible : heures, jours ou années.
static func duree(s: float) -> String:
	var h := s / 3600.0
	if h < 48.0:
		return "%s h" % _court(h)
	var j := h / 24.0
	if j < 700.0:
		return "%s jours" % _court(j)
	return "%s ans" % _court(j / 365.25)


static func _milliers(x: float) -> String:
	var s := str(int(round(x)))
	var t := ""
	while s.length() > 3:
		t = " " + s.substr(s.length() - 3) + t
		s = s.substr(0, s.length() - 3)
	return s + t


static func _court(x: float) -> String:
	if x >= 100.0:
		return str(int(round(x)))
	if x >= 10.0:
		return "%.0f" % x
	if x >= 1.0:
		return ("%.1f" % x).replace(".", ",")
	if x >= 0.01:
		return ("%.2f" % x).replace(".", ",")
	return ("%.3f" % x).replace(".", ",")
