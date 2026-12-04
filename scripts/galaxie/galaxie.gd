extends RefCounted
## LA GALAXIE (fil « Créer la galaxie du jeu », 04/12/2026).
##
## Simuler les 100 à 400 milliards d'étoiles une par une est impossible (des milliers de Go). La galaxie est
## donc simulée EN ENTIER par ses lois, et ses étoiles sont fabriquées à la demande, là où l'on regarde :
##
## - LA MATIÈRE : un disque mince et un disque épais d'étoiles (exponentiels), des bras spiraux (spirale
##   logarithmique), un bulbe central (Hernquist), un halo d'étoiles très vieilles et un halo de matière noire
##   (NFW). Densité de masse ET nombre d'étoiles par parsec cube, partout.
## - LA GRAVITÉ : potentiel de Miyamoto-Nagai (disque) + Hernquist (bulbe) + NFW (halo). On en tire la vitesse
##   de rotation (≈ 233 km/s au Soleil pour la Voie lactée) et les fréquences d'oscillation des étoiles.
## - LE MOUVEMENT : chaque étoile tourne autour du centre (orbite presque ronde, approximation des épicycles de
##   Lindblad : oscillation en rayon à la fréquence κ, en hauteur à la fréquence ν, tour complet à Ω). Le Soleil
##   fait un tour en ≈ 220 millions d'années. Rien n'est figé : la galaxie tourne avec le temps du jeu.
## - LES ÉTOILES : la galaxie est découpée en cubes de 10 pc (32,6 années-lumière). La GRAINE et le numéro du cube
##   donnent un tirage toujours identique : même graine = mêmes étoiles aux mêmes places. Le nombre d'étoiles d'un
##   cube suit la densité ; leurs masses suivent la loi de Kroupa (beaucoup de naines rouges, peu d'étoiles
##   bleues), tirées par tranches de masse indépendantes : on peut ne fabriquer que les grosses étoiles d'un cube
##   lointain (ciel) et retrouver EXACTEMENT les mêmes en fabriquant tout le cube de près. Âge, vie de l'étoile
##   (séquence principale, géante, naine blanche, étoile à neutrons, trou noir), température, rayon, éclat,
##   étoiles doubles : lois des vraies étoiles.
##
## Repère « galactocentrique » G (parsecs) : origine au centre, axe X du Soleil vers le centre (Soleil en X < 0),
## axe Y dans le sens de la rotation, axe Z vers le pôle nord galactique. Temps en années.
##
## La graine spéciale VOIE_LACTEE : notre galaxie, avec le Soleil à sa vraie place (R0 = 8 178 pc, GRAVITY 2019 ;
## 20,8 pc au-dessus du plan, Bennett & Bovy 2019) et sa vraie vitesse (Schönrich 2010 : U, V, W = 11,1 / 12,24 /
## 7,25 km/s de plus que la rotation). Les étoiles du catalogue de Yale (le ciel du jeu) et nos systèmes réels
## (Alpha du Centaure, Proxima, Gaia BH1) restent les vrais : on n'invente pas d'étoile qu'on verrait à l'œil nu
## depuis la maison (magnitude ≤ 6,5), ni à moins de 4,3 années-lumière du Soleil.

const Etoiles = preload("res://scripts/lumiere/etoiles.gd")

## Graine spéciale : la Voie lactée (et pas une galaxie inventée).
const VOIE_LACTEE := 0
## G en pc·(km/s)²/masse solaire.
const G := 4.300917e-3
const PARSEC := 3.0856775814913673e16          # m
const ANNEE_LUMIERE_PC := 0.30660139           # pc
const AN := 365.25 * 86400.0                    # s
## 1 km/s/pc en radians par an.
const KMS_PC_PAR_AN := 1.0227121650537077e-6
const T_SOLEIL := 5772.0
## Taille d'un cube (pc) et nombre d'étoiles au-delà duquel un cube est coupé en 8 (jusqu'à NIVEAU_MAX fois).
const CUBE := 10.0
const ETOILES_PAR_CUBE_MAX := 600.0
const NIVEAU_MAX := 6
## Tranches de masse de la loi de Kroupa (masses solaires), tirées séparément.
const TRANCHES := [0.08, 0.5, 1.0, 2.0, 4.0, 8.0, 20.0, 50.0, 120.0]
## Voie lactée : pas d'étoile inventée plus brillante que ça vue de la maison (le catalogue de Yale s'en charge),
## ni plus près que 4,3 années-lumière.
const MAGNITUDE_YALE := 7.0
const VIDE_AUTOUR_DU_SOLEIL := 4.3 * ANNEE_LUMIERE_PC
## Les vraies étoiles (catalogue HYG d'astronexus, CC BY-SA 4.0 : Hipparcos, Yale, Gliese) : toutes celles qu'on voit
## à l'œil nu depuis la Terre (magnitude ≤ 7) et toutes celles à moins de 25 pc, avec leur distance et leur vitesse.
## Converti par outils/convertir_hyg.py. Dans les 25 pc, le catalogue manque surtout des naines rouges très faibles :
## seules celles-là (magnitude absolue > 13) sont encore inventées.
const CATALOGUE_HYG := "res://scripts/galaxie/etoiles_hyg.bin"
const RAYON_HYG_COMPLET := 25.0
const MAGNITUDE_ABS_MANQUANTE := 13.0

## Composantes (pour chaque étoile : à quelle population elle appartient).
enum { DISQUE_MINCE, DISQUE_EPAIS, BULBE, HALO }
const NOMS_POPULATIONS := ["disque mince", "disque épais", "bulbe", "halo"]

var graine := VOIE_LACTEE
var nom := "Voie lactée"
var voie_lactee := true

# --- Forme et masses (pc, masses solaires) ---
var m_disque := 6.0e10        # masse du disque (gravité, Miyamoto-Nagai)
var a_disque := 3000.0
var b_disque := 280.0
var m_bulbe := 1.0e10
var a_bulbe := 600.0
var rho_halo := 0.0           # NFW : densité caractéristique (masses solaires / pc³)
var rs_halo := 16000.0
var r_max := 30000.0          # rayon du disque visible (au-delà : presque plus d'étoiles)
# --- Étoiles (nombre par pc³) ---
var rd_mince := 2600.0
var hz_mince := 300.0
var n0_mince := 0.0           # au centre, dans le plan, hors bras
var rd_epais := 2000.0
var hz_epais := 900.0
var n0_epais := 0.0
var n_bulbe := 0.0            # nombre d'étoiles du bulbe (Hernquist, même rayon que la gravité)
var n_halo_soleil := 1.5e-4   # étoiles du halo par pc³ à la distance du Soleil
# --- Bras spiraux ---
var bras := 4
var pas_bras := deg_to_rad(12.0)
var amplitude_bras := 0.3
var phase_bras := 0.0
# --- La maison (le Soleil, ou l'étoile de la maison dans une galaxie inventée) ---
var maison := PackedFloat64Array([-8178.0, 0.0, 20.8])      # pc
var vitesse_maison := PackedFloat64Array([11.1, 245.24, 7.25])   # km/s
## Axes du ciel du jeu (repère équatorial : Y = pôle nord du ciel) exprimés dans G : colonnes X, Y, Z du ciel.
var ciel_x := PackedFloat64Array([1.0, 0.0, 0.0])
var ciel_y := PackedFloat64Array([0.0, 1.0, 0.0])
var ciel_z := PackedFloat64Array([0.0, 0.0, 1.0])

