extends RefCounted
## Le ciel de la galaxie DANS LE JEU (étape 4) : décide quand le ciel doit être recalculé, le fait calculer dans un
## fil de calcul à part (ciel_galaxie.gd, sur une copie de la galaxie : même graine, mêmes étoiles), prépare en même
## temps la zone où va le vaisseau (idée de Gwenaël), puis pose le résultat dans le nœud des étoiles du système de
## lumière (à la place du catalogue de Yale) et règle la lueur de la galaxie.
## Voie lactée : on garde le vrai ciel de Yale tant qu'on est à moins de PRES_DE_LA_MAISON du Soleil.

const Galaxie = preload("res://scripts/galaxie/galaxie.gd")
const CielGalaxie = preload("res://scripts/galaxie/ciel_galaxie.gd")
const Etoiles = preload("res://scripts/lumiere/etoiles.gd")

const PRES_DE_LA_MAISON := 0.5      # pc (≈ 1,6 année-lumière : le nuage d'Oort)
## On recalcule le ciel quand on s'est déplacé de plus que ça depuis le dernier calcul (pc).
const DEPLACEMENT := 0.3
## La route est préparée pour les 20 prochaines secondes de jeu (avec l'accélération du temps).
const HORIZON_S := 20.0

var galaxie                         # celle du jeu (carte, destinations)
var _copie                          # la copie qui travaille dans le fil de calcul
var _tache := -1
var _resultat := {}
var _zone := []
var actif := false                  # le ciel vient de la galaxie (et plus de Yale)
var origine := PackedFloat64Array() # là où le ciel affiché a été calculé
var calculs := 0
var preparees := 0                  # étoiles préparées sur la route au dernier calcul
var _yale_transforms := []
var _yale_donnees := []
var _lumiere
var _reperes


func _init(g, lumiere, reperes) -> void:
	galaxie = g
	_lumiere = lumiere
	_reperes = reperes
	if g.voie_lactee:
		Galaxie._lire_hyg()        # (lu ici, une fois : le fil de calcul ne fait que s'en servir)
	_copie = Galaxie.creer(g.graine)
	if g.voie_lactee:
		_copie._charger_reelles()


func _noeud() -> MultiMeshInstance3D:
	return _lumiere.noeud_etoiles if _lumiere != null else null


## À chaque image : o = l'œil dans la galaxie (G, pc), v = sa vitesse (km/s, G), t = années, acc = accélération du temps.
func mettre_a_jour(o: PackedFloat64Array, v: PackedFloat64Array, t: float, acc: float) -> void:
	if _tache >= 0:
		if not WorkerThreadPool.is_task_completed(_tache):
			return
		WorkerThreadPool.wait_for_task_completion(_tache)
		_tache = -1
		galaxie.fusionner_cache(_copie)
		if _resultat.get("loin", false):
			_appliquer(_resultat)
	var m: PackedFloat64Array = galaxie.position_maison(t)
	var loin: bool = not galaxie.voie_lactee or _dist(o, m) > PRES_DE_LA_MAISON
	if not loin:
		if actif:
			_remettre_yale()
		return
	if actif and origine.size() == 3 and _dist(o, origine) < DEPLACEMENT:
		return
	lancer(o, v, t, acc)


func lancer(o: PackedFloat64Array, v: PackedFloat64Array, t: float, acc: float) -> void:
	if _tache >= 0:
		return
	var places := 9096
	if _noeud() != null:
		places = _lumiere.etoiles.nombre
	_zone = CielGalaxie.zone_a_preparer(o, v, HORIZON_S * maxf(acc, 1.0) / Galaxie.AN)
	var copie = _copie
	var zone := _zone
	_resultat = {}
	var res := _resultat
	calculs += 1
	_tache = WorkerThreadPool.add_task(func():
		var c := CielGalaxie.calculer(copie, o, t, places)
		c["preparees"] = CielGalaxie.preparer(copie, zone)
		c["origine"] = o
		c["loin"] = true
		res.merge(c), true, "ciel de la galaxie")


## Attend la fin du calcul en cours (tests, fin du jeu).
func finir() -> void:
	if _tache >= 0:
		WorkerThreadPool.wait_for_task_completion(_tache)
		_tache = -1
		galaxie.fusionner_cache(_copie)
		if _resultat.get("loin", false):
			_appliquer(_resultat)


func _appliquer(c: Dictionary) -> void:
	origine = c["origine"]
	preparees = int(c.get("preparees", 0))
	actif = true
	if _reperes != null:
		_reperes.ciel_galaxie = true
	if _lumiere == null:
		return
	_lumiere.pole_galaxie = c["pole"]
	_lumiere.centre_galaxie = c["centre"]
	_lumiere.fond_galaxie = c["fond"]
	var nd := _noeud()
	if nd == null:
		return
	var mm: MultiMesh = nd.multimesh
	var n_cat: int = _lumiere.etoiles.nombre
	if _yale_transforms.is_empty():
		for i in n_cat:
			_yale_transforms.append(mm.get_instance_transform(i))
			_yale_donnees.append(mm.get_instance_custom_data(i))
	var dirs: PackedVector3Array = c["directions"]
	var lg: PackedFloat32Array = c["lg"]
	var tt: PackedFloat32Array = c["t"]
	for i in n_cat:
		if i < dirs.size():
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, dirs[i]))
			mm.set_instance_custom_data(i, Color(lg[i], tt[i], 0.0, 0.0))
		else:
			mm.set_instance_custom_data(i, Color(-40.0, 0.5772, 0.0, 0.0))


func _remettre_yale() -> void:
	actif = false
	origine = PackedFloat64Array()
	if _reperes != null:
		_reperes.ciel_galaxie = false
	if _lumiere == null:
		return
	_lumiere.pole_galaxie = Etoiles.pole_galaxie()
	_lumiere.centre_galaxie = Etoiles.centre_galaxie()
	_lumiere.fond_galaxie = CielGalaxie.FOND_SOLEIL
	var nd := _noeud()
	if nd == null or _yale_transforms.is_empty():
		return
	var mm: MultiMesh = nd.multimesh
	for i in _yale_transforms.size():
		mm.set_instance_transform(i, _yale_transforms[i])
		mm.set_instance_custom_data(i, _yale_donnees[i])


static func _dist(a: PackedFloat64Array, b: PackedFloat64Array) -> float:
	return sqrt((a[0] - b[0]) ** 2 + (a[1] - b[1]) ** 2 + (a[2] - b[2]) ** 2)
