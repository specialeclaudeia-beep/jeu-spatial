extends RefCounted
## LES CAPTEURS posés dans l'atelier (étape 10 de l'atelier, 04/12/2026).
##
## Chaque capteur est une vraie pièce du plan (masse, place, orientation) et MESURE le vaisseau là où il est
## posé, comme un vrai : rien n'est lu « par magie » dans la simulation qui ne passerait pas par un phénomène
## physique que l'instrument sent.
##   - accéléromètre : la force spécifique (ce que sent un poids posé sur un ressort : poussée, sol, air ; la
##     gravité ne se sent PAS, en chute libre il lit 0), à SA place : + accélération angulaire × r et force
##     centrifuge ω × (ω × r) quand le vaisseau tourne ; dans SES axes ;
##   - gyroscope : la vitesse de rotation, dans ses axes ;
##   - altimètre radar : la distance au sol le long de son faisceau (sa face, +Y), s'il voit le sol (cône de
##     45°, portée 1 500 m), sinon −1 ;
##   - baromètre : la pression de l'air dehors ; sonde de Pitot : la vitesse indiquée (pression dynamique de
##     l'air qui arrive de face, ramenée à l'air du niveau de la mer, comme un badin d'avion) ;
##   - sonde de température de coque, capteur d'air de la cabine (pression, oxygène) ;
##   - centrale de navigation (centrale inertielle recalée sur les étoiles) : altitude au-dessus du sol,
##     vitesse verticale, vitesse par rapport au sol.
## Chaque mesure a un petit bruit (écart type réaliste), une plage (au-delà, elle reste au bout : saturée) et
## une résolution. Les ordinateurs HELIOS-9 les lisent par leur nom (ask radar1, ask accel1_y…).
##
## Les noms : le préfixe du type + le numéro de la pièce (« altimetre_radar_2 » → radar2), + « _x »… pour un
## capteur à plusieurs mesures (accel1_x, accel1_y, accel1_z). Un nom ne change pas quand on enlève un autre
## capteur.

const Atmosphere = preload("res://scripts/physique/atmosphere.gd")