## Masse moyenne d'une étoile (Kroupa, 0,08 à 120) et part du nombre dans chaque tranche.
static var _parts: PackedFloat64Array = PackedFloat64Array()
static var _masse_moyenne := 0.0
static var _table_eff: PackedFloat64Array = PackedFloat64Array()

var _cache := {}             # cubes déjà fabriqués : clé → Array d'étoiles (toutes masses)
## Voie lactée : les vraies étoiles, rangées par cube de niveau 0 (clé "ix/iy/iz").
var _reelles := {}
var nombre_reelles := 0
var _reelles_pretes := false
static var _hyg_brut: Array = []    # lu une seule fois : [ad, dec, d, mabs, bv, vx, vy, vz, nom]


# =====================================================================
# CRÉATION
# =====================================================================
## Une galaxie à partir d'une graine. VOIE_LACTEE (0) = notre galaxie.
static func creer(g: int):
	var gal = load("res://scripts/galaxie/galaxie.gd").new()
	gal._regler(g)
	return gal


## Une graine au hasard (partie « non déterministe ») : jamais 0 (la Voie lactée).
static func graine_au_hasard() -> int:
	var r := RandomNumberGenerator.new()
	r.randomize()
	return r.randi_range(1, 2147483646)


func _regler(g: int) -> void:
	_preparer_imf()
	graine = g
	_cache.clear()
	if g == VOIE_LACTEE:
		_regler_voie_lactee()
	else:
		_regler_inventee()


func _regler_voie_lactee() -> void:
	voie_lactee = true
	nom = "Voie lactée"
	# Masses d'après Bovy (2015, MWPotential2014) et McMillan (2017), arrondies.
	m_disque = 6.8e10
	a_disque = 3000.0
	b_disque = 280.0
	m_bulbe = 1.0e10
	a_bulbe = 600.0
	rs_halo = 16000.0
	r_max = 25000.0
	rd_mince = 2600.0
	hz_mince = 300.0
	rd_epais = 2000.0
	hz_epais = 900.0
	bras = 4
	pas_bras = deg_to_rad(12.0)
	amplitude_bras = 0.3
	maison = PackedFloat64Array([-8178.0, 0.0, 20.8])
	_regler_halo(8178.0, 233.0)
	vitesse_maison = PackedFloat64Array([11.1, vitesse_circulaire(8178.0) + 12.24, 7.25])
	# le Soleil entre deux bras (dans le « bras d'Orion », une petite branche) : phase choisie pour ça
	phase_bras = _phase_entre_bras(maison)
	# 0,1 étoile par pc³ près du Soleil (RECONS : ~0,09 étoile/pc³ dans les 10 pc), 12 % de disque épais.
	n0_mince = 1.0
	n0_epais = 1.0
	var m := _n_mince_brut(maison)
	var e := _n_epais_brut(maison)
	n0_mince = 0.088 / m
	n0_epais = 0.012 / e
	n_halo_soleil = 1.5e-4
	n_bulbe = 0.9 * m_bulbe / _masse_moyenne
	_regler_ciel_voie_lactee()
	_reelles_pretes = false   # (le catalogue n'est lu qu'au premier besoin)


func _regler_inventee() -> void:
	voie_lactee = false
	var r := RandomNumberGenerator.new()
	r.seed = _melange([graine, 7919])
	var log_m := r.randf_range(10.2, 11.0)
	var m_etoiles := pow(10.0, log_m)
	nom = _nom_galaxie(r)
	rd_mince = 2600.0 * pow(m_etoiles / 5.0e10, 0.35) * r.randf_range(0.8, 1.25)
	hz_mince = r.randf_range(220.0, 380.0)
	rd_epais = rd_mince * r.randf_range(0.7, 0.9)
	hz_epais = hz_mince * r.randf_range(2.5, 3.5)
	var part_bulbe := r.randf_range(0.03, 0.35)
	m_bulbe = m_etoiles * part_bulbe
	m_disque = m_etoiles * (1.0 - part_bulbe) / 0.85    # + le gaz (≈ 15 %)
	a_disque = 1.15 * rd_mince
	b_disque = hz_mince
	a_bulbe = rd_mince * r.randf_range(0.12, 0.3)
	r_max = rd_mince * r.randf_range(7.0, 10.0)
	bras = r.randi_range(2, 4)
	pas_bras = deg_to_rad(r.randf_range(8.0, 25.0))
	amplitude_bras = r.randf_range(0.15, 0.5)
	phase_bras = r.randf_range(0.0, TAU)
	# Le halo de matière noire : vitesse de rotation donnée par la loi de Tully-Fisher des baryons
	# (McGaugh 2012 : M = 47 v⁴), un peu de hasard autour.
	var v_tf := pow(m_etoiles / 0.85 / 47.0, 0.25) * r.randf_range(0.92, 1.08)
	rs_halo = 16000.0 * v_tf / 220.0
	_regler_halo(2.2 * rd_mince, v_tf)
	# nombre d'étoiles : disque mince 88 %, épais 12 % de la masse du disque d'étoiles
	var md := m_etoiles * (1.0 - part_bulbe)
	n0_mince = 0.88 * md / _masse_moyenne / (4.0 * PI * rd_mince * rd_mince * hz_mince)
	n0_epais = 0.12 * md / _masse_moyenne / (4.0 * PI * rd_epais * rd_epais * hz_epais)
	n_bulbe = 0.9 * m_bulbe / _masse_moyenne
	n_halo_soleil = 1.5e-4 * (m_etoiles / 5.0e10)
	# la maison : une étoile du disque, entre 2 et 3,5 longueurs d'échelle du centre (comme le Soleil)
	var rm := rd_mince * r.randf_range(2.2, 3.6)
	var ang := r.randf_range(0.0, TAU)
	maison = PackedFloat64Array([rm * cos(ang), rm * sin(ang), r.randf_range(-30.0, 30.0)])
	var vc := vitesse_circulaire(rm)
	# vitesse de rotation (sens des aiguilles d'une montre vu du nord, comme la Voie lactée) + un petit écart
	var tx := sin(ang)
	var ty := -cos(ang)
	vitesse_maison = PackedFloat64Array([(vc + r.randf_range(-15.0, 15.0)) * tx + r.randf_range(-15.0, 15.0) * cos(ang),
		(vc + r.randf_range(-15.0, 15.0)) * ty + r.randf_range(-15.0, 15.0) * sin(ang), r.randf_range(-10.0, 10.0)])
	# le ciel du jeu (pôle de la planète) tourné au hasard par rapport à la galaxie
	# (direction du centre et du pôle de cette galaxie dans le ciel de la planète)
	var ad_c := r.randf_range(0.0, 360.0)
	var dec_c := rad_to_deg(asin(r.randf_range(-1.0, 1.0)))
	var ad_p := r.randf_range(0.0, 360.0)
	var dec_p := rad_to_deg(asin(r.randf_range(-1.0, 1.0)))
	_regler_axes(_dir64(ad_c, dec_c), _dir64(ad_p, dec_p))


