extends RefCounted
## LE VENT d'une planète (07/12/2026). Une vraie vitesse de l'air, qui passe par les mêmes forces que tout le
## reste (aerodynamique.gd : portance, traînée ; échauffement ; son) : rien de magique, le vaisseau dérive
## parce que l'air qui le porte bouge.
##
## Comme les simulateurs de vol (doc « Vent et nuages », 07/12/2026), en quatre morceaux :
##  1. LE GRAND VENT DU CLIMAT (moyenne autour de la planète). L'air chaud monte à l'équateur, part vers les
##     pôles, et la rotation le dévie : il se range en « cellules » (sur Terre 3 par moitié de planète :
##     alizés, vents d'ouest, vents polaires). La largeur d'une cellule vient de la loi de Held et Hou (1980) :
##     φ_H = √(5 g H Δh / (3 Ω² a²)) (H = haut de la troposphère, Δ = écart de température équateur-pôle / T,
##     Ω = rotation, a = rayon). Terre : ~35° → 3 cellules ; Vénus (rotation lente) : 1 seule ; Jupiter
##     (grande et rapide) : des dizaines de bandes, comme celles qu'on voit.
##     Vitesse : « vent thermique » U = g H Δ / (f a) (f = 2 Ω sin 45°), ×1,5 au cœur des courants-jets, au
##     plus 40 % de la vitesse du son. Terre : jets d'ouest ~37 m/s vers 11 km, alizés ~7 m/s au sol.
##     Plus l'air est épais, plus il répartit la chaleur : Δ = 0,15 × (p/1 bar)^-0,25 (entre 0,02 et 0,3) ;
##     Δh de Held et Hou = écart « sans vent » (avant que l'air ne mélange) ≈ 2 Δ.
##  2. LE VENT CHANGE AVEC L'ALTITUDE : les jets montent jusqu'au haut de la troposphère, puis retombent ; le
##     vent de surface vers l'équateur repart vers les pôles en altitude (le haut de la cellule).
##  3. LA MÉTÉO QUI BOUGE : des dépressions et des anticyclones (tourbillons de la taille du « rayon de
##     Rossby » L = N H / f, ~1 300 km sur Terre), dans la bande des vents d'ouest, emportés par le grand
##     vent, qui naissent et meurent (vie ~5 jours de la planète). Ils tournent dans le bon sens : une
##     dépression tourne à l'inverse des aiguilles d'une montre dans la moitié nord, dans l'autre sens au sud.
##     Toujours les mêmes pour une même graine et une même heure.
##  4. PRÈS DU SOL, le frottement freine l'air (loi logarithmique, couche de 1 km) : plus sur la terre
##     (rugosité 5 cm) que sur la mer (0,2 mm). Les rafales (modèle de Dryden, normes MIL-F-8785C) sont dans
##     Rafales, plus bas : chaque vaisseau a les siennes.
##
## Repère : celui de la PLANÈTE (qui tourne avec elle), axe Y = axe de rotation. La vitesse rendue est celle
## de l'air PAR RAPPORT AU SOL (le vaisseau ajoute lui-même la rotation de la planète).

const N_BRUNT := 0.012          # 1/s : « raideur » de l'air (fréquence de Brunt-Väisälä), ~0,01 sur Terre
const COUCHE_LIMITE := 1000.0   # m : épaisseur de l'air freiné par le sol
const Z0_TERRE := 0.05          # m : rugosité d'une plaine d'herbe
const Z0_MER := 0.0002          # m : rugosité de la mer
const MAX_SYSTEMES := 10        # dépressions + anticyclones, par moitié de planète

var rayon := 6.371e6            # m
var omega := 7.292e-5           # rad/s (rotation de la planète)
var g0 := 9.81                  # m/s²
var h_tropo := 11000.0          # m : haut de la troposphère (là où sont les jets)
var son := 340.0                # m/s au sol
var graine := 1

