extends RefCounted
## Einstein A3 : UN REPÈRE PAR SYSTÈME D'ÉTOILE.
##
## Les nombres de l'ordinateur (64 bits) gardent environ 16 chiffres. Entre deux étoiles (4e16 m), il
## ne reste donc que quelques mètres de précision : impossible de se poser ou de tourner autour d'une
## planète si l'on compte toujours depuis la maison. Comme les vrais navigateurs de l'espace, chaque
## système d'étoile a donc SON repère, centré sur son étoile principale, et qui avance avec elle.
## Le vaisseau compte toujours sa position dans le repère du système où il se trouve : ses nombres
## restent petits et précis, même à 4 années-lumière de chez lui.
##
## Les étoiles bougent les unes par rapport aux autres (Alpha du Centaure vient vers nous à 22 km/s) :
## passer d'un repère à l'autre est donc une vraie TRANSFORMATION DE LORENTZ (relativité restreinte)
## sur la position, l'heure ET la vitesse du vaisseau. Chaque repère a sa propre horloge (« temps de
## l'univers » du vaisseau = l'heure de son repère) ; l'heure de la maison se retrouve à tout moment.
##
## Le repère de la maison, c'est celui de la physique depuis le début : centré sur la planète. Depuis
## l'étape « grandes distances », la planète tourne autour du Soleil, et le Soleil autour de son étoile
## compagne (systeme_solaire.gd) : le repère de la maison tombe avec la planète. Les transformations de
## Lorentz vers les autres systèmes passent donc par le repère « B » (centre de masse du Soleil et de la
## compagne), qui, lui, ne bouge pas. Les autres systèmes sont placés à leur vraie direction dans le ciel
## (catalogue Hipparcos/Gaia), à leur vraie distance, avec leur vraie vitesse (vue de B).
##
## Le vaisseau change de repère quand il est nettement plus près d'un autre système (à mi-chemin, en
## plein vide : rien ne change pour lui, sauf ses nombres et la gravité qu'il sent).

const Etoiles = preload("res://scripts/lumiere/etoiles.gd")
const LumiereJeu = preload("res://scripts/lumiere_jeu.gd")
const SystemeSolaire = preload("res://scripts/physique/systeme_solaire.gd")
const Planetes = preload("res://scripts/galaxie/planetes.gd")
const Galaxie = preload("res://scripts/galaxie/galaxie.gd")
const Asteroides = preload("res://scripts/galaxie/asteroides.gd")

const C := 299792458.0                   # m/s
const UA := 1.495978707e11               # m
const PARSEC := 3.0856775814913673e16    # m
const ANNEE_LUMIERE := 9.4607304725808e15   # m
const GM_SOLEIL := 1.32712440018e20      # m³/s²
const RAYON_SOLEIL := 6.957e8            # m
## Vitesse sur le ciel (m/s) d'une étoile à 1 pc qui avance de 1 millième de seconde d'arc par an.
const M_S_PAR_MAS_PC := 4.740470446
## On change de repère quand un autre système est à moins de 0,8 fois la distance du système actuel
## (pas d'aller-retour sans fin à mi-chemin).
const HYSTERESIS := 0.8
## Magnitude « effacée » d'une étoile du catalogue qu'on dessine autrement (log10 des lux).
const LUX_EFFACE := -40.0

var systemes: Array = []     # chaque système : Dictionary (voir _systeme)
var courant := 0             # système où se trouve le vaisseau (0 = la maison)
var changements := 0         # nombre de changements de repère (tests, affichage)
var arbres_actifs := true    # paramètres du jeu (11/12/2026) : faux = pas de troncs à toucher (forêts coupées)
## Gravité de la maison (planète, sa lune, le Soleil…), gardée pendant que le vaisseau est ailleurs.
var _maison := {}
var _angle_depart := 0.0     # angle de la planète (rotation) au départ de la maison
var _t_depart := 0.0         # heure de la maison au départ
var _omega_maison := 0.0
## Catalogue d'étoiles (ciel) : les étoiles de nos systèmes, à redessiner selon où l'on est.
var _yale: Array = []        # {systeme, etoile, indice, donnee (Color d'origine), m0, d0}
var _compagne_maison := {}
## Galaxie (étape 4) : le ciel vient de la galaxie (ciel_jeu.gd) : ne plus toucher aux étoiles de Yale.
var ciel_galaxie := false
## Grandes distances : le Soleil, la compagne et la planète bougent (repère B, voir systeme_solaire.gd).
var solaire = SystemeSolaire.new()


func _init() -> void:
	# --- La maison : la planète, le Soleil à 1 UA, l'étoile compagne à 5 UA (comme lumiere_jeu.gd).
	var p_soleil: PackedFloat64Array = LumiereJeu._loin(LumiereJeu.VERS_SOLEIL, UA)
	var p_compagne: PackedFloat64Array = LumiereJeu._loin(LumiereJeu.VERS_COMPAGNE, LumiereJeu.DISTANCE_COMPAGNE * UA)
	solaire.configurer(p_soleil, p_compagne, 0.69)
	var maison := _systeme("Soleil", true, PackedFloat64Array([0.0, 0.0, 0.0]), PackedFloat64Array([0.0, 0.0, 0.0]))
	maison["etoiles"] = [
		_etoile("Soleil", 1.0, 1.0, 5772.0, p_soleil),
		_etoile("Compagne", 0.69, 0.70, 4400.0, p_compagne),
	]
	maison["lumiere_soleil"] = 0
	maison["lumiere_compagne"] = 1
	systemes.append(maison)

	# --- Alpha du Centaure A et B (catalogue Hipparcos révisé, Gaia ; Kervella et al. 2016-2017).
	#     Ascension droite 14 h 39 min 36,5 s, déclinaison −60° 50′ 02″, parallaxe 747,1 mas (4,37 al),
	#     mouvement propre −3 679 / +474 mas/an, vitesse radiale −22,4 km/s (elle vient vers nous).
	var s_b: PackedFloat64Array = solaire.soleil(0.0)
	var vs_b: PackedFloat64Array = solaire.vitesse_soleil(0.0)
	var a := _depuis_catalogue(s_b, vs_b, 219.9021, -60.8340, 747.1, -3679.25, 473.67, -22.4)
	var alpha := _systeme("Alpha du Centaure", false, a[0], a[1])
	# A au centre du repère ; B à 13 UA (les deux tournent l'un autour de l'autre en 80 ans : ici immobiles).
	var e: PackedFloat64Array = a[2]
	var nord: PackedFloat64Array = a[3]
	var p_b := PackedFloat64Array([(0.6 * e[0] + 0.8 * nord[0]) * 13.0 * UA, (0.6 * e[1] + 0.8 * nord[1]) * 13.0 * UA,
		(0.6 * e[2] + 0.8 * nord[2]) * 13.0 * UA])
	alpha["etoiles"] = [
		_etoile("Alpha du Centaure A", 1.0788, 1.2175, 5790.0, PackedFloat64Array([0.0, 0.0, 0.0])),
		_etoile("Alpha du Centaure B", 0.9092, 0.8591, 5260.0, p_b),
	]
	alpha["etoiles"][0]["catalogue"] = [219.9021, -60.8340, -0.01]   # ad, dec, magnitude vue de la Terre
	alpha["etoiles"][1]["catalogue"] = [219.8961, -60.8375, 1.33]
	alpha["lumiere_soleil"] = 0      # A ressemble au Soleil (5 790 K) : elle prend sa place pour la lumière
	alpha["lumiere_compagne"] = 1
	systemes.append(alpha)

	# --- Proxima du Centaure (naine rouge, 3 042 K) : 14 h 29 min 43 s, −62° 40′ 46″, 768,1 mas (4,25 al),
	#     mouvement propre −3 781 / +770 mas/an, vitesse radiale −22,2 km/s.
	var b := _depuis_catalogue(s_b, vs_b, 217.4290, -62.6795, 768.07, -3781.3, 769.8, -22.2)
	var proxima := _systeme("Proxima du Centaure", false, b[0], b[1])
	proxima["etoiles"] = [_etoile("Proxima du Centaure", 0.1221, 0.1542, 3042.0, PackedFloat64Array([0.0, 0.0, 0.0]))]
	proxima["lumiere_soleil"] = -1   # le Soleil, au loin, reste dans son emplacement
	proxima["lumiere_compagne"] = 0
	systemes.append(proxima)

	# --- Einstein B : Gaia BH1, le trou noir connu le plus proche (El-Badry et al. 2023, Gaia DR3 ;
	#     masse : Nagarajan et al. 2023, ESPRESSO). 17 h 28 min 41,1 s, −0° 34′ 52″, parallaxe 2,09 mas
	#     (1 560 al), mouvement propre −7,70 / −25,85 mas/an, vitesse radiale du système ≈ 46,6 km/s.
	#     Un trou noir de 9,27 Soleils, éteint (rien ne tombe dedans), et une étoile jumelle du Soleil
	#     (0,93 Soleil, 5 850 K) qui tourne autour de lui en 185 jours, à 1,4 UA (ici immobile).
	var c := _depuis_catalogue(s_b, vs_b, 262.171236, -0.581001, 2.09, -7.70, -25.85, 46.6)
	var bh := _systeme("Gaia BH1", false, c[0], c[1])
	var trou := _etoile("Gaia BH1 (trou noir)", 9.27, 0.0, 0.0, PackedFloat64Array([0.0, 0.0, 0.0]))
	trou["trou_noir"] = true
	# son « rayon » : l'horizon, en coordonnées isotropes (celles de la physique) : G·M / (2c²)
	trou["rayon"] = float(trou["gm"]) / (2.0 * C * C)
	var e3: PackedFloat64Array = c[2]
	bh["etoiles"] = [trou, _etoile("Gaia BH1 étoile", 0.93, 0.99, 5850.0,
		PackedFloat64Array([e3[0] * 1.40 * UA, e3[1] * 1.40 * UA, e3[2] * 1.40 * UA]))]
	bh["lumiere_soleil"] = 1     # l'étoile jumelle du Soleil prend sa place pour la lumière
	bh["lumiere_compagne"] = -1  # notre Soleil, au loin (invisible à l'œil nu d'ici), dans l'autre
	systemes.append(bh)