## Halo NFW réglé pour que la vitesse de rotation à r_ref soit v_ref (km/s).
func _regler_halo(r_ref: float, v_ref: float) -> void:
	rho_halo = 0.0
	var v2_baryons := r_ref * _derivee_r(r_ref, 0.0)
	var m_manque := maxf(r_ref * (v_ref * v_ref - v2_baryons) / G, 0.0)
	var x := r_ref / rs_halo
	rho_halo = m_manque / (4.0 * PI * pow(rs_halo, 3.0) * (log(1.0 + x) - x / (1.0 + x)))


## Les axes du ciel du jeu (équatorial) dans G, d'après le centre et le pôle de la galaxie (etoiles.gd), en 64 bits.
func _regler_ciel_voie_lactee() -> void:
	_regler_axes(_dir64(Etoiles.CENTRE_GALAXIE_AD, Etoiles.CENTRE_GALAXIE_DEC), _dir64(Etoiles.POLE_GALAXIE_AD, Etoiles.POLE_GALAXIE_DEC))


static func _dir64(ad_deg: float, dec_deg: float) -> PackedFloat64Array:
	var ad := deg_to_rad(ad_deg)
	var dec := deg_to_rad(dec_deg)
	return PackedFloat64Array([cos(dec) * cos(ad), sin(dec), -cos(dec) * sin(ad)])


## xg (vers le centre) et zg (pôle) exprimés dans le ciel : on redresse (64 bits) et on range les colonnes.
func _regler_axes(xg: PackedFloat64Array, zg: PackedFloat64Array) -> void:
	var nz := sqrt(zg[0] * zg[0] + zg[1] * zg[1] + zg[2] * zg[2])
	zg = PackedFloat64Array([zg[0] / nz, zg[1] / nz, zg[2] / nz])
	var pz := xg[0] * zg[0] + xg[1] * zg[1] + xg[2] * zg[2]
	xg = PackedFloat64Array([xg[0] - zg[0] * pz, xg[1] - zg[1] * pz, xg[2] - zg[2] * pz])
	var nx := sqrt(xg[0] * xg[0] + xg[1] * xg[1] + xg[2] * xg[2])
	if nx < 1e-3:
		# (centre et pôle presque confondus : n'importe quelle direction perpendiculaire au pôle)
		xg = PackedFloat64Array([zg[1], -zg[0], 0.0]) if absf(zg[2]) < 0.9 else PackedFloat64Array([0.0, zg[2], -zg[1]])
		nx = sqrt(xg[0] * xg[0] + xg[1] * xg[1] + xg[2] * xg[2])
	xg = PackedFloat64Array([xg[0] / nx, xg[1] / nx, xg[2] / nx])
	var yg := PackedFloat64Array([zg[1] * xg[2] - zg[2] * xg[1], zg[2] * xg[0] - zg[0] * xg[2], zg[0] * xg[1] - zg[1] * xg[0]])
	# colonnes : un vecteur du ciel (cx, cy, cz) vaut cx·ciel_x + cy·ciel_y + cz·ciel_z dans G
	ciel_x = PackedFloat64Array([xg[0], yg[0], zg[0]])
	ciel_y = PackedFloat64Array([xg[1], yg[1], zg[1]])
	ciel_z = PackedFloat64Array([xg[2], yg[2], zg[2]])


# =====================================================================
# CHANGEMENTS DE REPÈRE
# =====================================================================
## Vecteur du ciel du jeu (repère équatorial) → vecteur de G (mêmes unités).
func ciel_vers_g(v: PackedFloat64Array) -> PackedFloat64Array:
	return PackedFloat64Array([v[0] * ciel_x[0] + v[1] * ciel_y[0] + v[2] * ciel_z[0],
		v[0] * ciel_x[1] + v[1] * ciel_y[1] + v[2] * ciel_z[1],
		v[0] * ciel_x[2] + v[1] * ciel_y[2] + v[2] * ciel_z[2]])


## L'inverse (la matrice est une rotation : sa transposée).
func g_vers_ciel(v: PackedFloat64Array) -> PackedFloat64Array:
	return PackedFloat64Array([v[0] * ciel_x[0] + v[1] * ciel_x[1] + v[2] * ciel_x[2],
		v[0] * ciel_y[0] + v[1] * ciel_y[1] + v[2] * ciel_y[2],
		v[0] * ciel_z[0] + v[1] * ciel_z[1] + v[2] * ciel_z[2]])


## Point du ciel du jeu compté depuis la maison, en mètres → position dans G (pc).
func depuis_maison_m(d_m: PackedFloat64Array) -> PackedFloat64Array:
	var d := ciel_vers_g(d_m)
	return PackedFloat64Array([maison[0] + d[0] / PARSEC, maison[1] + d[1] / PARSEC, maison[2] + d[2] / PARSEC])


## Position de G (pc) → décalage depuis la maison dans le ciel du jeu, en mètres.
func vers_maison_m(p: PackedFloat64Array) -> PackedFloat64Array:
	var d := g_vers_ciel(PackedFloat64Array([p[0] - maison[0], p[1] - maison[1], p[2] - maison[2]]))
	return PackedFloat64Array([d[0] * PARSEC, d[1] * PARSEC, d[2] * PARSEC])


# =====================================================================
# GRAVITÉ
# =====================================================================
## Potentiel gravitationnel ((km/s)²) au rayon R (dans le plan) et à la hauteur z (pc).
func potentiel(rr: float, z: float) -> float:
	var r := sqrt(rr * rr + z * z)
	var s := a_disque + sqrt(z * z + b_disque * b_disque)
	var phi := -G * m_disque / sqrt(rr * rr + s * s)
	phi += -G * m_bulbe / (r + a_bulbe)
	if rho_halo > 0.0:
		var rs := maxf(r, 1e-6)
		phi += -4.0 * PI * G * rho_halo * pow(rs_halo, 3.0) * log(1.0 + rs / rs_halo) / rs
	return phi


func _derivee_r(rr: float, z: float) -> float:
	var h := maxf(rr * 1e-4, 1e-3)
	return (potentiel(rr + h, z) - potentiel(maxf(rr - h, 0.0), z)) / (rr + h - maxf(rr - h, 0.0))


## Vitesse de rotation (km/s) d'une orbite ronde au rayon R.
func vitesse_circulaire(rr: float) -> float:
	return sqrt(maxf(rr * _derivee_r(rr, 0.0), 0.0))


## Vitesse angulaire Ω (km/s/pc) au rayon R.
func omega(rr: float) -> float:
	return vitesse_circulaire(rr) / maxf(rr, 1e-3)


## Fréquence des épicycles κ (km/s/pc) : κ² = R dΩ²/dR + 4 Ω².
func kappa(rr: float) -> float:
	var h := maxf(rr * 1e-3, 1e-2)
	var o1 := omega(rr + h)
	var o0 := omega(maxf(rr - h, 1e-2))
	var d := (o1 * o1 - o0 * o0) / (rr + h - maxf(rr - h, 1e-2))
	return sqrt(maxf(rr * d + 4.0 * omega(rr) * omega(rr), 1e-12))


## Fréquence d'oscillation verticale ν (km/s/pc) : ν² = ∂²Φ/∂z² dans le plan.
func nu(rr: float) -> float:
	var h := 1.0
	var d2 := (potentiel(rr, h) - 2.0 * potentiel(rr, 0.0) + potentiel(rr, -h)) / (h * h)
	return sqrt(maxf(d2, 1e-12))


