extends RefCounted
## L'AIR d'une planète inventée (étape 3 des planètes, 06/12/2026). Mêmes réponses que atmosphere.gd
## (l'air de la Terre) : etat(z), densite(z), vent(x, y, z), pour que l'aérodynamique, l'échauffement, le
## son et la cabine marchent partout sans rien changer.
##
## Ce qu'on sait de chaque planète (scripts/galaxie/planetes.gd) : pression et température au sol, masse
## d'une mole de son air (azote 28, gaz carbonique 44, hydrogène et hélium 2,3), gravité au sol, et la
## température « d'équilibre » (ce que l'étoile lui donne). Deux couches, comme sur toutes les planètes à
## air épais du système solaire (Robinson et Catling 2014) :
##  - en bas (troposphère), l'air chauffé par le sol monte et se refroidit en montant : la température
##    baisse d'une quantité fixe par mètre, ~0,6 fois la baisse « sèche » g/cp (sur Terre 6,5 K/km sur 9,8) ;
##  - plus haut (stratosphère), elle ne baisse plus : elle reste à la « température de peau » de la planète,
##    T_éq / 2^(1/4), là où l'air ne fait plus que rayonner.
## Pression : chaque couche porte le poids de l'air au-dessus d'elle (loi de l'équilibre), avec l'altitude
## « géopotentielle » (la gravité baisse en montant), comme atmosphere.gd. Au-dessus, plus rien compté quand
## la pression passe sous 1 µPa (≈ 600 km sur Terre).
## Une géante n'a pas de sol : le rayon est le niveau de 1 bar ; en dessous, l'air continue, de plus en plus
## chaud et serré (même loi), jusqu'à écraser n'importe quel vaisseau.
## L'air tourne avec la planète : vu du repère de la physique, son vent vaut ω × r (axe Y).

const R_GAZ := 8.314462618      # J/(mol·K)
const P_HAUT := 1.0e-6          # Pa : au-dessus, plus d'air compté

var rayon := 6.371e6            # m, niveau du sol (géante : niveau de 1 bar)
var omega := 0.0                # rad/s, rotation de la planète autour de Y
var p0 := 101325.0              # Pa au sol
var t0 := 288.0                 # K au sol
var masse_molaire := 0.029      # kg/mol
var g0 := 9.81                  # m/s² au sol
var gamma := 1.4                # rapport des chaleurs (azote 1,4 ; gaz carbonique 1,29 ; hydrogène 1,41)
var t_haut := 200.0             # K, température de la stratosphère (« de peau »)
var baisse := 0.0065            # K/m dans la troposphère
var r_gaz := 287.0              # J/(kg·K) pour CET air
var h_tropo := 0.0              # m (géopotentielle), haut de la troposphère
var p_tropo := 0.0              # Pa au haut de la troposphère
var HAUT := 600000.0            # m (géométrique) : au-dessus, vide
var type_planete := ""          # genre de planète (planetes.gd) : choisit ses nuages (scripts/nuages.gd)


## p = dictionnaire d'une planète de planetes.gd (pression en bar, température en K, masse_molaire en g/mol,
## gravite en m/s², temperature_equilibre en K). rayon_m = son rayon en mètres.
static func depuis_planete(p: Dictionary, rayon_m: float, p_omega := 0.0):
	var a = load("res://scripts/physique/air_planete.gd").new()
	var bar := float(p.get("pression", 0.0))
	var geante := bar < 0.0
	a.regler(rayon_m, p_omega, 1.0e5 if geante else bar * 1.0e5, float(p["temperature"]),
		float(p.get("masse_molaire", 2.3)) * 1.0e-3, float(p["gravite"]), float(p["temperature_equilibre"]))
	a.type_planete = String(p.get("type", ""))
	return a


func regler(p_rayon: float, p_omega: float, p_p0: float, p_t0: float, p_mu: float, p_g0: float, t_eq: float) -> void:
	rayon = p_rayon
	omega = p_omega
	p0 = p_p0
	t0 = p_t0
	masse_molaire = p_mu
	g0 = p_g0
	gamma = 1.29 if p_mu > 0.04 else 1.4
	r_gaz = R_GAZ / p_mu
	var cp := gamma / (gamma - 1.0) * r_gaz
	baisse = 0.6 * g0 / cp
	t_haut = minf(t_eq / pow(2.0, 0.25), t0)
	h_tropo = (t0 - t_haut) / baisse
	p_tropo = p0 * pow(t_haut / t0, g0 / (r_gaz * baisse))
	# hauteur (géopotentielle) où la pression tombe à P_HAUT, puis en vraie altitude
	var h_vide := h_tropo + r_gaz * t_haut / g0 * log(maxf(p_tropo / P_HAUT, 1.0))
	HAUT = rayon * h_vide / maxf(rayon - h_vide, rayon * 0.1)


## Hauteur d'échelle au sol (m) : l'air y est e fois moins dense tous les H mètres.
func hauteur_echelle() -> float:
	return r_gaz * t0 / g0


func geopotentielle(z: float) -> float:
	return rayon * z / (rayon + z)


## [densité (kg/m³), température (K), pression (Pa), vitesse du son (m/s)] à z m au-dessus du sol.
func etat(z: float) -> Array:
	if z >= HAUT:
		return [0.0, t_haut, 0.0, sqrt(gamma * r_gaz * t_haut)]
	var h := geopotentielle(maxf(z, -0.5 * rayon))
	var t: float
	var p: float
	if h < h_tropo:
		t = t0 - baisse * h
		p = p0 * pow(t / t0, g0 / (r_gaz * baisse))
	else:
		t = t_haut
		p = p_tropo * exp(-g0 * (h - h_tropo) / (r_gaz * t_haut))
	return [p / (r_gaz * t), t, p, sqrt(gamma * r_gaz * t)]


func densite(z: float) -> float:
	return float(etat(z)[0])


func vent(x: float, _y: float, z: float) -> Vector3:
	return Vector3(omega * z, 0.0, -omega * x)


## LE VENT (07/12/2026, scripts/physique/vent.gd) : null = air calme. Le jeu l'allume.
var meteo = null


func activer_vent(graine := 1):
	if not bool(Engine.get_meta("vent_actif", true)):
		return self   # paramètres du jeu (11/12/2026) : « Vent et rafales : non », air calme
	meteo = load("res://scripts/physique/vent.gd").new().regler(rayon, omega, g0, maxf(h_tropo, 2000.0), p0,
		sqrt(gamma * r_gaz * t0), graine)
	return self


static func libre_parcours(rho: float) -> float:
	return 6.63e-8 * 1.225 / maxf(rho, 1e-30)