## Les types de capteurs. dimensions : boîtier (m) ; canaux : suffixe du nom HEL, ce qui est mesuré, unité,
## bruit (écart type), plage [min, max], décimales de la sortie.
const TYPES := {
	"accelerometre": {"prefixe": "accel", "nom": "Accéléromètre 3 axes", "masse_kg": 0.5,
		"dimensions": Vector3(0.08, 0.05, 0.08),
		"description": "Mesure l'accélération que sent le vaisseau à cet endroit (poussée, sol, air), sur ses trois axes : x vers sa droite, y vers son haut, z vers son arrière. La gravité ne se sent pas : posé au sol, il lit +9,81 en y ; en chute libre ou en orbite, 0. Loin du centre de gravité, il sent aussi les rotations. Plage ±16 g.",
		"canaux": [
			{"suffixe": "x", "nom": "accélération x", "unite": "m/s²", "bruit": 0.02, "min": -157.0, "max": 157.0, "decimales": 2},
			{"suffixe": "y", "nom": "accélération y", "unite": "m/s²", "bruit": 0.02, "min": -157.0, "max": 157.0, "decimales": 2},
			{"suffixe": "z", "nom": "accélération z", "unite": "m/s²", "bruit": 0.02, "min": -157.0, "max": 157.0, "decimales": 2}]},
	"gyroscope": {"prefixe": "gyro", "nom": "Gyroscope 3 axes", "masse_kg": 0.6,
		"dimensions": Vector3(0.08, 0.06, 0.08),
		"description": "Mesure la vitesse de rotation (degrés par seconde) autour de ses trois axes : x (sa droite) = tangage, y (son haut) = lacet, z (son arrière) = roulis, si la pièce est posée droite. Plage ±400 °/s.",
		"canaux": [
			{"suffixe": "x", "nom": "rotation x", "unite": "°/s", "bruit": 0.05, "min": -400.0, "max": 400.0, "decimales": 2},
			{"suffixe": "y", "nom": "rotation y", "unite": "°/s", "bruit": 0.05, "min": -400.0, "max": 400.0, "decimales": 2},
			{"suffixe": "z", "nom": "rotation z", "unite": "°/s", "bruit": 0.05, "min": -400.0, "max": 400.0, "decimales": 2}]},
	"altimetre_radar": {"prefixe": "radar", "nom": "Altimètre radar", "masse_kg": 4.0,
		"dimensions": Vector3(0.22, 0.08, 0.30),
		"description": "Envoie une onde radio droit devant sa face (à l'opposé de la surface où il est posé) et mesure la distance du sol qui la renvoie. À poser sous le vaisseau : il voit le sol dans un cône de 45° et jusqu'à 1 500 m ; sinon il lit −1. Marche aussi dans le vide.",
		"canaux": [{"suffixe": "", "nom": "distance au sol", "unite": "m", "bruit": 0.05, "bruit_relatif": 0.005, "min": -1.0, "max": 1500.0, "decimales": 2}]},
	"barometre": {"prefixe": "baro", "nom": "Baromètre", "masse_kg": 0.3,
		"dimensions": Vector3(0.06, 0.04, 0.06),
		"description": "Mesure la pression de l'air dehors (kPa) : 101,3 au niveau de la mer, 0 dans le vide.",
		"canaux": [{"suffixe": "", "nom": "pression dehors", "unite": "kPa", "bruit": 0.01, "min": 0.0, "max": 120.0, "decimales": 2}]},
	"pitot": {"prefixe": "pitot", "nom": "Sonde de Pitot", "masse_kg": 1.2,
		"dimensions": Vector3(0.04, 0.04, 0.45),
		"description": "Un tube ouvert vers son avant (−z) : l'air qui y entre de face donne la vitesse indiquée (m/s), comme le badin d'un avion. À poser vers l'avant, hors de la coque. Dans l'air rare elle lit moins que la vraie vitesse ; dans le vide, 0.",
		"canaux": [{"suffixe": "", "nom": "vitesse indiquée", "unite": "m/s", "bruit": 0.3, "min": 0.0, "max": 1500.0, "decimales": 1}]},
	"thermometre": {"prefixe": "thermo", "nom": "Sonde de température de coque", "masse_kg": 0.1,
		"dimensions": Vector3(0.04, 0.03, 0.04),
		"description": "Mesure la température de la coque (°C). Aujourd'hui, la seule température de coque calculée est celle du nez (c'est lui qui chauffe à la rentrée) : la sonde la donne où qu'elle soit posée.",
		"canaux": [{"suffixe": "", "nom": "température", "unite": "°C", "bruit": 0.2, "min": -150.0, "max": 2000.0, "decimales": 1}]},
	"capteur_cabine": {"prefixe": "cabine", "nom": "Capteur d'air de la cabine", "masse_kg": 0.4,
		"dimensions": Vector3(0.10, 0.06, 0.04),
		"description": "Mesure l'air de la cabine du pilote : la pression (kPa) et la part d'oxygène (pression d'oxygène, kPa : 21,2 au niveau de la mer ; en dessous de 10, le pilote manque d'air). −1 si le vaisseau n'a pas de cabine.",
		"canaux": [
			{"suffixe": "p", "nom": "pression cabine", "unite": "kPa", "bruit": 0.02, "min": -1.0, "max": 200.0, "decimales": 2},
			{"suffixe": "o2", "nom": "oxygène cabine", "unite": "kPa", "bruit": 0.02, "min": -1.0, "max": 100.0, "decimales": 2}]},
	"centrale_navigation": {"prefixe": "nav", "nom": "Centrale de navigation", "masse_kg": 9.0,
		"dimensions": Vector3(0.30, 0.18, 0.36),
		"description": "Centrale inertielle recalée sur les étoiles : altitude au-dessus du sol (m), vitesse verticale (m/s, positive en montant), vitesse par rapport au sol (m/s), et assiette par rapport à l'horizontale du lieu : tangage (°, autour de son axe x : il monte quand le gyroscope x est positif) et roulis (°, autour de son axe z : il monte quand le gyroscope z est positif).",
		"canaux": [
			{"suffixe": "alt", "nom": "altitude", "unite": "m", "bruit": 0.5, "min": -1.0e4, "max": 1.0e12, "decimales": 1},
			{"suffixe": "vv", "nom": "vitesse verticale", "unite": "m/s", "bruit": 0.05, "min": -3.0e8, "max": 3.0e8, "decimales": 2},
			{"suffixe": "v", "nom": "vitesse sol", "unite": "m/s", "bruit": 0.05, "min": 0.0, "max": 3.0e8, "decimales": 2},
			{"suffixe": "tangage", "nom": "tangage", "unite": "°", "bruit": 0.01, "min": -180.0, "max": 180.0, "decimales": 2},
			{"suffixe": "roulis", "nom": "roulis", "unite": "°", "bruit": 0.01, "min": -180.0, "max": 180.0, "decimales": 2}]},
}
## (09/12) Le CONTACTEUR d'une jambe de train (pas une pièce à part : il est dans la jambe, pièce « jambe_train ») :
## sa position, 0 rentrée → 1 sortie, comme les fins de course d'un vrai train. Sa sortie alarme donne 28 V quand
## la jambe est sortie et verrouillée (un voyant vert « train sorti »).
const TRAIN := {"prefixe": "train", "nom": "Contacteur de train", "masse_kg": 1.0,
	"description": "Fin de course de la jambe de train : 0 rentrée, 1 sortie.",
	"canaux": [{"suffixe": "", "nom": "position du train (0 rentré, 1 sorti)", "unite": "", "bruit": 0.0, "min": 0.0, "max": 1.0, "decimales": 2}]}