## Attraction de la galaxie (m/s²) au point p de G (pc), repère G. Pour info : ~2e-10 m/s² au Soleil
## (le vaisseau et la maison tombent ensemble : seule la marée compterait, des milliards de fois plus faible).
func acceleration(p: PackedFloat64Array) -> PackedFloat64Array:
	var rr := sqrt(p[0] * p[0] + p[1] * p[1])
	var h := 1e-2
	var dr := (potentiel(rr + h, p[2]) - potentiel(maxf(rr - h, 0.0), p[2])) / (rr + h - maxf(rr - h, 0.0))
	var dz := (potentiel(rr, p[2] + h) - potentiel(rr, p[2] - h)) / (2.0 * h)
	var k := 1.0e6 / PARSEC          # (km/s)²/pc → m/s²
	var cx := p[0] / rr if rr > 0.0 else 0.0
	var cy := p[1] / rr if rr > 0.0 else 0.0
	return PackedFloat64Array([-dr * cx * k, -dr * cy * k, -dz * k])


## Masse (masses solaires) à moins de r du centre (sphères ; le disque compté comme s'il était rond) : sert à
## vérifier l'ordre de grandeur (Voie lactée : ≈ 1e12 dans 200 kpc).
func masse_dans(r: float) -> float:
	var x := r / rs_halo
	var halo := 4.0 * PI * rho_halo * pow(rs_halo, 3.0) * (log(1.0 + x) - x / (1.0 + x))
	return halo + m_bulbe * r * r / ((r + a_bulbe) * (r + a_bulbe)) + m_disque * (1.0 - (1.0 + r / a_disque) * exp(-r / a_disque))


# =====================================================================
# DENSITÉ D'ÉTOILES
# =====================================================================
func _bras(p: PackedFloat64Array) -> float:
	var rr := sqrt(p[0] * p[0] + p[1] * p[1])
	if rr < 1.0:
		return 1.0
	var theta := atan2(p[1], p[0])
	# spirale logarithmique traînante (la galaxie tourne dans le sens horaire vu du nord)
	var ang := float(bras) * (theta + log(rr / 1000.0) / tan(pas_bras)) + phase_bras
	# les bras s'effacent dans le bulbe
	var dans := clampf((rr - 2.0 * a_bulbe) / (2.0 * a_bulbe), 0.0, 1.0)
	return 1.0 + amplitude_bras * dans * cos(ang)


func _phase_entre_bras(p: PackedFloat64Array) -> float:
	var rr := sqrt(p[0] * p[0] + p[1] * p[1])
	var theta := atan2(p[1], p[0])
	# cos(...) = −0,3 environ : un peu moins dense que la moyenne, comme entre deux grands bras
	return 1.875 - float(bras) * (theta + log(rr / 1000.0) / tan(pas_bras))


func _coupure(rr: float) -> float:
	return 1.0 / (1.0 + exp((rr - r_max) / (0.05 * r_max)))


func _n_mince_brut(p: PackedFloat64Array) -> float:
	var rr := sqrt(p[0] * p[0] + p[1] * p[1])
	return n0_mince * exp(-rr / rd_mince - absf(p[2]) / hz_mince) * _bras(p) * _coupure(rr)


func _n_epais_brut(p: PackedFloat64Array) -> float:
	var rr := sqrt(p[0] * p[0] + p[1] * p[1])
	return n0_epais * exp(-rr / rd_epais - absf(p[2]) / hz_epais) * _coupure(rr)


## Densité d'étoiles (nombre par pc³) de chaque population au point p de G : [mince, épais, bulbe, halo].
func densites(p: PackedFloat64Array) -> PackedFloat64Array:
	var r := maxf(sqrt(p[0] * p[0] + p[1] * p[1] + p[2] * p[2]), 2.0)
	var bulbe := n_bulbe * a_bulbe / (2.0 * PI * r * pow(r + a_bulbe, 3.0))
	var rs := absf(maison[0]) if voie_lactee else sqrt(maison[0] * maison[0] + maison[1] * maison[1])
	var halo := n_halo_soleil * pow(maxf(r, 1000.0) / rs, -3.5) if r < 100000.0 else 0.0
	return PackedFloat64Array([_n_mince_brut(p), _n_epais_brut(p), bulbe, halo])


func densite(p: PackedFloat64Array) -> float:
	var d := densites(p)
	return d[0] + d[1] + d[2] + d[3]


## Densité de masse (masses solaires / pc³) d'étoiles au point p (pour la carte et la lueur du ciel).
func densite_masse(p: PackedFloat64Array) -> float:
	return densite(p) * _masse_moyenne


# =====================================================================
# LOI DE KROUPA (masses des étoiles à leur naissance)
# =====================================================================
static func _imf(m: float) -> float:
	return pow(m / 0.5, -1.3) if m < 0.5 else pow(m / 0.5, -2.3)


static func _preparer_imf() -> void:
	if _parts.size() > 0:
		return
	var parts := PackedFloat64Array()
	var total := 0.0
	var masse := 0.0
	for k in TRANCHES.size() - 1:
		var n := 0.0
		var lo: float = TRANCHES[k]
		var hi: float = TRANCHES[k + 1]
		var pas := 400
		for i in pas:
			var m := lo * pow(hi / lo, (i + 0.5) / pas)
			var dm := m * log(hi / lo) / pas
			n += _imf(m) * dm
			masse += _imf(m) * m * dm
		parts.append(n)
		total += n
	for k in parts.size():
		parts[k] /= total
	_parts = parts
	_masse_moyenne = masse / total
	# efficacité de l'œil (corps noir) : une table, de 500 K à 1 million de K
	var t := PackedFloat64Array()
	for i in 128:
		t.append(Etoiles.efficacite(500.0 * pow(2000.0, i / 127.0)))
	_table_eff = t


static func masse_moyenne() -> float:
	_preparer_imf()
	return _masse_moyenne


static func part_tranche(k: int) -> float:
	_preparer_imf()
	return _parts[k]


## Tire une masse entre lo et hi selon la loi de puissance de Kroupa (inversion de la répartition).
static func _tirer_masse(r: RandomNumberGenerator, lo: float, hi: float) -> float:
	var a := 1.3 if hi <= 0.5 else 2.3
	var u := r.randf()
	var e := 1.0 - a
	return pow(pow(lo, e) + u * (pow(hi, e) - pow(lo, e)), 1.0 / e)


## Efficacité de l'œil (1 pour le Soleil) d'un corps noir de température t (table).
static func efficacite(t: float) -> float:
	_preparer_imf()
	var x := clampf(log(t / 500.0) / log(2000.0) * 127.0, 0.0, 127.0)
	var i := mini(int(x), 126)
	var f := x - i
	return _table_eff[i] * (1.0 - f) + _table_eff[i + 1] * f


# =====================================================================
# LA VIE D'UNE ÉTOILE
# =====================================================================
## Durée de vie sur la séquence principale (milliards d'années).
static func duree_vie(m: float) -> float:
	return 10.0 * pow(m, -2.5)


