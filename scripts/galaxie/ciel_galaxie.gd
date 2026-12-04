extends RefCounted
## LE CIEL VU DE N'IMPORTE OÙ DANS LA GALAXIE (fil « Créer la galaxie du jeu », étape 4).
##
## Depuis la maison, le ciel du jeu est le vrai (catalogue de Yale). Dès qu'on s'en éloigne (ou dans une galaxie
## inventée), il est recalculé depuis le modèle de la galaxie, à l'endroit où l'on est :
## - LES ÉTOILES : celles qu'on voit à l'œil nu (magnitude ≤ 6,5) d'ici. Les petites étoiles ne se voient que de
##   près, les grosses de loin : on fabrique donc des boules emboîtées (toutes les étoiles à 15 pc, celles de plus
##   d'1 Soleil à 40 pc, de plus de 2 Soleils à 80 pc, de plus de 8 Soleils à 150 pc) ; dans la Voie lactée, les
##   vraies étoiles du catalogue HYG, à leur vraie place, en plus.
## - LA LUEUR DE LA GALAXIE (toutes les étoiles trop faibles pour être vues une par une) : la bande de la Voie
##   lactée vue d'ici. Le pôle de la galaxie ne bouge pas ; la direction du centre et l'éclat de la bande et du
##   bulbe sont recalculés en additionnant les étoiles le long de lignes de visée (rapport à ce qu'on voit du Soleil).
##
## IDÉE DE GWENAËL (04/12) : on prépare d'avance les zones où le vaisseau VA, sur sa trajectoire ; plus il va vite,
## plus la zone préparée se resserre sur l'endroit visé (à cette vitesse, il ne pourra pas s'arrêter autour).
## Tout ce travail se fait sur une galaxie à part (même graine, même résultat), dans un fil de calcul à part :
## le jeu ne s'arrête jamais pour fabriquer des étoiles.

const Galaxie = preload("res://scripts/galaxie/galaxie.gd")
const Etoiles = preload("res://scripts/lumiere/etoiles.gd")

const MAGNITUDE_LIMITE := 6.5
## [rayon (pc), masse minimale (Soleils)] : les boules emboîtées.
## Une étoile de 0,8 Soleil (magnitude absolue ≈ 6) se voit à l'œil nu jusqu'à ≈ 10 pc, de 2 Soleils (≈ 1,5) jusqu'à
## 100 pc, de 8 Soleils (≈ −3) jusqu'à 800 pc. Là où les étoiles sont très serrées (près du centre), chaque boule
## rétrécit pour ne pas dépasser ETOILES_PAR_BOULE étoiles à fabriquer.
const BOULES := [[8.0, 0.0], [25.0, 0.8], [80.0, 2.0], [150.0, 8.0]]
const ETOILES_PAR_BOULE := 4000.0
## Plus près que ça d'une étoile, c'est le système de lumière qui la dessine (disque, lumière), pas le ciel.
const TROP_PRES := 0.05
## Lueur vue du Soleil (cd/m²) : fond, bande, bulbe (etoiles.gd), et largeur de la bande (rad).
const FOND_SOLEIL := Vector4(7.0e-5, 3.6e-4, 7.0e-4, 0.14)


## Le ciel vu du point o (G, pc) au temps t (années) : {"directions" (ciel du jeu), "lg" (log10 des lux),
## "t" (température / 10 000), "noms", "pole", "centre", "fond" (Vector4), "nombre"}, au plus `places` étoiles.
static func calculer(galaxie, o: PackedFloat64Array, t: float, places: int) -> Dictionary:
	var vues := {}
	var dens: float = galaxie.densite(o)
	for b in BOULES:
		var part := 0.0
		for k in Galaxie.TRANCHES.size() - 1:
			if float(Galaxie.TRANCHES[k]) >= float(b[1]):
				part += Galaxie.part_tranche(k)
		var r_max := pow(ETOILES_PAR_BOULE / maxf(dens * part * 4.0 / 3.0 * PI, 1e-12), 1.0 / 3.0)
		for e in galaxie.etoiles_autour(o, minf(float(b[0]), r_max), float(b[1])):
			vues[e["id"]] = e
	if galaxie.voie_lactee:
		for liste in galaxie._reelles.values():
			for e in liste:
				vues[e["id"]] = e
	var liste := []
	for e in vues.values():
		var p: PackedFloat64Array = galaxie.position_etoile(e, t)
		var dx := p[0] - o[0]
		var dy := p[1] - o[1]
		var dz := p[2] - o[2]
		var d := sqrt(dx * dx + dy * dy + dz * dz)
		if d < TROP_PRES:
			continue
		var m: float = float(e["magnitude_absolue"]) + 5.0 * log(d / 10.0) / log(10.0)
		if m > MAGNITUDE_LIMITE:
			continue
		liste.append([m, PackedFloat64Array([dx / d, dy / d, dz / d]), float(e["temperature"]), String(e["nom"])])
	liste.sort_custom(func(a, b): return a[0] < b[0])
	var n := mini(liste.size(), places)
	var dirs := PackedVector3Array()
	var lg := PackedFloat32Array()
	var temp := PackedFloat32Array()
	var noms := PackedStringArray()
	for i in n:
		var c: PackedFloat64Array = galaxie.g_vers_ciel(liste[i][1])
		dirs.append(Vector3(c[0], c[1], c[2]))
		lg.append(log(Etoiles.lux(liste[i][0])) / log(10.0))
		temp.append(float(liste[i][2]) / 10000.0)
		noms.append(liste[i][3])
	var lueur := lueur_galaxie(galaxie, o)
	return {"directions": dirs, "lg": lg, "t": temp, "noms": noms, "nombre": n,
		"pole": lueur[0], "centre": lueur[1], "fond": lueur[2]}