static func _systeme(nom: String, maison: bool, o: PackedFloat64Array, v: PackedFloat64Array) -> Dictionary:
	var vl := sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2])
	var n := PackedFloat64Array([1.0, 0.0, 0.0])
	if vl > 0.0:
		n = PackedFloat64Array([v[0] / vl, v[1] / vl, v[2] / vl])
	return {"nom": nom, "maison": maison, "o": o, "v": v, "vitesse": vl, "n": n,
		"gamma": 1.0 / sqrt(1.0 - (vl / C) * (vl / C)), "etoiles": []}


static func _etoile(nom: String, masse_soleils: float, rayon_soleils: float, temperature: float, p: PackedFloat64Array) -> Dictionary:
	return {"nom": nom, "gm": GM_SOLEIL * masse_soleils, "rayon": RAYON_SOLEIL * rayon_soleils,
		"temperature": temperature, "p": p}


## Direction du ciel (même convention que etoiles.gd), en 64 bits.
static func _direction(ad_deg: float, dec_deg: float) -> PackedFloat64Array:
	var ad := deg_to_rad(ad_deg)
	var dec := deg_to_rad(dec_deg)
	return PackedFloat64Array([cos(dec) * cos(ad), sin(dec), -cos(dec) * sin(ad)])


## Position (repère B, au temps 0) et vitesse (vue de B) d'une étoile à partir du catalogue (positions et
## vitesses comptées depuis le Soleil) : [position, vitesse, direction « est », direction « nord »].
static func _depuis_catalogue(p_soleil: PackedFloat64Array, v_soleil: PackedFloat64Array, ad_deg: float, dec_deg: float, parallaxe_mas: float,
		pm_ad_mas: float, pm_dec_mas: float, vr_km_s: float) -> Array:
	var d_pc := 1000.0 / parallaxe_mas
	var n := _direction(ad_deg, dec_deg)
	var ad := deg_to_rad(ad_deg)
	var dec := deg_to_rad(dec_deg)
	var est := PackedFloat64Array([-sin(ad), 0.0, -cos(ad)])
	var nord := PackedFloat64Array([-sin(dec) * cos(ad), cos(dec), sin(dec) * sin(ad)])
	var ve := M_S_PAR_MAS_PC * pm_ad_mas * d_pc
	var vn := M_S_PAR_MAS_PC * pm_dec_mas * d_pc
	var vr := vr_km_s * 1000.0
	var o := PackedFloat64Array()
	var v := PackedFloat64Array()
	for k in 3:
		o.append(p_soleil[k] + n[k] * d_pc * PARSEC)
		v.append(v_soleil[k] + vr * n[k] + ve * est[k] + vn * nord[k])
	return [o, v, est, nord]


# =====================================================================
# TRANSFORMATIONS DE LORENTZ (repère d'un système ↔ repère de la maison)
# =====================================================================
## Un événement (heure t, position x) du système i → [heure, position] dans le repère B (centre de
## masse du Soleil et de la compagne, immobile). Le repère i avance à la vitesse V (vue de B) ; son centre
## était en o à l'heure 0 de B. Pour la maison (i = 0) : simple décalage de la position de la planète.
func vers_b(i: int, t: float, x: PackedFloat64Array) -> Array:
	var s: Dictionary = systemes[i]
	if s["maison"]:
		return [t, solaire.vers_b(t, x)]
	var g: float = s["gamma"]
	var b: float = s["vitesse"]
	var n: PackedFloat64Array = s["n"]
	var o: PackedFloat64Array = s["o"]
	var xn := x[0] * n[0] + x[1] * n[1] + x[2] * n[2]
	var t_m := g * (t + b * xn / (C * C))
	var k := (g - 1.0) * xn + g * b * t
	return [t_m, PackedFloat64Array([o[0] + x[0] + k * n[0], o[1] + x[1] + k * n[1], o[2] + x[2] + k * n[2]])]


## L'inverse : un événement de B → [heure, position] dans le repère du système i.
func depuis_b(i: int, t_m: float, x_m: PackedFloat64Array) -> Array:
	var s: Dictionary = systemes[i]
	if s["maison"]:
		return [t_m, solaire.depuis_b(t_m, x_m)]
	var g: float = s["gamma"]
	var b: float = s["vitesse"]
	var n: PackedFloat64Array = s["n"]
	var o: PackedFloat64Array = s["o"]
	var dx := PackedFloat64Array([x_m[0] - o[0], x_m[1] - o[1], x_m[2] - o[2]])
	var xn := dx[0] * n[0] + dx[1] * n[1] + dx[2] * n[2]
	var t := g * (t_m - b * xn / (C * C))
	var k := (g - 1.0) * xn - g * b * t_m
	return [t, PackedFloat64Array([dx[0] + k * n[0], dx[1] + k * n[1], dx[2] + k * n[2]])]


## Un événement du système i → [heure, position] dans le repère de la maison (centré sur la planète).
## systeme = vrai : x est déjà dans le repère du système (étoile au centre), même si l'on compte depuis une planète.
func vers_maison(i: int, t: float, x: PackedFloat64Array, systeme := false) -> Array:
	if systemes[i]["maison"]:
		return [t, lune_vers_planete(t, x) if sur_lune else x.duplicate()]
	if i == courant and planete_ici >= 0 and not systeme:
		x = planete_vers_sys(t, x)
	var e := vers_b(i, t, x)
	return [e[0], solaire.depuis_b(float(e[0]), e[1])]


## L'inverse : un événement de la maison → [heure, position] dans le repère du système i.
func depuis_maison(i: int, t_m: float, x_m: PackedFloat64Array) -> Array:
	if systemes[i]["maison"]:
		return [t_m, planete_vers_lune(t_m, x_m) if sur_lune else x_m.duplicate()]
	var r := depuis_b(i, t_m, solaire.vers_b(t_m, x_m))
	if i == courant and planete_ici >= 0:
		r[1] = sys_vers_planete(float(r[0]), r[1])
	return r


## Vitesse propre u (m/s du pilote, u = γv) du système i → vue de la maison à l'heure t_m de la maison.
## Ce sont les 3 dernières composantes de la « quadrivitesse » (cU⁰, u), U⁰ = √(1 + u²/c²) : elle se
## transforme comme un événement (vers B) ; puis on retire la vitesse de la planète (30 km/s).
func vitesse_vers_maison(i: int, u: PackedFloat64Array, t_m := 0.0) -> PackedFloat64Array:
	if systemes[i]["maison"]:
		return _propre_lune(u, t_m, 1.0) if sur_lune else u.duplicate()
	if i == courant and planete_ici >= 0:
		u = _propre_planete(u, t_m / float(systemes[i]["gamma"]), 1.0)
	return _propre_vers_planete(_booster(i, u, 1.0), t_m, -1.0)


func vitesse_depuis_maison(i: int, u: PackedFloat64Array, t_m := 0.0) -> PackedFloat64Array:
	if systemes[i]["maison"]:
		return _propre_lune(u, t_m, -1.0) if sur_lune else u.duplicate()
	var w := _booster(i, _propre_vers_planete(u, t_m, 1.0), -1.0)
	if i == courant and planete_ici >= 0:
		w = _propre_planete(w, t_m / float(systemes[i]["gamma"]), -1.0)
	return w


## Vitesse propre : ajoute (sens +1, planète → B) ou retire (−1, B → planète) la vitesse de la planète.
func _propre_vers_planete(u: PackedFloat64Array, t_m: float, sens: float) -> PackedFloat64Array:
	var u0 := sqrt(1.0 + (u[0] * u[0] + u[1] * u[1] + u[2] * u[2]) / (C * C))
	var vp := solaire.vitesse_planete(t_m)
	var w := PackedFloat64Array([u[0] / u0 + sens * vp[0], u[1] / u0 + sens * vp[1], u[2] / u0 + sens * vp[2]])
	var w2 := (w[0] * w[0] + w[1] * w[1] + w[2] * w[2]) / (C * C)
	var g := 1.0 / sqrt(maxf(1.0 - w2, 1e-30))
	return PackedFloat64Array([w[0] * g, w[1] * g, w[2] * g])


func _booster(i: int, u: PackedFloat64Array, sens: float) -> PackedFloat64Array:
	var s: Dictionary = systemes[i]
	if s["maison"]:
		return u.duplicate()
	var g: float = s["gamma"]
	var b: float = s["vitesse"] * sens
	var n: PackedFloat64Array = s["n"]
	var u0 := sqrt(1.0 + (u[0] * u[0] + u[1] * u[1] + u[2] * u[2]) / (C * C))
	var un := u[0] * n[0] + u[1] * n[1] + u[2] * n[2]
	var k := (g - 1.0) * un + g * b * u0
	return PackedFloat64Array([u[0] + k * n[0], u[1] + k * n[1], u[2] + k * n[2]])


## Vraie position (repère de la maison) de l'étoile e du système i à l'heure t_m de la maison.
func position_etoile_maison(i: int, e: int, t_m: float) -> PackedFloat64Array:
	var s: Dictionary = systemes[i]
	var p: PackedFloat64Array = s["etoiles"][e]["p"]
	if s["maison"]:
		return solaire.soleil_vu(t_m) if e == 0 else solaire.compagne_vue(t_m)
	var n: PackedFloat64Array = s["n"]
	var xn := p[0] * n[0] + p[1] * n[1] + p[2] * n[2]
	# heure de l'étoile (dans son repère) qui correspond à l'heure t_m de la maison, là où elle est
	var t: float = t_m / float(s["gamma"]) - float(s["vitesse"]) * xn / (C * C)
	return vers_maison(i, t, p, true)[1]