## Étoile de masse initiale m (masses solaires) à l'âge a (milliards d'années), tirage r (géantes, naines
## blanches) : {type, masse, rayon (rayons solaires), luminosite (luminosités solaires), temperature (K)}.
static func evoluer(m: float, age: float, r: RandomNumberGenerator) -> Dictionary:
	var tv := duree_vie(m)
	if age < tv:
		var l: float
		if m < 0.43:
			l = 0.23 * pow(m, 2.3)
		elif m < 2.0:
			l = pow(m, 4.0)
		elif m < 55.0:
			l = 1.4 * pow(m, 3.5)
		else:
			l = 32000.0 * m
		# en vieillissant sur la séquence principale, une étoile grossit et brille un peu plus
		var f := age / tv
		l *= 1.0 + 0.7 * f * f
		var rad := (pow(m, 0.8) if m < 1.0 else pow(m, 0.57)) * (1.0 + 0.25 * f * f)
		var t := T_SOLEIL * pow(l / (rad * rad), 0.25)
		var type := "naine rouge"
		if t >= 30000.0:
			type = "étoile bleue (O)"
		elif t >= 10500.0:
			type = "étoile bleue-blanche (B)"
		elif t >= 7500.0:
			type = "étoile blanche (A)"
		elif t >= 6000.0:
			type = "étoile jaune-blanche (F)"
		elif t >= 5200.0:
			type = "naine jaune (G)"
		elif t >= 3700.0:
			type = "naine orange (K)"
		return {"type": type, "masse": m, "rayon": rad, "luminosite": l, "temperature": t}
	if age < tv * 1.12:
		# géante (ou supergéante) : courte phase, très lumineuse, froide et énorme
		var t := r.randf_range(3400.0, 5200.0)
		var l := maxf(pow(m, 3.5), 1.0) * r.randf_range(30.0, 300.0) if m < 8.0 else 32000.0 * pow(m / 8.0, 1.5) * r.randf_range(1.0, 5.0)
		var rad := sqrt(l) * pow(T_SOLEIL / t, 2.0)
		return {"type": "géante rouge" if m < 8.0 else "supergéante rouge", "masse": m * 0.9, "rayon": rad,
			"luminosite": l, "temperature": t}
	# Les restes (âge de refroidissement compté depuis la fin de la vie de l'étoile)
	var depuis := maxf(age - tv * 1.12, 0.001)
	if m < 8.0:
		var mb := minf(0.109 * m + 0.394, 1.35)       # Kalirai 2008
		var rad := 0.0126 * pow(mb / 0.6, -1.0 / 3.0)
		# refroidissement de Mestel : L ∝ t^-1,4
		var l := 2.0e-3 * pow(depuis, -1.4)
		var t := T_SOLEIL * pow(l / (rad * rad), 0.25)
		return {"type": "naine blanche", "masse": mb, "rayon": rad, "luminosite": l, "temperature": t}
	if m < 25.0:
		return {"type": "étoile à neutrons", "masse": 1.4, "rayon": 12.0e3 / 6.957e8,
			"luminosite": 1e-6, "temperature": 3.0e5}
	var mt := maxf(m * 0.3, 3.0)
	return {"type": "trou noir", "masse": mt, "rayon": 2.0 * 1.32712440018e20 * mt / (299792458.0 * 299792458.0) / 6.957e8,
		"luminosite": 0.0, "temperature": 0.0, "trou_noir": true}


## Magnitude absolue « vue par l'œil » d'une étoile (luminosité, température) : comme le jeu calcule l'éclat
## des étoiles (corps noir vu par l'œil, 4,83 pour le Soleil).
static func magnitude_absolue(l: float, t: float) -> float:
	if l <= 0.0 or t <= 0.0:
		return 99.0
	return 4.83 - 2.5 * log(l * efficacite(t) / efficacite(T_SOLEIL)) / log(10.0)


# =====================================================================
# HASARD REPRODUCTIBLE (même graine, même cube → même tirage, sur tous les ordinateurs)
# =====================================================================
const _M32 := 0xFFFFFFFF


static func _mul32(a: int, b: int) -> int:
	return ((a * (b & 0xFFFF)) + (((a * (b >> 16)) & 0xFFFF) << 16)) & _M32


static func _fmix(h: int) -> int:
	h &= _M32
	h ^= h >> 16
	h = _mul32(h, 0x85EBCA6B)
	h ^= h >> 13
	h = _mul32(h, 0xC2B2AE35)
	h ^= h >> 16
	return h


## Mélange d'une liste d'entiers (positifs ou négatifs) en un nombre de 62 bits (pour RandomNumberGenerator.seed).
static func _melange(valeurs: Array) -> int:
	var h1 := 0x9747B28C
	var h2 := 0x1B873593
	for v in valeurs:
		var x: int = v
		var lo := x & _M32
		var hi := (x >> 32) & _M32
		h1 = _fmix(h1 ^ lo ^ _mul32(h2, 0x27D4EB2F))
		h2 = _fmix(h2 ^ hi ^ _mul32(h1, 0x165667B1))
		h1 = _fmix(h1 + 0x6A09E667)
	return ((h1 & 0x3FFFFFFF) << 32) | h2


## Tirage de Poisson (nombre d'étoiles d'un cube).
static func _poisson(r: RandomNumberGenerator, lam: float) -> int:
	if lam <= 0.0:
		return 0
	if lam > 40.0:
		return maxi(0, int(round(r.randfn(lam, sqrt(lam)))))
	var l := exp(-lam)
	var k := 0
	var p := 1.0
	while true:
		p *= r.randf()
		if p <= l:
			return k
		k += 1
	return k


# =====================================================================
# FABRIQUER LES ÉTOILES D'UN CUBE
# =====================================================================
## Les étoiles du cube (ix, iy, iz) de taille CUBE (niveau 0), toutes masses ≥ masse_min : Array de
## dictionnaires (voir _etoile). Un cube trop peuplé est coupé en 8, récursivement.
## boule : [centre (G, pc), rayon] pour ne fabriquer que les petits cubes qui la touchent (vide = tout le cube).
func etoiles_cube(ix: int, iy: int, iz: int, masse_min := 0.0, boule := []) -> Array:
	var tout := []
	_cube(0, ix, iy, iz, masse_min, tout, boule)
	if voie_lactee:
		if not _reelles_pretes:
			_charger_reelles()
		var r = _reelles.get("%d/%d/%d" % [ix, iy, iz])
		if r != null:
			for e in r:
				if e["masse_initiale"] >= masse_min or float(e["magnitude_absolue"]) < 2.0:
					tout.append(e)
	return tout


func _cube(niveau: int, ix: int, iy: int, iz: int, masse_min: float, sortie: Array, boule := []) -> void:
	for b in TRANCHES.size() - 1:
		if float(TRANCHES[b + 1]) > masse_min:
			_tranche(b, niveau, ix, iy, iz, masse_min, sortie, boule)