## La lueur de la galaxie vue de o : [pôle (ciel), direction du centre (ciel), Vector4 fond/bande/bulbe/largeur].
static func lueur_galaxie(galaxie, o: PackedFloat64Array) -> Array:
	var pc: PackedFloat64Array = galaxie.g_vers_ciel(PackedFloat64Array([0.0, 0.0, 1.0]))
	var r := sqrt(o[0] * o[0] + o[1] * o[1] + o[2] * o[2])
	var vers := PackedFloat64Array([-o[0] / maxf(r, 1e-6), -o[1] / maxf(r, 1e-6), -o[2] / maxf(r, 1e-6)])
	var cc: PackedFloat64Array = galaxie.g_vers_ciel(vers)
	# éclat de la bande : moyenne de 8 lignes de visée dans le plan ; du bulbe : la ligne vers le centre
	var ref: PackedFloat64Array = galaxie.maison
	var bande := _bande(galaxie, o) / maxf(_bande(galaxie, ref), 1e-30)
	var bulbe := _ligne(galaxie, o, vers, true) / maxf(_ligne(galaxie, ref, _vers_centre(ref), true), 1e-30)
	# au-dessus du disque, la bande s'élargit (on voit le disque de plus haut)
	var hauteur := absf(o[2]) / maxf(galaxie.hz_mince, 1.0)
	var largeur := clampf(FOND_SOLEIL.w * (1.0 + hauteur), FOND_SOLEIL.w, 1.2)
	var fond := Vector4(FOND_SOLEIL.x * clampf(bande, 0.05, 20.0), FOND_SOLEIL.y * bande, FOND_SOLEIL.z * bulbe, largeur)
	return [Vector3(pc[0], pc[1], pc[2]), Vector3(cc[0], cc[1], cc[2]), fond]


static func _vers_centre(o: PackedFloat64Array) -> PackedFloat64Array:
	var r := sqrt(o[0] * o[0] + o[1] * o[1] + o[2] * o[2])
	return PackedFloat64Array([-o[0] / r, -o[1] / r, -o[2] / r])


static func _bande(galaxie, o: PackedFloat64Array) -> float:
	var s := 0.0
	for k in 8:
		var a := TAU * k / 8.0
		s += _ligne(galaxie, o, PackedFloat64Array([cos(a), sin(a), 0.0]), false)
	return s / 8.0


## Somme des étoiles le long d'une ligne de visée (l'éclat de surface d'une région pleine d'étoiles ne dépend pas
## de sa distance : on additionne simplement la densité le long de la ligne). bulbe : seulement le bulbe.
static func _ligne(galaxie, o: PackedFloat64Array, u: PackedFloat64Array, bulbe: bool) -> float:
	var s := 0.0
	var x := 20.0
	var dx := 20.0
	while x < 60000.0:
		var p := PackedFloat64Array([o[0] + u[0] * x, o[1] + u[1] * x, o[2] + u[2] * x])
		var d: PackedFloat64Array = galaxie.densites(p)
		s += (d[2] if bulbe else d[0] + d[1]) * dx
		dx *= 1.15
		x += dx
	return s


# =====================================================================
# PRÉPARER LA ROUTE (idée de Gwenaël)
# =====================================================================
## Où préparer les étoiles : le point où sera le vaisseau dans `horizon` années (vitesse v en km/s), et le rayon de
## la zone : 15 pc à petite vitesse, de plus en plus serré quand on va vite (2 pc à la vitesse de la lumière).
static func zone_a_preparer(o: PackedFloat64Array, v_kms: PackedFloat64Array, horizon: float) -> Array:
	var k := horizon * Galaxie.KMS_PC_PAR_AN
	var p := PackedFloat64Array([o[0] + v_kms[0] * k, o[1] + v_kms[1] * k, o[2] + v_kms[2] * k])
	var vitesse := sqrt(v_kms[0] * v_kms[0] + v_kms[1] * v_kms[1] + v_kms[2] * v_kms[2])
	var beta := vitesse / 299792.458
	var rayon := lerpf(15.0, 2.0, clampf(beta, 0.0, 1.0))
	return [p, rayon]


## Fabrique d'avance (dans la galaxie donnée) les étoiles de la zone. Renvoie le nombre d'étoiles prêtes.
static func preparer(galaxie, zone: Array) -> int:
	return galaxie.etoiles_autour(zone[0], float(zone[1])).size()