# calculé par regler()
var delta := 0.15               # écart de température équateur-pôle (fraction de T)
var phi_cellule := 0.6          # rad : largeur d'une cellule
var n_cellules := 3             # par moitié de planète
var u_jet := 37.0               # m/s : cœur des courants-jets
var u_sol := 7.0                # m/s : vent de surface du climat (au-dessus de la couche freinée)
var v_sol := 2.0                # m/s : vent de surface vers l'équateur ou les pôles
var rayon_tourbillon := 1.3e6   # m
var v_tourbillon := 12.0        # m/s : vent max d'une dépression (au-dessus de la couche freinée)
var vie_tourbillon := 432000.0  # s
var n_systemes := 0             # par moitié de planète
var lat_min := 0.6              # rad : bande des vents d'ouest (où vivent dépressions et anticyclones)
var lat_max := 1.2
## Vent imposé (repère de la planète, m/s au-dessus de la couche freinée) : remplace le climat et la météo
## (tests, entraînement par vent fort). ZERO = le vrai vent de la planète.
var vent_impose := Vector3.ZERO


## Réglage depuis l'air (atmosphere.gd ou air_planete.gd) : rayon, rotation, gravité, haut de la
## troposphère, pression au sol (Pa), vitesse du son au sol, graine.
func regler(p_rayon: float, p_omega: float, p_g0: float, p_h_tropo: float, p_p0: float, p_son: float, p_graine: int):
	rayon = p_rayon
	omega = absf(p_omega)
	g0 = p_g0
	h_tropo = clampf(p_h_tropo, 2000.0, 80000.0)
	son = maxf(p_son, 50.0)
	graine = p_graine
	delta = clampf(0.15 * pow(maxf(p_p0 / 1.0e5, 1e-4), -0.25), 0.02, 0.3)
	var om2a2 := omega * omega * rayon * rayon
	phi_cellule = sqrt(5.0 * g0 * h_tropo * (2.0 * delta) / (3.0 * maxf(om2a2, 1e-12)))
	n_cellules = clampi(roundi(0.5 * PI / maxf(phi_cellule, 1e-6)), 1, 40)
	phi_cellule = 0.5 * PI / n_cellules
	var f45 := 2.0 * omega * sin(PI / 4.0)
	var u_th := g0 * h_tropo * delta / maxf(f45 * rayon, 1e-9)
	u_jet = minf(1.5 * u_th, 0.4 * son)
	u_sol = 0.2 * u_jet
	v_sol = 0.3 * u_sol
	# tourbillons : seulement si la planète tourne assez pour les tenir (≥ 2 cellules)
	n_systemes = 0
	if n_cellules >= 2:
		rayon_tourbillon = clampf(N_BRUNT * h_tropo / maxf(f45, 1e-12), 2.0e5, 0.3 * rayon)
		v_tourbillon = 1.6 * u_sol
		vie_tourbillon = clampf(5.0 * TAU / maxf(omega, 1e-12), 2.0 * 86400.0, 20.0 * 86400.0)
		lat_min = phi_cellule * 0.85
		lat_max = minf(2.0 * phi_cellule * 1.1, deg_to_rad(80.0))
		var bande := 2.0 * PI * rayon * cos(0.5 * (lat_min + lat_max))
		n_systemes = clampi(int(bande / (4.0 * rayon_tourbillon)), 1, MAX_SYSTEMES)
	return self


## Le grand vent du climat à la latitude phi (rad), z m au-dessus du sol moyen (sans le frein du sol) :
## Vector2(vers l'est, vers le nord) en m/s.
func vent_climat(phi: float, z: float) -> Vector2:
	var x := absf(phi) / phi_cellule          # 0 à l'équateur, 1 au bord de la 1re cellule…
	var s := sin(PI * x)
	var haut := _profil_haut(z)
	# surface : alizés (vers l'ouest) dans la 1re cellule, vents d'ouest dans la 2e, etc. ; au-dessus de la
	# troposphère, l'air retombe au calme
	var calme := 1.0 if z <= h_tropo else haut
	var u := -u_sol * s * calme
	# en altitude : les jets d'ouest aux bords des cellules ; une seule cellule (rotation lente) : tout l'air
	# tourne plus vite que la planète (« super-rotation », comme Vénus)
	var jet := 0.0
	if n_cellules == 1:
		jet = u_jet * cos(phi)
	else:
		var k := roundi(x)
		if k >= 1 and k < n_cellules:
			var d := (x - k) * 3.0
			jet = u_jet * exp(-d * d)
	u += jet * haut
	# vers les pôles ou l'équateur : vers l'équateur au sol dans la 1re cellule, l'inverse en haut
	var sens := clampf(1.0 - 2.0 * z / h_tropo, -1.0, 1.0) if z < h_tropo else -_profil_haut(z)
	var v := -signf(phi) * v_sol * s * sens * calme
	return Vector2(u, v)