## Les étoiles d'une tranche de masse dans un cube. Chaque tranche est coupée en 8 petits cubes seulement si ELLE
## est trop nombreuse : les grosses étoiles (rares) restent dans les grands cubes, ce qui va bien plus vite pour le ciel.
func _tranche(b: int, niveau: int, ix: int, iy: int, iz: int, masse_min: float, sortie: Array, boule: Array) -> void:
	var taille := CUBE / pow(2.0, niveau)
	if not boule.is_empty():
		# distance du centre de la boule au cube
		var c: PackedFloat64Array = boule[0]
		var d2 := 0.0
		for a in 3:
			var lo: float = ([ix, iy, iz][a]) * taille
			var e := maxf(maxf(lo - c[a], c[a] - lo - taille), 0.0)
			d2 += e * e
		if d2 > float(boule[1]) * float(boule[1]):
			return
	var cle := "%d/%d/%d/%d/%d" % [niveau, ix, iy, iz, b]
	var deja = _cache.get(cle)
	if deja == null:
		var centre := PackedFloat64Array([(ix + 0.5) * taille, (iy + 0.5) * taille, (iz + 0.5) * taille])
		var dens := densites(centre)
		var dens_tot := dens[0] + dens[1] + dens[2] + dens[3]
		var n_b := dens_tot * taille * taille * taille * _parts[b]
		if n_b > ETOILES_PAR_CUBE_MAX and niveau < NIVEAU_MAX:
			deja = "coupé"
		else:
			var liste := []
			var lo: float = TRANCHES[b]
			var hi: float = TRANCHES[b + 1]
			var r := RandomNumberGenerator.new()
			r.seed = _melange([graine, niveau, ix, iy, iz, b])
			var n := _poisson(r, n_b)
			for k in n:
				var e := _etoile(r, lo, hi, taille, ix, iy, iz, dens, dens_tot)
				e["id"] = "%s/%d" % [cle, k]
				if _gardee(e):
					liste.append(e)
			deja = liste
		if _cache.size() > 60000:
			_cache.clear()
		_cache[cle] = deja
	if deja is String:
		for k in 8:
			_tranche(b, niveau + 1, ix * 2 + (k & 1), iy * 2 + ((k >> 1) & 1), iz * 2 + ((k >> 2) & 1), masse_min, sortie, boule)
		return
	for e in deja:
		if e["masse_initiale"] >= masse_min:
			sortie.append(e)


## La Voie lactée garde ses vraies étoiles (catalogue HYG) : pas d'étoile inventée là où le catalogue est complet.
func _gardee(e: Dictionary) -> bool:
	if not voie_lactee:
		return true
	var p: PackedFloat64Array = e["p"]
	var dx := p[0] - maison[0]
	var dy := p[1] - maison[1]
	var dz := p[2] - maison[2]
	var d := sqrt(dx * dx + dy * dy + dz * dz)
	if d < VIDE_AUTOUR_DU_SOLEIL:
		return false
	if d < RAYON_HYG_COMPLET and float(e["magnitude_absolue"]) <= MAGNITUDE_ABS_MANQUANTE:
		return false
	return float(e["magnitude_absolue"]) + 5.0 * log(d / 10.0) / log(10.0) > MAGNITUDE_YALE


# =====================================================================
# LES VRAIES ÉTOILES (Voie lactée)
# =====================================================================
static func _lire_hyg() -> Array:
	if not _hyg_brut.is_empty():
		return _hyg_brut
	var f := FileAccess.open(CATALOGUE_HYG, FileAccess.READ)
	if f == null or f.get_buffer(4).get_string_from_ascii() != "HYG1":
		return []
	var n := f.get_32()
	var nombres := f.get_buffer(n * 32).to_float32_array()
	var noms := f.get_buffer(f.get_length() - f.get_position()).get_string_from_utf8().split("\n")
	f.close()
	var liste := []
	for i in n:
		var k := i * 8
		liste.append([nombres[k], nombres[k + 1], nombres[k + 2], nombres[k + 3], nombres[k + 4],
			nombres[k + 5], nombres[k + 6], nombres[k + 7], noms[i] if i < noms.size() else "HYG"])
	_hyg_brut = liste
	return liste


func _charger_reelles() -> void:
	_reelles_pretes = true
	_reelles.clear()
	nombre_reelles = 0
	var brut := _lire_hyg()
	for i in brut.size():
		var b: Array = brut[i]
		var ad: float = b[0]
		var dec: float = b[1]
		var d: float = b[2]
		var n := _dir64(rad_to_deg(ad), rad_to_deg(dec))
		var pg := ciel_vers_g(PackedFloat64Array([n[0] * d, n[1] * d, n[2] * d]))
		# vitesse : axes du catalogue (x vers 0 h, y vers 6 h, z vers le nord) → ciel du jeu (x, z, −y)
		var vg := ciel_vers_g(PackedFloat64Array([b[5], b[7], -float(b[6])]))
		var t := Etoiles.temperature(b[4])
		var mabs: float = b[3]
		var l := pow(10.0, -0.4 * (mabs - 4.83)) * efficacite(T_SOLEIL) / maxf(efficacite(t), 1e-6)
		var rayon := sqrt(l) * pow(T_SOLEIL / t, 2.0)
		var masse := pow(l, 0.25) if l > 0.03 else pow(l / 0.23, 1.0 / 2.3)
		var type := _type_mesure(t, rayon)
		if type.begins_with("géante") or type.begins_with("supergéante") or type == "naine blanche":
			masse = clampf(masse, 0.6, 15.0) if type != "naine blanche" else 0.6
		var e := {"id": "reel/%d" % i, "nom": String(b[8]), "reelle": true, "type": type, "masse": masse,
			"masse_initiale": masse, "age": -1.0, "population": DISQUE_MINCE, "temperature": t, "rayon": rayon,
			"luminosite": l, "magnitude_absolue": mabs,
			"p": PackedFloat64Array([maison[0] + pg[0], maison[1] + pg[1], maison[2] + pg[2]]),
			"v": PackedFloat64Array([vitesse_maison[0] + vg[0], vitesse_maison[1] + vg[1], vitesse_maison[2] + vg[2]])}
		var p: PackedFloat64Array = e["p"]
		var cle := "%d/%d/%d" % [int(floor(p[0] / CUBE)), int(floor(p[1] / CUBE)), int(floor(p[2] / CUBE))]
		if not _reelles.has(cle):
			_reelles[cle] = []
		_reelles[cle].append(e)
		nombre_reelles += 1


static func _type_mesure(t: float, rayon: float) -> String:
	if rayon < 0.05 and t > 4000.0:
		return "naine blanche"
	if rayon > 100.0:
		return "supergéante"
	if rayon > 8.0 and t < 6000.0:
		return "géante rouge" if t < 4500.0 else "géante"
	if t >= 30000.0:
		return "étoile bleue (O)"
	if t >= 10500.0:
		return "étoile bleue-blanche (B)"
	if t >= 7500.0:
		return "étoile blanche (A)"
	if t >= 6000.0:
		return "étoile jaune-blanche (F)"
	if t >= 5200.0:
		return "naine jaune (G)"
	if t >= 3700.0:
		return "naine orange (K)"
	return "naine rouge"