## Ordre du catalogue de l'atelier.
const ORDRE := ["accelerometre", "gyroscope", "altimetre_radar", "barometre", "pitot", "thermometre", "capteur_cabine", "centrale_navigation"]

const RADAR_CONE_DEG := 45.0
const RADAR_PORTEE := 1500.0
const RHO_MER := 1.225               # kg/m³ : la vitesse indiquée est ramenée à cet air

var liste: Array = []                # capteurs du plan (voir du_plan)
var _rng := RandomNumberGenerator.new()
var _omega_avant := Vector3.ZERO
var _atm = null                      # atmosphère pour un vaisseau qui n'en a pas (hangar de l'atelier)


func _init(pieces_plan: Array = [], graine := 7) -> void:
	liste = du_plan(pieces_plan)
	_rng.seed = graine


static func est_capteur(modele: String) -> bool:
	return TYPES.has(modele)


## Un appareil qui mesure : un capteur, ou une jambe de train (son contacteur).
static func mesure_quelque_chose(modele: String) -> bool:
	return TYPES.has(modele) or modele == "jambe_train"


static func type_de(modele: String) -> Dictionary:
	return TRAIN if modele == "jambe_train" else TYPES[modele]


## Nom HEL d'une mesure : préfixe + numéro (+ « _ » + suffixe).
static func nom_hel(modele: String, n: int, suffixe: String) -> String:
	var base := "%s%d" % [String(type_de(modele)["prefixe"]), n]
	return base if suffixe == "" else base + "_" + suffixe


## Les capteurs posés sur un vaisseau, d'après les pièces mises à plat de son plan : [{"id", "nom", "modele",
## "n", "position", "base", "articulation", "canaux": [{"hel", …le canal…}]}], dans l'ordre du plan. Le numéro
## vient de l'id de la pièce (altimetre_radar_2 → 2) ; s'il est déjà pris par un capteur du même type, le
## suivant libre.
static func du_plan(pieces_plan: Array) -> Array:
	var out := []
	var vus := {}
	var pris := {}
	for p in pieces_plan:
		if not p is Dictionary:
			continue
		var modele := String(p.get("modele_ajout", ""))
		if not mesure_quelque_chose(modele):
			continue
		var id := String(p.get("ajout", ""))
		if id == "" or vus.has(id):
			continue
		vus[id] = true
		var fin := id.get_slice("/", id.get_slice_count("/") - 1)
		var n := 0
		if fin.begins_with(modele + "_") and fin.trim_prefix(modele + "_").is_valid_int():
			n = int(fin.trim_prefix(modele + "_"))
		var cle_pris: Dictionary = pris.get(modele, {})
		if n < 1 or n > 999 or cle_pris.has(n):
			n = 1
			while cle_pris.has(n):
				n += 1
		cle_pris[n] = true
		pris[modele] = cle_pris
		# (09/12, taille réglable) un capteur plus gros (plus lourd) mesure mieux : bruit ÷ √(masse ÷ masse normale) ;
		# l'altimètre radar porte plus loin : portée × √(masse ÷ masse normale)
		var k := qualite(modele, float(p.get("masse_kg", TYPES[modele]["masse_kg"]))) if TYPES.has(modele) else 1.0
		var canaux := []
		for c in type_de(modele)["canaux"]:
			var c2: Dictionary = (c as Dictionary).duplicate()
			c2["hel"] = nom_hel(modele, n, String(c["suffixe"]))
			c2["bruit"] = float(c["bruit"]) / sqrt(k)
			if c2.has("bruit_relatif"):
				c2["bruit_relatif"] = float(c2["bruit_relatif"]) / sqrt(k)
			if modele == "altimetre_radar":
				c2["max"] = portee_radar(k)
			canaux.append(c2)
		out.append({"id": id, "nom": String(p.get("nom_ajout", id)), "modele": modele, "n": n,
			"position": p.get("position", Vector3.ZERO) as Vector3,
			"base": (p.get("base", Basis.IDENTITY) as Basis).orthonormalized(),
			"articulation": String(p.get("articulation", "")), "canaux": canaux})
	return out