## Position de l'étoile e du système i dans le repère de ce système, à l'heure t de ce système.
## Chez nous, le Soleil et la compagne bougent (vus de la planète) ; ailleurs, les étoiles sont immobiles.
func position_etoile(i: int, e: int, t: float) -> PackedFloat64Array:
	if systemes[i]["maison"]:
		var p := position_etoile_maison(i, e, t)
		return planete_vers_lune(t, p) if sur_lune else p
	if i == courant and planete_ici >= 0:
		return sys_vers_planete(t, systemes[i]["etoiles"][e]["p"])
	return systemes[i]["etoiles"][e]["p"]


## Centre du système i (son étoile principale) à l'heure t_m de la maison (repère de la maison).
## Pour la maison : la planète (le centre du repère).
func centre_maison(i: int, t_m: float) -> PackedFloat64Array:
	var s: Dictionary = systemes[i]
	if s["maison"]:
		return PackedFloat64Array([0.0, 0.0, 0.0])
	var o: PackedFloat64Array = s["o"]
	var v: PackedFloat64Array = s["v"]
	return solaire.depuis_b(t_m, PackedFloat64Array([o[0] + v[0] * t_m, o[1] + v[1] * t_m, o[2] + v[2] * t_m]))


# =====================================================================
# LE VAISSEAU
# =====================================================================
## À appeler une fois, quand la gravité de la maison est prête (planète, lune) : ajoute celle du
## Soleil et de l'étoile compagne. Le repère de la maison suit la planète, qui tombe elle aussi vers
## elles : on retire donc leur attraction sur la planète (« terme indirect », comme pour la lune). Il
## reste leur marée (minuscule près de la planète) et, loin d'elle, leur vraie attraction.
## Grandes distances : le Soleil et la compagne bougent (vus de la planète, qui tourne autour du Soleil) :
## leur position est recalculée à chaque pas, comme celle de la lune.
func preparer(v) -> void:
	var ets: Array = systemes[0]["etoiles"]
	for k in ets.size():
		var e: Dictionary = ets[k]
		var f: Callable = solaire.soleil_vu if k == 0 else solaire.compagne_vue
		var p: PackedFloat64Array = f.call(v.temps_univers)
		v.autres_astres.append({"nom": e["nom"], "gm": e["gm"], "x": p[0], "y": p[1], "z": p[2], "indirect": true,
			"position": f, "rayon": e["rayon"]})
	courant = 0


func nom_courant() -> String:
	var pv := planete_visitee()
	if not pv.is_empty():
		return String(pv["nom"])
	return String(systemes[courant]["nom"]) + (" (repère de la lune)" if sur_lune else "")


func a_la_maison() -> bool:
	return courant == 0


## Événement actuel du vaisseau dans le repère de la maison : [heure, position].
func evenement_maison(v) -> Array:
	return vers_maison(courant, v.temps_univers, PackedFloat64Array([v.px, v.py, v.pz]))


## Heure de la maison (s) pour le vaisseau maintenant.
func heure_maison(v) -> float:
	return float(evenement_maison(v)[0])


## Vitesse du vaisseau vue de la maison (m/s, toujours < C).
func vitesse_maison(v) -> PackedFloat64Array:
	v.gamma()   # met la vitesse propre à jour si quelqu'un a écrit vx à la main
	var u := vitesse_vers_maison(courant, PackedFloat64Array([v.ux, v.uy, v.uz]), heure_maison(v))
	var g := sqrt(1.0 + (u[0] * u[0] + u[1] * u[1] + u[2] * u[2]) / (C * C))
	return PackedFloat64Array([u[0] / g, u[1] / g, u[2] / g])


## Angle de rotation de la planète de la maison à l'heure t_m de la maison.
func angle_planete_maison(v, t_m: float) -> float:
	if a_la_maison():
		if sur_lune:
			return fposmod(float(_avant_lune["angle_planete"]) + float(_avant_lune["omega_planete"]) * (t_m - float(_avant_lune["t"])), TAU)
		return v.angle_planete
	return fposmod(_angle_depart + _omega_maison * (t_m - _t_depart), TAU)


## Étoile la plus proche du système actuel : [nom, distance au centre (m), rayon (m)].
func etoile_proche(v) -> Array:
	var meilleure := []
	var ets: Array = systemes[courant]["etoiles"]
	for k in ets.size():
		var e: Dictionary = ets[k]
		var p := position_etoile(courant, k, v.temps_univers)
		var d := sqrt((v.px - p[0]) ** 2 + (v.py - p[1]) ** 2 + (v.pz - p[2]) ** 2)
		if meilleure.is_empty() or d < float(meilleure[1]):
			meilleure = [e["nom"], d, e["rayon"], e.get("trou_noir", false)]
	return meilleure


## À chaque image : le vaisseau entre-t-il dans une étoile ? Est-il plus près d'un autre système ?
## Renvoie vrai si le repère a changé.
func verifier(v) -> bool:
	var ici := planete_ici
	verifier_planetes(v)
	if planete_ici != ici:
		return true
	if a_la_maison() and lune_orbite != null and not v.ecrase:
		if sur_lune:
			if v.distance_centre() > SORTIE_LUNE * rayon_soi:
				sortir_lune(v)
		else:
			var pl: PackedFloat64Array = lune_orbite.position(v.temps_univers)
			if sqrt((v.px - pl[0]) ** 2 + (v.py - pl[1]) ** 2 + (v.pz - pl[2]) ** 2) < rayon_soi:
				entrer_lune(v)
	var proche := etoile_proche(v)
	if not proche.is_empty() and float(proche[1]) < float(proche[2]) and not v.ecrase:
		v.ecrase = true   # dans une étoile : brûlé (dans un trou noir : passé l'horizon)
		v.vitesse_impact = v.vitesse()
		if proche.size() > 3 and proche[3]:
			v.avale = true
	var ev := evenement_maison(v)
	var t_m: float = ev[0]
	var x_m: PackedFloat64Array = ev[1]
	var d_courant := _distance_systeme(courant, t_m, x_m)
	var meilleur := courant
	var d_meilleur := d_courant
	for i in systemes.size():
		var d := _distance_systeme(i, t_m, x_m)
		if d < d_meilleur:
			meilleur = i
			d_meilleur = d
	if meilleur != courant and d_meilleur < HYSTERESIS * d_courant:
		passer(v, meilleur)
		return true
	return false


func _distance_systeme(i: int, t_m: float, x_m: PackedFloat64Array) -> float:
	var c := centre_maison(i, t_m)
	return sqrt((x_m[0] - c[0]) ** 2 + (x_m[1] - c[1]) ** 2 + (x_m[2] - c[2]) ** 2)


## Fait passer le vaisseau dans le repère du système j : position, heure et vitesse transformées
## (Lorentz), gravité de ce système. L'horloge du pilote, l'orientation et la rotation ne changent pas.
func passer(v, j: int) -> void:
	if j == courant:
		return
	if sur_lune:
		sortir_lune(v)
	if planete_ici >= 0:
		sortir_planete(v)
	var ev := evenement_maison(v)
	var t_m: float = ev[0]
	var u_m := vitesse_vers_maison(courant, PackedFloat64Array([v.ux, v.uy, v.uz]), t_m)
	if a_la_maison():
		_maison = {"gm": v.gm, "rayon_planete": v.rayon_planete, "relief": v.relief, "omega_planete": v.omega_planete, "atmosphere": v.atmosphere,
			"autres_astres": v.autres_astres}
		_angle_depart = v.angle_planete
		_omega_maison = v.omega_planete
		_t_depart = t_m
	var ev_j := depuis_maison(j, t_m, ev[1])
	var p: PackedFloat64Array = ev_j[1]
	var u := vitesse_depuis_maison(j, u_m, t_m)
	v.px = p[0]
	v.py = p[1]
	v.pz = p[2]
	v.ux = u[0]
	v.uy = u[1]
	v.uz = u[2]
	v._ecrire_vitesse()
	v.temps_univers = float(ev_j[0])
	v._touchait.clear()
	v._accroches.clear()
	courant = j
	changements += 1
	_regler_gravite(v, t_m)


func _regler_gravite(v, t_m: float) -> void:
	if a_la_maison():
		if not _maison.is_empty():
			v.gm = _maison["gm"]
			v.rayon_planete = _maison["rayon_planete"]
			v.relief = _maison["relief"]
			v.eau_locale = Callable()
			v.arbres_locaux = Callable()
			v.omega_planete = _maison["omega_planete"]
			v.atmosphere = _maison.get("atmosphere")
			v.autres_astres = _maison["autres_astres"]
			v.angle_planete = fposmod(_angle_depart + _omega_maison * (t_m - _t_depart), TAU)
		return
	# Ailleurs : l'étoile principale au centre, les autres étoiles immobiles autour (pas de sol).
	var etoiles: Array = systemes[courant]["etoiles"]
	v.gm = etoiles[0]["gm"]
	v.rayon_planete = 0.0
	v.relief = Callable()
	v.eau_locale = Callable()
	v.arbres_locaux = Callable()
	v.omega_planete = 0.0
	v.atmosphere = null
	v.angle_planete = 0.0
	var autres := []
	for k in range(1, etoiles.size()):
		var p: PackedFloat64Array = etoiles[k]["p"]
		autres.append({"nom": etoiles[k]["nom"], "gm": etoiles[k]["gm"], "x": p[0], "y": p[1], "z": p[2]})
	v.autres_astres = autres