## 0 au sol → 1 au haut de la troposphère, puis l'air retombe au calme au-dessus.
func _profil_haut(z: float) -> float:
	if z <= h_tropo:
		return maxf(z, 0.0) / h_tropo
	return exp(-(z - h_tropo) / (0.6 * h_tropo))


## Frein du sol (0 au sol → 1 au-dessus de la couche limite). z = hauteur au-dessus du sol (m).
static func frein_sol(z: float, z0: float) -> float:
	if z >= COUCHE_LIMITE:
		return 1.0
	return log(1.0 + maxf(z, 0.0) / z0) / log(1.0 + COUCHE_LIMITE / z0)


## Les dépressions et anticyclones à l'heure t : liste de [direction du centre (repère de la planète),
## force signée (+ dépression, − anticyclone ; 0 à 1 selon son âge), latitude].
func systemes(t: float) -> Array:
	var res := []
	if n_systemes == 0:
		return res
	var rng := RandomNumberGenerator.new()
	for hemi in [1.0, -1.0]:
		for k in n_systemes:
			# chaque tourbillon a son propre rythme (décalé), et renaît ailleurs à chaque vie
			rng.seed = hash([graine, k, int(hemi), 0x56454E54])
			var decal := rng.randf() * vie_tourbillon
			var cycle := floori((t + decal) / vie_tourbillon)
			var age := fposmod(t + decal, vie_tourbillon) / vie_tourbillon
			rng.seed = hash([graine, k, int(hemi), cycle])
			var lat: float = hemi * rng.randf_range(lat_min, lat_max)
			var lon0 := rng.randf() * TAU
			var signe := 1.0 if (k % 2 == 0) else -1.0
			var force := sin(PI * age) * rng.randf_range(0.6, 1.0) * signe
			# emporté vers l'est par le vent du milieu de la troposphère
			var u_mi := vent_climat(lat, 0.5 * h_tropo).x
			var lon := lon0 + (u_mi * 0.8 * (age * vie_tourbillon)) / (rayon * maxf(cos(lat), 0.2))
			res.append([direction(lat, lon), force, lat])
	return res


## Direction (repère de la planète) d'une latitude et longitude (rad). Longitude vers l'est.
static func direction(lat: float, lon: float) -> Vector3:
	return Vector3(cos(lat) * cos(lon), sin(lat), -cos(lat) * sin(lon))


## LE VENT au point de direction d (repère de la planète, unitaire), z m au-dessus du sol moyen, z_sol m
## au-dessus du sol sous soi, à l'heure t. mer = vrai si la mer est sous soi. Vitesse de l'air par rapport
## au sol, repère de la planète (m/s).
func vitesse(d: Vector3, z: float, z_sol: float, t: float, mer := false, liste_systemes = null) -> Vector3:
	var lat := asin(clampf(d.y, -1.0, 1.0))
	var est := Vector3.UP.cross(d)
	if est.length_squared() < 1e-12:
		est = Vector3(0.0, 0.0, -1.0)
	est = est.normalized()
	var nord := d.cross(est)
	var w: Vector3
	var syst: Array = []
	if vent_impose != Vector3.ZERO:
		w = vent_impose - d * vent_impose.dot(d)
	else:
		# le climat au-dessus de la couche freinée ; le frein du sol vient après
		var c := vent_climat(lat, z - z_sol + maxf(z_sol, COUCHE_LIMITE))
		w = est * c.x + nord * c.y
		# dépressions et anticyclones (dans toute la troposphère, un peu plus forts en haut)
		syst = liste_systemes if liste_systemes != null else systemes(t)
	if not syst.is_empty():
		var hauteur := (0.6 + 0.6 * _profil_haut(z)) if z <= h_tropo else 1.2 * _profil_haut(z)
		for s in syst:
			var centre: Vector3 = s[0]
			var ang := d.angle_to(centre)
			var r := ang * rayon / rayon_tourbillon
			if r > 4.0:
				continue
			var tang := d.cross(centre)   # perpendiculaire au rayon, dans le plan local
			if tang.length_squared() < 1e-16:
				continue
			# tourbillon de Rankine adouci : vitesse max à r = 1, nulle au centre et loin
			var v_t := v_tourbillon * float(s[1]) * r * exp(0.5 * (1.0 - r * r)) * hauteur
			# dépression au nord : tourne à l'inverse des aiguilles d'une montre (vue d'en haut)
			w += tang.normalized() * (-v_t * signf(float(s[2])))
	# le sol freine l'air, et le fait tourner un peu vers les basses pressions (spirale d'Ekman, ~20° au sol)
	var f := frein_sol(z_sol, Z0_MER if mer else Z0_TERRE)
	if f < 1.0:
		var ang_e := deg_to_rad(20.0 if not mer else 12.0) * (1.0 - f) * signf(lat)
		w = w.rotated(d, ang_e)
	return w * f