## Qualité d'un capteur selon sa masse (1 : la masse normale du type).
static func qualite(modele: String, masse_kg: float) -> float:
	if not TYPES.has(modele):
		return 1.0
	return clampf(masse_kg / float(TYPES[modele]["masse_kg"]), 0.05, 50.0)


## Portée de l'altimètre radar (m) pour cette qualité.
static func portee_radar(k: float) -> float:
	return snappedf(RADAR_PORTEE * sqrt(k), 1.0)


## Tous les noms HEL des capteurs (dans l'ordre).
func noms() -> PackedStringArray:
	var out := PackedStringArray()
	for c in liste:
		for k in c["canaux"]:
			out.append(String(k["hel"]))
	return out


## Lit tous les capteurs sur le vaisseau v (VaisseauPhysique) : {nom HEL → valeur}. dt : temps depuis la lecture
## d'avant (pour l'accélération angulaire ; 0 = pas connue). bruit = faux : mesure exacte (fiche de l'atelier).
func lire(v, dt := 0.0, bruit := true) -> Dictionary:
	var out := {}
	if liste.is_empty() or v == null:
		return out
	var alpha := Vector3.ZERO
	if dt > 0.0:
		alpha = (v.omega - _omega_avant) / dt
	_omega_avant = v.omega
	var r_monde := Basis(v.orientation)
	var d := sqrt(v.px * v.px + v.py * v.py + v.pz * v.pz)
	var haut := Vector3(v.px, v.py, v.pz) / d if d > 0.0 else Vector3.UP
	for c in liste:
		var pos: Vector3 = c["position"]
		var base: Basis = c["base"]
		var art := String(c["articulation"])
		if art != "" and v.articulations.has(art):
			var xf: Transform3D = v.transformation_articulation(art)
			pos = xf * pos
			base = (xf.basis * base).orthonormalized()
		var mesures := mesurer(String(c["modele"]), v, pos - v.centre_gravite, base, r_monde, haut, alpha)
		if String(c["modele"]) == "jambe_train":
			var a_j: Dictionary = v.articulations.get(String(c["id"]) + "/pivot", {})
			mesures = [v.progression(a_j) if not a_j.is_empty() else 1.0]
		var canaux: Array = c["canaux"]
		for k in canaux.size():
			var can: Dictionary = canaux[k]
			var x: float = float(mesures[k]) if k < mesures.size() else 0.0
			if String(c["modele"]) == "altimetre_radar" and x > float(can["max"]):
				x = -1.0   # au-delà de sa portée : il ne voit pas le sol
			var absent := x == -1.0 and float(can["min"]) == -1.0   # « −1 » : pas de mesure (radar sans sol…)
			if bruit and not absent:
				var s := float(can["bruit"]) + float(can.get("bruit_relatif", 0.0)) * absf(x)
				x += _rng.randfn(0.0, s)
			if not absent:
				x = clampf(x, float(can["min"]), float(can["max"]))
			out[String(can["hel"])] = snappedf(x, pow(10.0, -int(can["decimales"])))
	return out