## Einstein C : arrivée par un trou de ver dans le système j, à la position p avec la vitesse propre u
## (déjà dans le repère de j). Pas de transformation de Lorentz : la bouche d'arrivée est immobile dans
## son système, le vaisseau en sort avec la vitesse qu'il a par rapport à elle. Même heure de l'univers.
func sauter(v, j: int, p: PackedFloat64Array, u: PackedFloat64Array) -> void:
	if sur_lune:
		sortir_lune(v)
	if planete_ici >= 0:
		sortir_planete(v)
	if a_la_maison() and j != 0:
		_maison = {"gm": v.gm, "rayon_planete": v.rayon_planete, "relief": v.relief, "omega_planete": v.omega_planete, "atmosphere": v.atmosphere,
			"autres_astres": v.autres_astres}
		_angle_depart = v.angle_planete
		_omega_maison = v.omega_planete
		_t_depart = heure_maison(v)
	courant = j
	v.px = p[0]
	v.py = p[1]
	v.pz = p[2]
	v.ux = u[0]
	v.uy = u[1]
	v.uz = u[2]
	v._ecrire_vitesse()
	v._touchait.clear()
	v._accroches.clear()
	changements += 1
	_regler_gravite(v, heure_maison(v))


## Retour immédiat à la maison (touche « remettre en orbite ») : gravité de la maison remise.
func revenir_maison(v) -> void:
	if sur_lune:
		sortir_lune(v)
	if planete_ici >= 0:
		sortir_planete(v)
	if a_la_maison():
		return
	courant = 0
	_regler_gravite(v, _t_depart)


# =====================================================================
# LA LUMIÈRE (système de lumière du jeu)
# =====================================================================
## Place les deux étoiles éclairantes du système de lumière (emplacements « Soleil » et « compagne »)
## selon le système où l'on est, et redessine dans le ciel les étoiles de nos systèmes qui n'y sont pas,
## à leur vraie direction et à leur vrai éclat vus d'où l'on est. oeil_m = l'œil dans le repère de la
## maison (64 bits), t_m = heure de la maison.
func regler_lumiere(lumiere, oeil_m: PackedFloat64Array, t_m: float, oeil_dessin := PackedFloat64Array()) -> void:
	if _compagne_maison.is_empty():
		_compagne_maison = {"position": lumiere.compagne.position, "rayon": lumiere.compagne.rayon,
			"temperature": lumiere.compagne.temperature, "nom": lumiere.compagne.nom}
		_trouver_catalogue(lumiere)
	var s: Dictionary = systemes[courant]
	var dans_emplacement := {}
	# emplacement « Soleil » : la lumière y est celle du Soleil (même éclat par m² de surface). Une
	# étoile plus grande y est mise plus loin (même taille et même éclairement vus de l'œil).
	var i_s: int = s["lumiere_soleil"]
	var i_c: int = s["lumiere_compagne"]
	lumiere.soleil.facteur_eclat = 1.0
	lumiere.soleil.couleur_vue = lumiere.soleil.COULEUR
	if oeil_dessin.size() == 3 and not s["maison"]:
		# Étape 3 des planètes : sur une de ses planètes, l'étoile principale prend l'emplacement « Soleil »
		# (c'est lui qui éclaire l'air et fait le ciel), avec son éclat de surface et sa couleur à elle.
		var ets: Array = s["etoiles"]
		i_s = 0 if not ets[0].get("trou_noir", false) else -1
		i_c = 1 if ets.size() > 1 and not ets[1].get("trou_noir", false) else -1
		if i_s == 0:
			var t0 := maxf(float(ets[0]["temperature"]), 1000.0)
			lumiere.soleil.facteur_eclat = pow(t0 / 5772.0, 4.0) * Etoiles.efficacite(t0) / Etoiles.efficacite(5772.0)
			var cn := Etoiles.corps_noir(t0)
			var cs := Etoiles.corps_noir(5772.0)
			var k: Color = lumiere.soleil.COULEUR
			var w := Vector3(cn.r / cs.r * k.r, cn.g / cs.g * k.g, cn.b / cs.b * k.b)
			w /= w.dot(Vector3(0.2126, 0.7152, 0.0722))
			lumiere.soleil.couleur_vue = Color(w.x, w.y, w.z)
	if i_s < 0:
		lumiere.soleil.position = position_etoile_maison(0, 0, t_m)
	else:
		var e: Dictionary = s["etoiles"][i_s]
		var p := position_etoile_maison(courant, i_s, t_m)
		var k: float = RAYON_SOLEIL / float(e["rayon"])
		lumiere.soleil.position = PackedFloat64Array([oeil_m[0] + (p[0] - oeil_m[0]) * k,
			oeil_m[1] + (p[1] - oeil_m[1]) * k, oeil_m[2] + (p[2] - oeil_m[2]) * k])
		dans_emplacement[str(courant) + ":" + str(i_s)] = true
	if i_c < 0:
		# pas de seconde étoile ici : notre Soleil, à sa vraie place (de très loin, un point très faible)
		lumiere.compagne.position = position_etoile_maison(0, 0, t_m)
		lumiere.compagne.rayon = RAYON_SOLEIL
		lumiere.compagne.temperature = 5772.0
		lumiere.compagne.nom = "Soleil"
	elif s["maison"]:
		lumiere.compagne.position = position_etoile_maison(0, 1, t_m)
		lumiere.compagne.rayon = _compagne_maison["rayon"]
		lumiere.compagne.temperature = _compagne_maison["temperature"]
		lumiere.compagne.nom = _compagne_maison["nom"]
	else:
		var e2: Dictionary = s["etoiles"][i_c]
		lumiere.compagne.position = position_etoile_maison(courant, i_c, t_m)
		lumiere.compagne.rayon = e2["rayon"]
		lumiere.compagne.temperature = e2["temperature"]
		lumiere.compagne.nom = e2["nom"]
		dans_emplacement[str(courant) + ":" + str(i_c)] = true
	# Étape 3 des planètes : sur une planète d'une autre étoile, le dessin est centré sur ELLE (oeil_dessin =
	# l'œil vu de son centre, axes de la maison) : les étoiles éclairantes sont placées pareil autour de l'œil.
	if oeil_dessin.size() == 3:
		for astre in [lumiere.soleil, lumiere.compagne]:
			var q: PackedFloat64Array = astre.position
			astre.position = PackedFloat64Array([oeil_dessin[0] + (q[0] - oeil_m[0]), oeil_dessin[1] + (q[1] - oeil_m[1]),
				oeil_dessin[2] + (q[2] - oeil_m[2])])
	# étoiles du catalogue (ciel) qui appartiennent à nos systèmes
	if lumiere.noeud_etoiles == null or ciel_galaxie:
		return
	var mm: MultiMesh = lumiere.noeud_etoiles.multimesh
	for y in _yale:
		var cle := str(y["systeme"]) + ":" + str(y["etoile"])
		var donnee: Color = y["donnee"]
		if dans_emplacement.has(cle):
			y["lg"] = LUX_EFFACE
			mm.set_instance_custom_data(y["indice"], Color(LUX_EFFACE, donnee.g, 0.0, 0.0))
			continue
		var p := position_etoile_maison(y["systeme"], y["etoile"], t_m)
		var dx := p[0] - oeil_m[0]
		var dy := p[1] - oeil_m[1]
		var dz := p[2] - oeil_m[2]
		var d := sqrt(dx * dx + dy * dy + dz * dz)
		# éclat : 1/distance² (magnitude + 5 log10(d / d0))
		var lg: float = donnee.r - 2.0 * log(d / float(y["d0"])) / log(10.0)
		y["lg"] = lg
		mm.set_instance_transform(y["indice"], Transform3D(Basis.IDENTITY, Vector3(dx / d, dy / d, dz / d)))
		mm.set_instance_custom_data(y["indice"], Color(lg, donnee.g, 0.0, 0.0))


## Retrouve dans le catalogue de Yale les étoiles de nos systèmes (la plus brillante près de la bonne place).
func _trouver_catalogue(lumiere) -> void:
	_yale.clear()
	var cat = lumiere.etoiles
	if lumiere.noeud_etoiles == null or cat.nombre == 0:
		return
	var pris := {}
	for i in systemes.size():
		var ets: Array = systemes[i]["etoiles"]
		for k in ets.size():
			if not ets[k].has("catalogue"):
				continue
			var c: Array = ets[k]["catalogue"]
			var n := Etoiles.direction_ciel_degres(c[0], c[1])
			var trouve := -1
			var ecart := INF
			for j in cat.nombre:
				if pris.has(j) or cat.magnitude[j] > float(c[2]) + 1.0:
					continue
				var a := Etoiles.direction_ciel(cat.ascension[j], cat.declinaison[j]).angle_to(n)
				if a < deg_to_rad(0.2) and absf(cat.magnitude[j] - float(c[2])) < ecart:
					ecart = absf(cat.magnitude[j] - float(c[2]))
					trouve = j
			if trouve < 0:
				continue
			pris[trouve] = true
			var p := position_etoile_maison(i, k, 0.0)
			var s0: PackedFloat64Array = systemes[0]["etoiles"][0]["p"]
			var d0 := sqrt((p[0] - s0[0]) ** 2 + (p[1] - s0[1]) ** 2 + (p[2] - s0[2]) ** 2)
			# éclat (log10 des lux) et température, comme etoiles.gd les range dans le nœud du ciel
			var donnee := Color(log(Etoiles.lux(cat.magnitude[trouve])) / log(10.0),
				Etoiles.temperature(cat.couleur_bv[trouve]) / 10000.0, 0.0, 0.0)
			_yale.append({"systeme": i, "etoile": k, "indice": trouve, "donnee": donnee, "d0": d0, "lg": donnee.r})


# =====================================================================
# LA GALAXIE : LES ÉTOILES INVENTÉES DEVIENNENT DE VRAIS SYSTÈMES
# =====================================================================
## identifiant d'étoile de la galaxie → indice du système
var _systemes_galaxie := {}