func _etoile(r: RandomNumberGenerator, lo: float, hi: float, taille: float, ix: int, iy: int, iz: int,
		dens: PackedFloat64Array, dens_tot: float) -> Dictionary:
	var m := _tirer_masse(r, lo, hi)
	var p := PackedFloat64Array([(ix + r.randf()) * taille, (iy + r.randf()) * taille, (iz + r.randf()) * taille])
	# sa population (proportionnellement aux densités)
	var u := r.randf() * dens_tot
	var pop := DISQUE_MINCE
	if u > dens[0]:
		pop = DISQUE_EPAIS
		if u > dens[0] + dens[1]:
			pop = BULBE
			if u > dens[0] + dens[1] + dens[2]:
				pop = HALO
	var age: float
	match pop:
		DISQUE_MINCE:
			age = r.randf_range(0.0, 10.0)
		DISQUE_EPAIS:
			age = r.randf_range(8.0, 11.0)
		_:
			age = r.randf_range(10.0, 12.5)
	var etat := evoluer(m, age, r)
	var e := {"masse_initiale": m, "age": age, "population": pop, "p": p}
	e.merge(etat)
	e["magnitude_absolue"] = magnitude_absolue(etat["luminosite"], etat["temperature"])
	# vitesse : rotation de la galaxie + écart au hasard (plus grand pour les vieilles étoiles)
	var rr := sqrt(p[0] * p[0] + p[1] * p[1])
	var vc := vitesse_circulaire(rr)
	var sig: Vector3
	var v_rot: float
	match pop:
		DISQUE_MINCE:
			var f := pow((age + 0.1) / 10.1, 0.33)
			sig = Vector3(38.0, 25.0, 20.0) * f
			v_rot = vc - sig.x * sig.x / 80.0     # dérive asymétrique (Strömberg) : les vieilles tournent moins vite
		DISQUE_EPAIS:
			sig = Vector3(65.0, 50.0, 45.0)
			v_rot = vc - 40.0
		BULBE:
			sig = Vector3(110.0, 100.0, 90.0)
			v_rot = 0.4 * vc
		_:
			sig = Vector3(140.0, 90.0, 95.0)
			v_rot = 0.0
	var c := p[0] / rr if rr > 0.0 else 1.0
	var s := p[1] / rr if rr > 0.0 else 0.0
	var vr := r.randfn(0.0, sig.x)
	var vt := v_rot + r.randfn(0.0, sig.y)
	# rotation horaire vue du nord : direction (sin θ, −cos θ)
	e["v"] = PackedFloat64Array([vr * c + vt * s, vr * s - vt * c, r.randfn(0.0, sig.z)])
	# étoile double ? (Duchêne & Kraus 2013 : de 25 % pour les naines rouges à 70 % pour les grosses)
	var p_double := 0.25 if m < 0.5 else (0.45 if m < 1.5 else (0.6 if m < 8.0 else 0.75))
	if r.randf() < p_double:
		var m2 := maxf(m * r.randf_range(0.1, 1.0), 0.08)
		var compagnon := evoluer(m2, age, r)
		compagnon["masse_initiale"] = m2
		# séparation : loi log-normale, médiane ≈ 50 UA (Raghavan 2010)
		compagnon["separation_ua"] = pow(10.0, clampf(r.randfn(1.7, 1.5), -1.3, 4.5))
		compagnon["magnitude_absolue"] = magnitude_absolue(compagnon["luminosite"], compagnon["temperature"])
		e["compagnon"] = compagnon
	e["nom"] = _nom_etoile(r)
	return e


## Reprend les cubes déjà fabriqués par une autre copie de la même galaxie (préparés dans un fil de calcul à part).
func fusionner_cache(autre) -> int:
	if autre == null or autre.graine != graine:
		return 0
	var n := 0
	for cle in autre._cache:
		if not _cache.has(cle):
			_cache[cle] = autre._cache[cle]
			n += 1
	return n


## Les étoiles à moins de rayon (pc) du point c (G), de masse initiale ≥ masse_min, au temps 0.
func etoiles_autour(c: PackedFloat64Array, rayon: float, masse_min := 0.0) -> Array:
	var sortie := []
	var i0 := int(floor((c[0] - rayon) / CUBE))
	var i1 := int(floor((c[0] + rayon) / CUBE))
	var j0 := int(floor((c[1] - rayon) / CUBE))
	var j1 := int(floor((c[1] + rayon) / CUBE))
	var k0 := int(floor((c[2] - rayon) / CUBE))
	var k1 := int(floor((c[2] + rayon) / CUBE))
	var r2 := rayon * rayon
	for i in range(i0, i1 + 1):
		for j in range(j0, j1 + 1):
			for k in range(k0, k1 + 1):
				for e in etoiles_cube(i, j, k, masse_min, [c, rayon]):
					var p: PackedFloat64Array = e["p"]
					var d2 := (p[0] - c[0]) * (p[0] - c[0]) + (p[1] - c[1]) * (p[1] - c[1]) + (p[2] - c[2]) * (p[2] - c[2])
					if d2 <= r2:
						sortie.append(e)
	return sortie


## Retrouve une étoile par son identifiant (« niveau/ix/iy/iz/tranche/rang »), ou {} si elle n'existe pas.
func etoile_par_id(id: String) -> Dictionary:
	if id.begins_with("reel/"):
		if not _reelles_pretes:
			_charger_reelles()
		for liste in _reelles.values():
			for e in liste:
				if e["id"] == id:
					return e
		return {}
	var m := id.split("/")
	if m.size() != 6:
		return {}
	var niveau := int(m[0])
	var ix := int(m[1])
	var iy := int(m[2])
	var iz := int(m[3])
	var f := pow(2.0, niveau)
	var tout := etoiles_cube(int(floor(ix / f)), int(floor(iy / f)), int(floor(iz / f)), float(TRANCHES[int(m[4])]))
	for e in tout:
		if e["id"] == id:
			return e
	return {}


# =====================================================================
# LE MOUVEMENT (approximation des épicycles de Lindblad)
# =====================================================================
## Position (pc, G) au temps t (années) d'un objet qui était en p avec la vitesse v (km/s) au temps 0.
## Tour autour du centre à Ω, oscillation en rayon à κ, en hauteur à ν (orbite presque ronde).
func position_au_temps(p: PackedFloat64Array, v: PackedFloat64Array, t: float) -> PackedFloat64Array:
	if t == 0.0:
		return p.duplicate()
	var r0 := sqrt(p[0] * p[0] + p[1] * p[1])
	if r0 < 1.0:
		return PackedFloat64Array([p[0] + v[0] * t * KMS_PC_PAR_AN, p[1] + v[1] * t * KMS_PC_PAR_AN, p[2] + v[2] * t * KMS_PC_PAR_AN])
	var c := p[0] / r0
	var s := p[1] / r0
	var vr := v[0] * c + v[1] * s
	var vphi := v[0] * s - v[1] * c          # positif dans le sens de la rotation (horaire vu du nord)
	# rayon guide : moment cinétique L = R·vφ = Rg·vc(Rg)
	var lz := r0 * vphi
	var rg := r0
	if lz > 0.0:
		for i in 8:
			rg = clampf(lz / maxf(vitesse_circulaire(rg), 1.0), 0.1 * r0, 10.0 * r0)
	var og := omega(rg) * KMS_PC_PAR_AN
	var k := kappa(rg) * KMS_PC_PAR_AN
	var n := nu(rg) * KMS_PC_PAR_AN
	var vr_an := vr * KMS_PC_PAR_AN
	var x0 := r0 - rg
	var x := x0 * cos(k * t) + vr_an / k * sin(k * t)
	# φ' = L/R² ≈ Ωg (1 − 2x/Rg) ; on garde la vraie vitesse angulaire de départ (L/R0²) pour que la vitesse
	# au temps 0 soit exactement celle de l'étoile.
	var b0 := lz / (r0 * r0) * KMS_PC_PAR_AN - og
	var dphi := og * t + b0 * sin(k * t) / k - 2.0 * og / rg * vr_an / (k * k) * (1.0 - cos(k * t))
	if lz <= 0.0:
		# (orbite qui ne tourne pas dans le bon sens : halo ; on ne fait que tourner le point avec la vitesse)
		dphi = vphi / r0 * KMS_PC_PAR_AN * t
		x = vr_an * t
	var vz_an := v[2] * KMS_PC_PAR_AN
	var z := p[2] * cos(n * t) + vz_an / n * sin(n * t)
	var rr := maxf(rg + x, 0.0)
	var theta := atan2(s, c) - dphi            # sens horaire : l'angle diminue
	return PackedFloat64Array([rr * cos(theta), rr * sin(theta), z])