## Ce que mesure un capteur de ce type, posé en r (repère du vaisseau, depuis le centre de gravité), tourné
## selon base (ses axes dans le repère du vaisseau). Un nombre par canal.
func mesurer(modele: String, v, r: Vector3, base: Basis, r_monde: Basis, haut: Vector3, alpha := Vector3.ZERO) -> Array:
	var vers_capteur := base.transposed()          # repère du vaisseau → repère du capteur
	match modele:
		"accelerometre":
			var f: Vector3 = r_monde.inverse() * (v.acceleration_ressentie as Vector3)
			if f == Vector3.ZERO and v.au_sol:
				# posé et pas encore avancé d'un pas : le sol porte le poids (ce que la physique calculera)
				var g: float = v.gm / (v.px * v.px + v.py * v.py + v.pz * v.pz) if v.gm > 0.0 else 0.0
				f = r_monde.inverse() * (haut * g)
			var w: Vector3 = v.omega
			f += alpha.cross(r) + w.cross(w.cross(r))
			var a := vers_capteur * f
			return [a.x, a.y, a.z]
		"gyroscope":
			var g2 := vers_capteur * (v.omega as Vector3) * (180.0 / PI)
			return [g2.x, g2.y, g2.z]
		"altimetre_radar":
			var h: float = v.altitude() + haut.dot(r_monde * r)
			var faisceau := r_monde * (base * Vector3.UP)   # sa face : +Y, posé sur une surface = vers le dehors
			var cosinus := faisceau.dot(-haut)
			if h < 0.0 or cosinus < cos(deg_to_rad(RADAR_CONE_DEG)):
				return [-1.0]
			var dist := h / cosinus
			return [dist]   # (sa portée, qui suit sa taille, est appliquée dans lire)
		"barometre":
			return [_air(v)[2] / 1000.0]
		"pitot":
			var air := _air(v)
			var v_rel: Vector3 = r_monde.inverse() * ((Vector3(v.vx, v.vy, v.vz) - v.vitesse_sol(v.px, v.py, v.pz) - v.vent_ici - v.rafale_ici) as Vector3)
			v_rel += (v.omega as Vector3).cross(r)
			var u := maxf(0.0, v_rel.dot(base * Vector3.FORWARD))
			var q := 0.5 * float(air[0]) * u * u
			return [sqrt(2.0 * q / RHO_MER)]
		"thermometre":
			return [float(v.temperature_nez) - 273.15]
		"capteur_cabine":
			if v.vie == null or v.vie.comps.is_empty():
				return [-1.0, -1.0]
			return [v.vie.pression_cabine() / 1000.0, v.vie.ppo2_cabine() / 1000.0]
		"centrale_navigation":
			# assiette (05/12/2026) : la verticale du lieu vue dans les axes de la centrale ; à plat, elle est son +Y
			var vs: Vector3 = vers_capteur * (r_monde.inverse() * haut)
			return [v.altitude(), v.vitesse_verticale(), (v.vitesse_par_rapport_au_sol() as Vector3).length(),
				rad_to_deg(atan2(-vs.z, vs.y)), rad_to_deg(atan2(vs.x, vs.y))]
	return []


## [densité, température, pression] de l'air autour du vaisseau. Un vaisseau sans atmosphère branchée (celui du
## hangar de l'atelier) : l'air de la planète à son altitude.
func _air(v) -> Array:
	if v.atmosphere != null:
		return [v.densite_air, v.temperature_air, v.pression_air]
	if v.rayon_planete <= 0.0:
		return [0.0, 0.0, 0.0]
	if _atm == null:
		_atm = Atmosphere.new(v.rayon_planete, 0.0)
	var e: Array = _atm.etat(maxf(0.0, v.distance_centre() - v.rayon_planete))
	return [e[0], e[1], e[2]]


## Texte d'une mesure avec son unité (fiche de l'atelier, liste des appareils).
static func texte(valeur: float, canal: Dictionary) -> String:
	if valeur == -1.0 and float(canal["min"]) == -1.0:
		return "pas de mesure (−1)"
	return "%s %s" % [String.num(valeur, int(canal["decimales"])).replace(".", ",").replace("-", "−"), String(canal["unite"])]