## Fait de l'étoile e (fabriquée par galaxie.gd) un vrai système : son repère, sa gravité, sa lumière, comme
## Alpha du Centaure. Sa place et sa vitesse viennent de la galaxie (au temps 0 du vol), vues de B : la ligne
## droite suffit pour les durées d'un voyage (le tour de la galaxie prend 200 millions d'années). Une étoile double
## garde sa compagne à sa vraie séparation, dans une direction tirée de son identifiant. Renvoie l'indice.
func ajouter_etoile_galaxie(galaxie, e: Dictionary) -> int:
	var id := String(e["id"])
	if _systemes_galaxie.has(id):
		return _systemes_galaxie[id]
	var s_b: PackedFloat64Array = solaire.soleil(0.0)
	var vs_b: PackedFloat64Array = solaire.vitesse_soleil(0.0)
	var d: PackedFloat64Array = galaxie.vers_maison_m(e["p"])
	var ve: PackedFloat64Array = e["v"]
	var vm: PackedFloat64Array = galaxie.vitesse_maison
	var dv: PackedFloat64Array = galaxie.g_vers_ciel(PackedFloat64Array([ve[0] - vm[0], ve[1] - vm[1], ve[2] - vm[2]]))
	var o := PackedFloat64Array([s_b[0] + d[0], s_b[1] + d[1], s_b[2] + d[2]])
	# une vraie étoile qui est déjà un de nos systèmes (Alpha du Centaure A ou B, Proxima…) : ce système-là
	for i in systemes.size():
		var si: Dictionary = systemes[i]
		if si["maison"] or si.has("galaxie"):
			continue
		var oi: PackedFloat64Array = si["o"]
		if sqrt((oi[0] - o[0]) ** 2 + (oi[1] - o[1]) ** 2 + (oi[2] - o[2]) ** 2) < 0.05 * PARSEC:
			_systemes_galaxie[id] = i
			return i
	var v := PackedFloat64Array([vs_b[0] + dv[0] * 1000.0, vs_b[1] + dv[1] * 1000.0, vs_b[2] + dv[2] * 1000.0])
	var sys := _systeme(String(e["nom"]), false, o, v)
	sys["galaxie"] = id
	sys["planetes"] = Planetes.systeme(e, int(galaxie.graine))
	# astéroïdes et ceintures (06/12) : les gros astéroïdes se visitent comme des planètes (voir corps())
	var ast := Asteroides.du_systeme(e, sys["planetes"], int(galaxie.graine))
	sys["ceintures"] = ast["ceintures"]
	sys["asteroides"] = ast["asteroides"]
	sys["graine"] = int(galaxie.graine)
	var principale := _etoile_galaxie(String(e["nom"]) + " A" if e.has("compagnon") else String(e["nom"]), e,
		PackedFloat64Array([0.0, 0.0, 0.0]))
	sys["etoiles"] = [principale]
	# La lumière : l'emplacement « Soleil » du système de lumière a la couleur et l'éclat de surface du Soleil ;
	# l'emplacement « compagne » prend la vraie température et le vrai rayon de l'étoile. L'étoile principale
	# va donc dans l'emplacement « compagne », sauf si elle ressemble au Soleil (5 200 à 6 400 K) ; notre Soleil,
	# au loin, garde alors l'autre emplacement. Une compagne d'étoile double prend la place qui reste (si elle
	# ressemble au Soleil, ou si la principale y est déjà) ; sinon elle ne compte que pour la gravité.
	sys["lumiere_soleil"] = -1
	sys["lumiere_compagne"] = -1
	var libres := [0]
	if e.has("compagnon"):
		var c: Dictionary = e["compagnon"]
		var r := RandomNumberGenerator.new()
		r.seed = id.hash()
		var dir := Vector3(r.randfn(), r.randfn(), r.randfn()).normalized()
		var sep: float = float(c["separation_ua"]) * UA
		sys["etoiles"].append(_etoile_galaxie(String(e["nom"]) + " B", c, PackedFloat64Array([dir.x * sep, dir.y * sep, dir.z * sep])))
		libres.append(1)
	for k in libres:
		var et: Dictionary = sys["etoiles"][k]
		if et.get("trou_noir", false):
			continue   # un trou noir n'éclaire pas
		var t: float = et["temperature"]
		if t >= 5200.0 and t <= 6400.0 and sys["lumiere_soleil"] < 0:
			sys["lumiere_soleil"] = k
		elif sys["lumiere_compagne"] < 0:
			sys["lumiere_compagne"] = k
		elif sys["lumiere_soleil"] < 0 and t >= 5200.0 and t <= 6400.0:
			sys["lumiere_soleil"] = k
	systemes.append(sys)
	_systemes_galaxie[id] = systemes.size() - 1
	return systemes.size() - 1


static func _etoile_galaxie(nom: String, e: Dictionary, p: PackedFloat64Array) -> Dictionary:
	var et := _etoile(nom, float(e["masse"]), float(e["rayon"]), float(e["temperature"]), p)
	et["type"] = e["type"]
	et["luminosite"] = e["luminosite"]
	if e.get("trou_noir", false):
		et["trou_noir"] = true
		et["rayon"] = float(et["gm"]) / (2.0 * C * C)   # l'horizon en coordonnées isotropes
		et["temperature"] = 0.0
	return et


## Les planètes de l'étoile où l'on est (étape 2 des planètes) : de loin, des points brillants dans le ciel,
## comme les vraies planètes vues de la Terre. Chacune renvoie la lumière de son étoile (boule mate, albédo,
## phase selon l'angle étoile-planète-œil), en 1/distance². oeil = l'œil dans le repère du système (m),
## t = son heure. Les places du ciel après la planète et la lune de la maison sont les leurs.
var lux_planetes := PackedFloat64Array()   # éclairement reçu de chaque planète (tests, affichage)
var directions_planetes := PackedVector3Array()
var lux_lunes := PackedFloat64Array()       # les lunes de la planète la plus proche
var lux_asteroides := PackedFloat64Array()  # les gros astéroïdes (s'il reste des places)


func regler_planetes(lumiere, oeil: PackedFloat64Array, t: float) -> void:
	if lumiere == null or lumiere.noeud_etoiles == null:
		return
	var mm: MultiMesh = lumiere.noeud_etoiles.multimesh
	var i0: int = lumiere.etoiles.nombre + 2
	var places: int = Etoiles.PLACES_EN_PLUS - 2
	var s: Dictionary = systemes[courant]
	var liste: Array = s.get("planetes", [])
	# les astres : toutes les planètes, puis les lunes de la planète la plus proche de l'œil
	var astres := []
	var plus_proche := -1
	var d_min := INF
	for k in liste.size():
		var c := Planetes.position(liste[k], t)
		astres.append([c, float(liste[k]["rayon"]) * Planetes.R_TERRE, float(liste[k]["albedo"])])
		var d := Vector3(c[0] - oeil[0], c[1] - oeil[1], c[2] - oeil[2]).length()
		if d < d_min:
			d_min = d
			plus_proche = k
	var n_pl := astres.size()
	if plus_proche >= 0:
		for l in liste[plus_proche].get("lunes", []):
			if astres.size() < places:
				astres.append([Planetes.position_lune(liste[plus_proche], l, t), float(l["rayon"]) * Planetes.R_TERRE, float(l["albedo"])])
	var n_lu := astres.size() - n_pl
	# les gros astéroïdes : des points de lumière (Vesta, la plus brillante, se voit à peine à l'œil nu)
	var ici := planete_ici
	var asts: Array = s.get("asteroides", [])
	for ka in asts.size():
		if astres.size() < places:
			if planete_ici == n_pl + ka:
				ici = astres.size()
			astres.append([Planetes.position(asts[ka], t), float(asts[ka]["rayon"]) * Planetes.R_TERRE, float(asts[ka]["albedo"])])
	if planete_ici >= n_pl and ici == planete_ici:
		ici = -1
	lux_planetes.resize(n_pl)
	directions_planetes.resize(n_pl)
	lux_lunes.resize(n_lu)
	lux_asteroides.resize(astres.size() - n_pl - n_lu)
	var etoile: Dictionary = s["etoiles"][0]
	var t_et := float(etoile["temperature"])
	# lux reçus à 1 UA de l'étoile (le Soleil : 126 600 lux), selon sa luminosité et sa couleur vue par l'œil
	var e_1ua := 1361.0 * 93.0 * float(etoile.get("luminosite", 1.0)) * Galaxie.efficacite(t_et) / Galaxie.efficacite(5772.0)
	for k in places:
		var lg := -40.0
		var dir := Vector3.BACK
		if k < astres.size():
			var c: PackedFloat64Array = astres[k][0]
			var rp: float = astres[k][1]
			var dv := Vector3(c[0] - oeil[0], c[1] - oeil[1], c[2] - oeil[2])
			var d := dv.length()
			var dc := sqrt(c[0] * c[0] + c[1] * c[1] + c[2] * c[2])
			var e := 0.0
			if d > rp and dc > 0.0:
				var vers_etoile := Vector3(-c[0], -c[1], -c[2]) / dc
				var alpha := vers_etoile.angle_to(-dv / d)
				var phase := (sin(alpha) + (PI - alpha) * cos(alpha)) / PI
				e = e_1ua * pow(UA / dc, 2.0) * (2.0 / 3.0) * float(astres[k][2]) * phase * pow(rp / d, 2.0)
			if k == ici:
				e = 0.0   # on y est : elle est dessinée en vrai
			if k < n_pl:
				lux_planetes[k] = e
				directions_planetes[k] = dv / d
			elif k < n_pl + n_lu:
				lux_lunes[k - n_pl] = e
			else:
				lux_asteroides[k - n_pl - n_lu] = e
			if e > 0.0:
				lg = log(e) / log(10.0)
				dir = dv / d
		mm.set_instance_transform(i0 + k, Transform3D(Basis.IDENTITY, dir))
		mm.set_instance_custom_data(i0 + k, Color(lg, t_et / 10000.0, 0.0, 0.0))