## Vitesse (km/s, G) au temps t (dérivée de la position).
func vitesse_au_temps(p: PackedFloat64Array, v: PackedFloat64Array, t: float) -> PackedFloat64Array:
	var h := 1000.0
	var a := position_au_temps(p, v, t - h)
	var b := position_au_temps(p, v, t + h)
	var k := 1.0 / (2.0 * h * KMS_PC_PAR_AN)
	return PackedFloat64Array([(b[0] - a[0]) * k, (b[1] - a[1]) * k, (b[2] - a[2]) * k])


## Position d'une étoile fabriquée (dictionnaire) au temps t (années). Sur moins de 100 000 ans (0,05 % d'un tour),
## la ligne droite suffit (écart < 1e-6 pc près du Soleil) et coûte bien moins cher.
func position_etoile(e: Dictionary, t: float) -> PackedFloat64Array:
	if absf(t) < 1.0e5:
		var p: PackedFloat64Array = e["p"]
		var v: PackedFloat64Array = e["v"]
		var k := t * KMS_PC_PAR_AN
		return PackedFloat64Array([p[0] + v[0] * k, p[1] + v[1] * k, p[2] + v[2] * k])
	return position_au_temps(e["p"], e["v"], t)


## Position de la maison au temps t (années).
func position_maison(t: float) -> PackedFloat64Array:
	return position_au_temps(maison, vitesse_maison, t)


# =====================================================================
# NOMS
# =====================================================================
const _DEBUTS := ["Ka", "Ve", "Lo", "Mi", "Ta", "Sor", "El", "Ny", "Ar", "Zé", "Bri", "Ou", "Pe", "Ra", "Sil", "Do",
	"Ga", "Hé", "Ir", "Jo", "Kel", "Lu", "Mor", "Na", "Or", "Qui", "Ri", "Sé", "Tu", "Val", "Xa", "Yl"]
const _MILIEUX := ["ra", "ni", "lo", "vé", "ta", "ri", "mé", "sa", "do", "lu", "ké", "na", "ré", "zo", "ti", "ma"]
const _FINS := ["n", "s", "x", "r", "l", "th", "a", "e", "is", "on", "ar", "ys", "ène", "ia", "um", "or"]


static func _nom(r: RandomNumberGenerator) -> String:
	var n: String = _DEBUTS[r.randi() % _DEBUTS.size()]
	if r.randf() < 0.6:
		n += _MILIEUX[r.randi() % _MILIEUX.size()]
	n += _FINS[r.randi() % _FINS.size()]
	return n


func _nom_etoile(r: RandomNumberGenerator) -> String:
	return "%s %d" % [_nom(r), r.randi_range(1, 999)]


func _nom_galaxie(r: RandomNumberGenerator) -> String:
	return "Galaxie %s (graine %d)" % [_nom(r), graine]


# =====================================================================
# IMAGE DE LA GALAXIE VUE DE DESSUS (carte)
# =====================================================================
## Éclat de surface (étoiles par pc², toute la hauteur) au point (x, y) du plan, et part des étoiles jeunes (bras).
func surface(x: float, y: float) -> Vector2:
	var p := PackedFloat64Array([x, y, 0.0])
	var rr := sqrt(x * x + y * y)
	var bras_f := _bras(p)
	var disque := (n0_mince * exp(-rr / rd_mince) * bras_f * 2.0 * hz_mince + n0_epais * exp(-rr / rd_epais) * 2.0 * hz_epais) * _coupure(rr)
	# bulbe de Hernquist projeté (intégrale le long de la hauteur, quelques points)
	var bulbe := 0.0
	var z := 0.0
	var dz := maxf(a_bulbe * 0.05, 5.0)
	for i in 10:
		var r := maxf(sqrt(rr * rr + z * z), 2.0)
		bulbe += 2.0 * n_bulbe * a_bulbe / (2.0 * PI * r * pow(r + a_bulbe, 3.0)) * dz
		z += dz
		dz *= 1.8
	return Vector2(disque + bulbe, maxf(bras_f - 1.0, 0.0) / maxf(amplitude_bras, 0.01) * disque / maxf(disque + bulbe, 1e-30))


## Image (couleurs) de la galaxie vue du pôle nord, de côté `demi` pc autour du centre, taille × taille pixels.
## X de l'image = X de G, Y de l'image = −Y de G (le nord en face de nous).
func image_dessus(taille: int, demi: float) -> Image:
	var img := Image.create(taille, taille, false, Image.FORMAT_RGB8)
	var ref := surface(maison[0], maison[1]).x
	for j in taille:
		var y := demi - (j + 0.5) / taille * 2.0 * demi
		for i in taille:
			var x := -demi + (i + 0.5) / taille * 2.0 * demi
			var s := surface(x, y)
			# éclat en échelle logarithmique (comme l'œil) : la maison à mi-hauteur
			var e := clampf(0.5 + 0.16 * log(maxf(s.x, 1e-30) / ref), 0.0, 1.0)
			var chaud := Color(1.0, 0.82, 0.55)
			var bleu := Color(0.62, 0.78, 1.0)
			var c := chaud.lerp(bleu, clampf(0.35 + 0.65 * s.y, 0.0, 1.0) if s.x > 0.0 else 0.0)
			img.set_pixel(i, j, Color(c.r * e, c.g * e, c.b * e))
	return img


## Couleur (approchée, rapide) d'une étoile de température t pour la carte.
static func couleur_temperature(t: float) -> Color:
	if t <= 0.0:
		return Color(0.3, 0.3, 0.3)
	var k := clampf((log(t) - log(2500.0)) / (log(30000.0) - log(2500.0)), 0.0, 1.0)
	if k < 0.45:
		return Color(1.0, 0.55, 0.3).lerp(Color(1.0, 0.93, 0.8), k / 0.45)
	return Color(1.0, 0.93, 0.8).lerp(Color(0.6, 0.72, 1.0), (k - 0.45) / 0.55)


# =====================================================================
# RÉSUMÉ (carte, tests)
# =====================================================================
## Nombre total d'étoiles (intégrale de la densité, sans les bras qui se compensent).
func nombre_total_etoiles() -> float:
	var n := 4.0 * PI * n0_mince * rd_mince * rd_mince * hz_mince
	n += 4.0 * PI * n0_epais * rd_epais * rd_epais * hz_epais
	n += n_bulbe
	return n


func resume() -> Dictionary:
	var rm := sqrt(maison[0] * maison[0] + maison[1] * maison[1])
	return {"nom": nom, "graine": graine, "etoiles": nombre_total_etoiles(), "bras": bras,
		"pas_bras_deg": rad_to_deg(pas_bras), "rayon_al": r_max / ANNEE_LUMIERE_PC,
		"maison_al": rm / ANNEE_LUMIERE_PC, "rotation_km_s": vitesse_circulaire(rm),
		"tour_millions_ans": TAU / (omega(rm) * KMS_PC_PAR_AN) / 1.0e6,
		"masse_200kpc": masse_dans(200000.0)}