## LES RAFALES d'un vaisseau (modèle de Dryden, normes MIL-F-8785C, comme les simulateurs de vol). Chaque
## direction (le long du vent, de côté, vers le haut) est un bruit qui « se souvient » sur une longueur L : à la
## vitesse V, il change en L/V secondes, avec un écart type σ. Près du sol (sous 300 m), σ et L viennent du vent
## à 6 m (20 pieds) ; plus haut, turbulence « légère » de ciel clair (σ ≈ 1 m/s, L = 533 m), qui disparaît
## au-dessus de la troposphère. Le calcul pas à pas garde le bon écart type quel que soit le pas de temps.
class Rafales:
	extends RefCounted
	var rng := RandomNumberGenerator.new()
	var u := 0.0   # m/s le long du vent
	var v := 0.0   # m/s de côté
	var w := 0.0   # m/s vers le haut
	var force := 1.0   # 0 = pas de rafales (réglage)

	func _init(p_graine := 7) -> void:
		rng.seed = p_graine

	## Écarts types [σu, σv, σw] (m/s) et longueurs [Lu, Lv, Lw] (m) à z_sol m du sol, vent de surface w6 (m/s
	## à 6 m), haut de la troposphère h_t.
	static func reglages(z_sol: float, w6: float, h_t: float) -> Array:
		var h_pi := maxf(z_sol, 3.0) / 0.3048   # pieds
		var bas_s := Vector3.ZERO
		var bas_l := Vector3.ONE
		if h_pi < 2000.0:
			var hb := minf(h_pi, 1000.0)
			var k := 0.177 + 0.000823 * hb
			var sw := 0.1 * w6
			var su := sw / pow(k, 0.4)
			var lu := hb / pow(k, 1.2) * 0.3048
			bas_s = Vector3(su, su, sw)
			bas_l = Vector3(lu, lu, hb * 0.3048)
		# haute altitude : turbulence légère de ciel clair, qui s'éteint au-dessus de la troposphère
		var s_haut := 1.0 * clampf(1.0 - (z_sol - h_t) / (0.6 * h_t), 0.0, 1.0)
		var haut_s := Vector3(s_haut, s_haut, s_haut)
		var haut_l := Vector3(533.0, 533.0, 533.0)
		if h_pi <= 1000.0:
			return [bas_s, bas_l]
		if h_pi >= 2000.0:
			return [haut_s, haut_l]
		var f := (h_pi - 1000.0) / 1000.0
		return [bas_s.lerp(haut_s, f), bas_l.lerp(haut_l, f)]

	## Un pas de dt secondes à la vitesse V (m/s, par rapport à l'air). Renvoie Vector3(u, v, w).
	func pas(dt: float, vit: float, z_sol: float, w6: float, h_t: float) -> Vector3:
		if force <= 0.0 or dt <= 0.0:
			return Vector3.ZERO
		var r: Array = reglages(z_sol, w6, h_t)
		var s: Vector3 = r[0] * force
		var l: Vector3 = r[1]
		var vv := maxf(vit, 2.0)
		u = _suivant(u, s.x, l.x, vv, dt)
		v = _suivant(v, s.y, l.y, vv, dt)
		w = _suivant(w, s.z, l.z, vv, dt)
		return Vector3(u, v, w)

	func _suivant(x: float, sigma: float, l: float, vit: float, dt: float) -> float:
		var e := exp(-vit * dt / maxf(l, 1.0))
		return x * e + sigma * sqrt(maxf(1.0 - e * e, 0.0)) * rng.randfn(0.0, 1.0)