## Distance (m) d'un saut d'essai vers l'étoile principale du système i : là où elle chauffe autant que le Soleil
## chez nous (√L UA), jamais à moins de 30 de ses rayons ni de 50 000 km.
func distance_saut(i: int) -> float:
	var e: Dictionary = systemes[i]["etoiles"][0]
	return maxf(maxf(sqrt(float(e.get("luminosite", 1.0))) * UA, 30.0 * float(e["rayon"])), 5.0e7)


## Saut d'essai vers le système i (comme la touche M) : en orbite ronde autour de son étoile principale.
func aller_systeme(v, i: int) -> void:
	if planete_ici >= 0:
		sortir_planete(v)
	if courant != i:
		passer(v, i)
	v.placer_en_orbite(distance_saut(i))
	v.orientation = Quaternion(Vector3.UP, PI * 0.5)   # l'avant regarde vers l'étoile


# =====================================================================
# EINSTEIN B : LE TROU NOIR
# =====================================================================
## Indice du système de Gaia BH1.
func systeme_trou_noir() -> int:
	for i in systemes.size():
		for e in systemes[i]["etoiles"]:
			if e.get("trou_noir", false):
				return i
	return -1


## Saut d'essai (touche M), comme « remettre en orbite » : ce n'est pas un voyage (il faudrait
## 1 560 ans de l'univers, même à la vitesse de la lumière). Le vaisseau est posé en orbite circulaire
## autour de Gaia BH1, à la distance demandée (centre du trou noir), nez pointé vers lui.
func aller_trou_noir(v, distance_m: float) -> void:
	var j := systeme_trou_noir()
	if j < 0:
		return
	if courant != j:
		passer(v, j)
	v.placer_en_orbite(distance_m)
	v.orientation = Quaternion(Vector3.UP, PI * 0.5)   # l'avant (-Z) regarde vers -X : vers le trou noir


## Trou noir du système actuel : [indice de l'étoile, G·M] ou [] s'il n'y en a pas.
func trou_noir_courant() -> Array:
	var ets: Array = systemes[courant]["etoiles"]
	for k in ets.size():
		if ets[k].get("trou_noir", false):
			return [k, float(ets[k]["gm"])]
	return []


## Lumière courbée : donne au système de lumière la direction du trou noir vue de l'œil (repère de la
## maison, comme le ciel) et sa distance (rayon de Schwarzschild), ou coupe la lentille s'il n'y en a pas.
## oeil = l'œil dans le repère du système (physique).
func regler_lentille(lumiere, oeil: PackedFloat64Array) -> void:
	var t := trou_noir_courant()
	if t.is_empty():
		lumiere.regler_lentille(Vector3.ZERO, 0.0, 0.0)
		return
	var p: PackedFloat64Array = systemes[courant]["etoiles"][t[0]]["p"]
	var r := sqrt((oeil[0] - p[0]) ** 2 + (oeil[1] - p[1]) ** 2 + (oeil[2] - p[2]) ** 2)
	var m: float = float(t[1]) / (C * C)
	var r_s := r * (1.0 + 0.5 * m / r) ** 2   # isotrope → Schwarzschild
	# direction comptée dans le repère du système (nombres petits, donc précis) : les axes sont les mêmes
	# que ceux de la maison (l'écart d'aberration, 50 km/s, fait 0,01° : invisible)
	var d := Vector3(p[0] - oeil[0], p[1] - oeil[1], p[2] - oeil[2]).normalized()
	lumiere.regler_lentille(d, 2.0 * m, r_s)


# =====================================================================
# GRANDES DISTANCES : LE REPÈRE DE LA LUNE (pour s'y poser)
# =====================================================================
## Près de la lune, le vaisseau compte depuis le centre de la lune, avec des axes qui tournent avec elle
## (comme ceux de la planète) : son sol devient le sol de la physique (train, ressorts, pilote auto), sa
## gravité la gravité principale, et la planète, le Soleil, la compagne des astres qui bougent autour.
## On y entre dans la « sphère d'influence » de la lune (Laplace : a·(m/M)^(2/5)), on en sort un peu
## plus loin (pas d'aller-retour sans fin). La lune avance de 170 m/s : passage de Galilée (même heure).
## Axes : X = direction de la lune au temps 0, Y = axe de son orbite (elle tourne autour de Y, comme la
## planète), Z = X × Y. Tout est calculé en 64 bits.
const SORTIE_LUNE := 1.1
var lune_orbite = null           # scripts/lumiere/orbite.gd de la lune (vraie orbite)
var lune_rayon := 0.0
var lune_gm := 0.0
var lune_relief := Callable()    # hauteur du sol (repère propre de la lune, axes de la planète)
var rayon_soi := 0.0             # m, rayon de la sphère d'influence
var sur_lune := false
var changements_lune := 0
var _avant_lune := {}
var _bx := PackedFloat64Array([1.0, 0.0, 0.0])   # axes de la lune (colonnes), en 64 bits
var _by := PackedFloat64Array([0.0, 1.0, 0.0])
var _bz := PackedFloat64Array([0.0, 0.0, 1.0])


func configurer_lune(orbite, rayon: float, gm_l: float, gm_planete: float, relief: Callable) -> void:
	lune_orbite = orbite
	lune_rayon = rayon
	lune_gm = gm_l
	lune_relief = relief
	rayon_soi = float(orbite.rayon_orbite) * pow(gm_l / gm_planete, 0.4)
	# axes orthonormés en 64 bits (Gram-Schmidt sur les axes de l'orbite)
	var u: Vector3 = orbite.u
	var w: Vector3 = orbite.v
	var x := PackedFloat64Array([u.x, u.y, u.z])
	_normer(x)
	var v2 := PackedFloat64Array([w.x, w.y, w.z])
	var d := v2[0] * x[0] + v2[1] * x[1] + v2[2] * x[2]
	for k in 3:
		v2[k] -= d * x[k]
	_normer(v2)
	var n := _vectoriel(x, v2)     # axe de l'orbite (comme lumiere_jeu : u × v)
	_normer(n)
	_bx = x
	_by = n
	_bz = _vectoriel(x, n)


static func _normer(a: PackedFloat64Array) -> void:
	var l := sqrt(a[0] * a[0] + a[1] * a[1] + a[2] * a[2])
	for k in 3:
		a[k] /= l


static func _vectoriel(a: PackedFloat64Array, b: PackedFloat64Array) -> PackedFloat64Array:
	return PackedFloat64Array([a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]])


## Axes de la lune → axes de la planète (vecteur).
func _vers_axes_planete(q: PackedFloat64Array) -> PackedFloat64Array:
	return PackedFloat64Array([_bx[0] * q[0] + _by[0] * q[1] + _bz[0] * q[2], _bx[1] * q[0] + _by[1] * q[1] + _bz[1] * q[2],
		_bx[2] * q[0] + _by[2] * q[1] + _bz[2] * q[2]])


func _vers_axes_lune(q: PackedFloat64Array) -> PackedFloat64Array:
	return PackedFloat64Array([_bx[0] * q[0] + _bx[1] * q[1] + _bx[2] * q[2], _by[0] * q[0] + _by[1] * q[1] + _by[2] * q[2],
		_bz[0] * q[0] + _bz[1] * q[1] + _bz[2] * q[2]])


## Orientation : axes de la lune → axes de la planète (pour l'affichage).
func base_lune() -> Basis:
	return Basis(Vector3(_bx[0], _bx[1], _bx[2]), Vector3(_by[0], _by[1], _by[2]), Vector3(_bz[0], _bz[1], _bz[2]))


## Axes du repère actuel → axes du repère de la maison (pour dessiner le vaisseau tourné comme il faut).
func base_affichage() -> Basis:
	if planete_ici >= 0 and not a_la_maison():
		return base_planete()
	return base_lune() if sur_lune else Basis.IDENTITY


func vitesse_lune(t: float) -> PackedFloat64Array:
	var a: float = lune_orbite.angle(t)
	var k: float = lune_orbite.vitesse_angulaire() * lune_orbite.rayon_orbite
	var u: Vector3 = lune_orbite.u
	var w: Vector3 = lune_orbite.v
	return PackedFloat64Array([k * (-sin(a) * u.x + cos(a) * w.x), k * (-sin(a) * u.y + cos(a) * w.y),
		k * (-sin(a) * u.z + cos(a) * w.z)])


func lune_vers_planete(t: float, x: PackedFloat64Array) -> PackedFloat64Array:
	var p: PackedFloat64Array = lune_orbite.position(t)
	var q := _vers_axes_planete(x)
	return PackedFloat64Array([q[0] + p[0], q[1] + p[1], q[2] + p[2]])


func planete_vers_lune(t: float, x: PackedFloat64Array) -> PackedFloat64Array:
	var p: PackedFloat64Array = lune_orbite.position(t)
	return _vers_axes_lune(PackedFloat64Array([x[0] - p[0], x[1] - p[1], x[2] - p[2]]))


## Vitesse propre : lune → planète (sens +1) ou planète → lune (−1), à l'heure t (Galilée sur la vitesse).
func _propre_lune(u: PackedFloat64Array, t: float, sens: float) -> PackedFloat64Array:
	var u0 := sqrt(1.0 + (u[0] * u[0] + u[1] * u[1] + u[2] * u[2]) / (C * C))
	var w := PackedFloat64Array([u[0] / u0, u[1] / u0, u[2] / u0])
	var vl := vitesse_lune(t)
	if sens > 0.0:
		w = _vers_axes_planete(w)
		for k in 3:
			w[k] += vl[k]
	else:
		for k in 3:
			w[k] -= vl[k]
		w = _vers_axes_lune(w)
	var g := 1.0 / sqrt(maxf(1.0 - (w[0] * w[0] + w[1] * w[1] + w[2] * w[2]) / (C * C), 1e-30))
	return PackedFloat64Array([w[0] * g, w[1] * g, w[2] * g])


func _changer_etat(v, vers_lune: bool) -> void:
	var t: float = v.temps_univers
	v.gamma()
	var x := PackedFloat64Array([v.px, v.py, v.pz])
	var u := PackedFloat64Array([v.ux, v.uy, v.uz])
	var x2 := planete_vers_lune(t, x) if vers_lune else lune_vers_planete(t, x)
	var u2 := _propre_lune(u, t, -1.0 if vers_lune else 1.0)
	v.px = x2[0]
	v.py = x2[1]
	v.pz = x2[2]
	v.ux = u2[0]
	v.uy = u2[1]
	v.uz = u2[2]
	v._ecrire_vitesse()
	var b := base_lune()
	v.orientation = (Quaternion(b.transposed()) * v.orientation if vers_lune else Quaternion(b) * v.orientation).normalized()
	v._touchait.clear()
	v._accroches.clear()


## Un astre vu depuis le repère de la lune : position(t) dans ce repère, à partir de sa position vue de
## la planète (fonction ou point fixe).
func _astre_vu_de_la_lune(a: Dictionary) -> Callable:
	if a.has("position"):
		var f: Callable = a["position"]
		return func(t: float) -> PackedFloat64Array: return planete_vers_lune(t, f.call(t))
	var p := PackedFloat64Array([float(a["x"]), float(a["y"]), float(a["z"])])
	return func(t: float) -> PackedFloat64Array: return planete_vers_lune(t, p)


func entrer_lune(v) -> void:
	if sur_lune or lune_orbite == null:
		return
	var t: float = v.temps_univers
	_avant_lune = {"gm": v.gm, "rayon_planete": v.rayon_planete, "relief": v.relief, "omega_planete": v.omega_planete, "atmosphere": v.atmosphere,
		"angle_planete": v.angle_planete, "autres_astres": v.autres_astres, "t": t}
	_changer_etat(v, true)
	sur_lune = true
	changements_lune += 1
	# Les astres vus de la lune. Le repère de la lune n'est pas « tiré » comme un astre libre : il suit
	# l'orbite (ronde) de la lune autour de la planète, qui elle-même tombe vers le Soleil, la compagne et
	# la lune. Son accélération exacte est retirée à part (acceleration_repere), plus de « terme indirect ».
	var maison_astres: Array = v.autres_astres
	var autres := []
	var planete := {"nom": "planète", "gm": v.gm, "x": 0.0, "y": 0.0, "z": 0.0, "rayon": v.rayon_planete}
	for a in [planete] + maison_astres:
		if String(a["nom"]) == "lune":
			continue
		var f := _astre_vu_de_la_lune(a)
		var p: PackedFloat64Array = f.call(t)
		autres.append({"nom": a["nom"], "gm": a["gm"], "x": p[0], "y": p[1], "z": p[2], "position": f,
			"rayon": a.get("rayon", 0.0)})
	var w2: float = lune_orbite.vitesse_angulaire() ** 2
	v.acceleration_repere = func(tt: float) -> Array:
		# planète : attirée par les astres de la maison (terme indirect du repère de la planète)
		var ax := 0.0
		var ay := 0.0
		var az := 0.0
		for a in maison_astres:
			if not a.get("indirect", false):
				continue
			var q: PackedFloat64Array = (a["position"] as Callable).call(tt) if a.has("position") else PackedFloat64Array([a["x"], a["y"], a["z"]])
			var r2: float = q[0] * q[0] + q[1] * q[1] + q[2] * q[2]
			var k: float = float(a["gm"]) / (r2 * sqrt(r2))
			ax += k * q[0]
			ay += k * q[1]
			az += k * q[2]
		# plus la lune sur son orbite ronde : −ω² × sa position
		var pl: PackedFloat64Array = lune_orbite.position(tt)
		var tot := _vers_axes_lune(PackedFloat64Array([ax - w2 * pl[0], ay - w2 * pl[1], az - w2 * pl[2]]))
		return [tot[0], tot[1], tot[2]]
	v.autres_astres = autres
	v.gm = lune_gm
	v.rayon_planete = lune_rayon
	v.atmosphere = null   # la lune n'a pas d'air
	v.eau_locale = Callable()
	v.arbres_locaux = Callable()
	v.omega_planete = lune_orbite.vitesse_angulaire()
	v.angle_planete = fposmod(lune_orbite.angle(t), TAU)
	if lune_relief.is_valid():
		var rel := lune_relief
		v.relief = func(x: float, y: float, z: float) -> float: return float(rel.call(_vers_axes_planete(PackedFloat64Array([x, y, z]))))
	else:
		v.relief = Callable()


func sortir_lune(v) -> void:
	if not sur_lune:
		return
	var t: float = v.temps_univers
	_changer_etat(v, false)
	sur_lune = false
	changements_lune += 1
	v.gm = _avant_lune["gm"]
	v.rayon_planete = _avant_lune["rayon_planete"]
	v.relief = _avant_lune["relief"]
	v.omega_planete = _avant_lune["omega_planete"]
	v.atmosphere = _avant_lune.get("atmosphere")
	v.autres_astres = _avant_lune["autres_astres"]
	v.acceleration_repere = Callable()
	v.angle_planete = fposmod(float(_avant_lune["angle_planete"]) + v.omega_planete * (t - float(_avant_lune["t"])), TAU)


# =====================================================================
# ÉTAPE 3 DES PLANÈTES : LE REPÈRE D'UNE PLANÈTE D'UNE AUTRE ÉTOILE
# =====================================================================
## Comme près de la lune : dans la sphère d'influence d'une planète (Planetes.rayon_influence), le vaisseau
## compte depuis le centre de cette planète, avec des axes qui la suivent (Y = son axe de rotation). Sa gravité
## devient la gravité principale, son sol le sol de la physique (train, ressorts, pilote auto), son air l'air
## du vaisseau (AirPlanete). L'étoile (ou les deux étoiles) et les lunes de la planète deviennent des astres
## qui bougent autour. La planète suit son ellipse de Kepler autour de l'étoile : son accélération exacte
## (−GM★·r/r³) est retirée à part (acceleration_repere), comme pour la lune. Passage de Galilée (même heure :
## la planète avance à quelques dizaines de km/s).
const AirPlanete = preload("res://scripts/physique/air_planete.gd")
const SORTIE_PLANETE := 1.1
var planete_ici := -1                 # indice dans systemes[courant]["planetes"] ; -1 = pas dans une planète
var changements_planete := 0
## Hauteur du sol de la planète visitée, (x, y, z) dans son repère tournant (branché par le jeu sur le relief
## dessiné). Vide : sol lisse.
var relief_planete := Callable()
var arbres_planete := Callable()       # étape 6 : les arbres autour d'un point (troncs durs)
var eau_planete := Callable()          # étape 5 : surface de l'eau (mer, lac, rivière) sous un point
var rayon_entree_planete := 0.0
var _avant_planete := {}
var _qx := PackedFloat64Array([1.0, 0.0, 0.0])   # axes de la planète (colonnes, dans les axes du système)
var _qy := PackedFloat64Array([0.0, 1.0, 0.0])
var _qz := PackedFloat64Array([0.0, 0.0, 1.0])


func planete_visitee() -> Dictionary:
	if planete_ici < 0 or a_la_maison():
		return {}
	return corps()[planete_ici]


## Étape B des astéroïdes : la ceinture où se trouve le vaisseau et les cailloux de plus de 10 m autour de lui
## (fabriqués par cases avec la graine, voir Asteroides.voisins). {} hors d'une ceinture ou près d'un astre.
func champ_asteroides(v) -> Dictionary:
	if a_la_maison() or planete_ici >= 0:
		return {}
	var s: Dictionary = systemes[courant]
	var ce: Array = s.get("ceintures", [])
	if ce.is_empty():
		return {}
	var t: float = v.temps_univers
	var x := PackedFloat64Array([v.px, v.py, v.pz])
	var gps := []
	for c in ce:
		gps.append(Planetes.position(s["planetes"][int(c["geante"])], t))
	var ici := Asteroides.ceinture_ici(ce, x, gps)
	if ici.is_empty():
		return {}
	var gm := float(s["planetes"][0]["gm_etoile"])
	var vois := Asteroides.voisins(ce, x, t, 0.0, gm, int(s.get("graine", 0)), Asteroides.D_CHAMP, gps)
	return {"ceinture": ici, "voisins": vois}


## Tous les corps où l'on peut entrer dans le système i : ses planètes, puis ses gros astéroïdes (asteroides.gd :
## mêmes clés qu'une planète). L'indice d'un astéroïde est donc le nombre de planètes + son rang.
func corps(i := -1) -> Array:
	var s: Dictionary = systemes[courant if i < 0 else i]
	return (s.get("planetes", []) as Array) + (s.get("asteroides", []) as Array)


func _regler_axes_planete(p: Dictionary) -> void:
	var a := Planetes.axe_rotation(p)
	var y := PackedFloat64Array([a.x, a.y, a.z])
	_normer(y)
	var ax: Vector3 = p["axe_x"]
	var x := PackedFloat64Array([ax.x, ax.y, ax.z])
	var d := x[0] * y[0] + x[1] * y[1] + x[2] * y[2]
	for k in 3:
		x[k] -= d * y[k]
	_normer(x)
	_qx = x
	_qy = y
	_qz = _vectoriel(x, y)


## Axes de la planète → axes du système (vecteur, 64 bits).
func planete_axes_vers_sys(q: PackedFloat64Array) -> PackedFloat64Array:
	return PackedFloat64Array([_qx[0] * q[0] + _qy[0] * q[1] + _qz[0] * q[2], _qx[1] * q[0] + _qy[1] * q[1] + _qz[1] * q[2],
		_qx[2] * q[0] + _qy[2] * q[1] + _qz[2] * q[2]])


func sys_axes_vers_planete(q: PackedFloat64Array) -> PackedFloat64Array:
	return PackedFloat64Array([_qx[0] * q[0] + _qx[1] * q[1] + _qx[2] * q[2], _qy[0] * q[0] + _qy[1] * q[1] + _qy[2] * q[2],
		_qz[0] * q[0] + _qz[1] * q[1] + _qz[2] * q[2]])


func base_planete() -> Basis:
	return Basis(Vector3(_qx[0], _qx[1], _qx[2]), Vector3(_qy[0], _qy[1], _qy[2]), Vector3(_qz[0], _qz[1], _qz[2]))


func planete_vers_sys(t: float, x: PackedFloat64Array) -> PackedFloat64Array:
	var c := Planetes.position(planete_visitee(), t)
	var q := planete_axes_vers_sys(x)
	return PackedFloat64Array([q[0] + c[0], q[1] + c[1], q[2] + c[2]])


func sys_vers_planete(t: float, x: PackedFloat64Array) -> PackedFloat64Array:
	var c := Planetes.position(planete_visitee(), t)
	return sys_axes_vers_planete(PackedFloat64Array([x[0] - c[0], x[1] - c[1], x[2] - c[2]]))


## Position x du repère actuel → repère du système (étoile au centre, axes du système) à l'heure t.
func vers_systeme(t: float, x: PackedFloat64Array) -> PackedFloat64Array:
	return planete_vers_sys(t, x) if not planete_visitee().is_empty() else x.duplicate()


## Vitesse propre : planète → système (sens +1) ou système → planète (−1), à l'heure t.
func _propre_planete(u: PackedFloat64Array, t: float, sens: float) -> PackedFloat64Array:
	var u0 := sqrt(1.0 + (u[0] * u[0] + u[1] * u[1] + u[2] * u[2]) / (C * C))
	var w := PackedFloat64Array([u[0] / u0, u[1] / u0, u[2] / u0])
	var vp := Planetes.vitesse(planete_visitee(), t)
	if sens > 0.0:
		w = planete_axes_vers_sys(w)
		for k in 3:
			w[k] += vp[k]
	else:
		for k in 3:
			w[k] -= vp[k]
		w = sys_axes_vers_planete(w)
	var g := 1.0 / sqrt(maxf(1.0 - (w[0] * w[0] + w[1] * w[1] + w[2] * w[2]) / (C * C), 1e-30))
	return PackedFloat64Array([w[0] * g, w[1] * g, w[2] * g])


func _changer_etat_planete(v, vers_planete: bool) -> void:
	var t: float = v.temps_univers
	v.gamma()
	var x := PackedFloat64Array([v.px, v.py, v.pz])
	var u := PackedFloat64Array([v.ux, v.uy, v.uz])
	var x2 := sys_vers_planete(t, x) if vers_planete else planete_vers_sys(t, x)
	var u2 := _propre_planete(u, t, -1.0 if vers_planete else 1.0)
	v.px = x2[0]
	v.py = x2[1]
	v.pz = x2[2]
	v.ux = u2[0]
	v.uy = u2[1]
	v.uz = u2[2]
	v._ecrire_vitesse()
	var b := base_planete()
	v.orientation = (Quaternion(b.transposed()) * v.orientation if vers_planete else Quaternion(b) * v.orientation).normalized()
	v._touchait.clear()
	v._accroches.clear()


## Entre dans le repère de la planète k du système où l'on est.
func entrer_planete(v, k: int) -> void:
	if a_la_maison() or planete_ici == k:
		return
	if planete_ici >= 0:
		sortir_planete(v)
	var liste: Array = corps()
	if k < 0 or k >= liste.size():
		return
	var p: Dictionary = liste[k]
	var t: float = v.temps_univers
	_avant_planete = {"gm": v.gm, "rayon_planete": v.rayon_planete, "relief": v.relief, "omega_planete": v.omega_planete,
		"atmosphere": v.atmosphere, "angle_planete": v.angle_planete, "autres_astres": v.autres_astres}
	_regler_axes_planete(p)
	planete_ici = k
	_changer_etat_planete(v, true)
	changements_planete += 1
	rayon_entree_planete = Planetes.rayon_influence(p)
	var r := Planetes.rayon_m(p)
	var om := Planetes.omega(p)
	v.gm = Planetes.gm(p)
	v.rayon_planete = r
	v.omega_planete = om
	# angle de la planète : tiré de son nom (toujours le même à la même heure)
	v.angle_planete = fposmod(float(Planetes.graine_relief(p) % 6283) * 0.001 + om * t, TAU)
	v.sol_solide = bool(p["sol"])
	# étape 4 : la mer liquide (son niveau est calculé quand la planète est dessinée : lumiere_jeu.visiter)
	v.niveau_mer = float(p["niveau_mer"]) if bool(p.get("mer_liquide", false)) else -1.0e30
	v.atmosphere = AirPlanete.depuis_planete(p, r, om).activer_vent(Planetes.graine_relief(p)) if float(p.get("pression", 0.0)) != 0.0 else null
	v.relief = relief_planete if relief_planete.is_valid() and bool(p["sol"]) else Callable()
	v.eau_locale = eau_planete if eau_planete.is_valid() and bool(p["sol"]) else Callable()
	v.arbres_locaux = arbres_planete if arbres_actifs and arbres_planete.is_valid() and bool(p["sol"]) else Callable()
	v.arbres_proches = PackedFloat64Array()
	# les étoiles et les lunes, vues de la planète (elles bougent)
	var autres := []
	var ets: Array = systemes[courant]["etoiles"]
	for e in ets:
		var pe: PackedFloat64Array = e["p"]
		var f := func(tt: float) -> PackedFloat64Array: return sys_vers_planete(tt, pe)
		var q: PackedFloat64Array = f.call(t)
		autres.append({"nom": e["nom"], "gm": e["gm"], "x": q[0], "y": q[1], "z": q[2], "position": f, "rayon": e["rayon"]})
	for l in p.get("lunes", []):
		var lune_d: Dictionary = l
		var fl := func(tt: float) -> PackedFloat64Array: return sys_axes_vers_planete(Planetes.position_autour(lune_d, tt))
		var ql: PackedFloat64Array = fl.call(t)
		autres.append({"nom": l["nom"], "gm": Planetes.G_SI * float(l["masse"]) * Planetes.M_TERRE, "x": ql[0], "y": ql[1], "z": ql[2],
			"position": fl, "rayon": float(l["rayon"]) * Planetes.R_TERRE})
	v.autres_astres = autres
	# le repère suit l'ellipse de Kepler de la planète : son accélération est celle-là, exactement
	var gm_et: float = p["gm_etoile"]
	v.acceleration_repere = func(tt: float) -> Array:
		var c := Planetes.position(p, tt)
		var r2: float = c[0] * c[0] + c[1] * c[1] + c[2] * c[2]
		var kk := -gm_et / (r2 * sqrt(r2))
		var a := sys_axes_vers_planete(PackedFloat64Array([kk * c[0], kk * c[1], kk * c[2]]))
		return [a[0], a[1], a[2]]
	v._placer_astres()


func sortir_planete(v) -> void:
	if planete_ici < 0:
		return
	if not a_la_maison():
		_changer_etat_planete(v, false)
	planete_ici = -1
	changements_planete += 1
	v.gm = _avant_planete["gm"]
	v.rayon_planete = _avant_planete["rayon_planete"]
	v.relief = _avant_planete["relief"]
	v.omega_planete = _avant_planete["omega_planete"]
	v.atmosphere = _avant_planete.get("atmosphere")
	v.autres_astres = _avant_planete["autres_astres"]
	v.angle_planete = _avant_planete["angle_planete"]
	v.acceleration_repere = Callable()
	v.sol_solide = true
	v.niveau_mer = -1.0e30
	v.eau_locale = Callable()
	v.arbres_locaux = Callable()


## À chaque pas : entrer dans la sphère d'influence d'une planète du système, ou en sortir.
func verifier_planetes(v) -> void:
	if a_la_maison() or v.ecrase:
		return
	if planete_ici >= 0:
		if v.distance_centre() > SORTIE_PLANETE * rayon_entree_planete:
			sortir_planete(v)
		elif not v.sol_solide and v.pression_air > PRESSION_ECRASE:
			v.ecrase = true   # au fond d'une géante : l'air écrase le vaisseau
			v.vitesse_impact = v.vitesse()
		return
	var liste: Array = corps()
	var t: float = v.temps_univers
	for k in liste.size():
		var c := Planetes.position(liste[k], t)
		var d := sqrt((v.px - c[0]) ** 2 + (v.py - c[1]) ** 2 + (v.pz - c[2]) ** 2)
		if d < Planetes.rayon_influence(liste[k]):
			entrer_planete(v, k)
			return


const PRESSION_ECRASE := 2.0e7   # Pa (200 bars : ~ la limite des sous-marins les plus solides)


## Saut d'essai vers la planète k du système i : en orbite ronde, assez haut pour être au-dessus de son air.
func aller_planete(v, i: int, k: int) -> void:
	aller_systeme(v, i)
	var p: Dictionary = corps(i)[k]
	var t: float = v.temps_univers
	var c := Planetes.position(p, t)
	var vp := Planetes.vitesse(p, t)
	v.px = c[0]
	v.py = c[1]
	v.pz = c[2]
	v.vx = vp[0]
	v.vy = vp[1]
	v.vz = vp[2]
	v._lire_vitesse()
	entrer_planete(v, k)
	var r := Planetes.rayon_m(p)
	var haut := r * 0.05
	if Asteroides.est_asteroide(p):
		haut = r * 1.5   # au-dessus de ses plus hautes bosses (une patate peut dépasser son rayon de 30 %)
	if v.atmosphere != null:
		haut = maxf(haut, minf(float(v.atmosphere.HAUT), r * 0.5) + 50000.0)
	v.placer_en_orbite(haut)
	v._placer_astres()
