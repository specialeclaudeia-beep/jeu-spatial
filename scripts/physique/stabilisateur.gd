extends RefCounted
## Le stabilisateur du pilote (touche du stabilisateur) : l'ordinateur de bord qui aide à piloter.
##
## Idée de Gwenaël (depuis le début) : sur chaque axe que le pilote ne commande pas, il allume les propulseurs
## qui freinent la rotation. Il n'agit QUE par les propulseurs : rien n'est tourné directement.
##
## Ajouts du 12/12/2026 (le chasseur ne pouvait ni lever le nez pour décoller, ni rester à plat en montant à la
## verticale : le poids sur la roue avant et l'air qui arrive par le dessus étaient plus forts que les petits
## propulseurs) :
##  1. Une fois la rotation arrêtée, il GARDE l'assiette (l'orientation) : si l'air ou le sol la font bouger,
##     il la ramène. Posé sur toutes ses roues, il laisse le sol porter le vaisseau (il ne garde rien).
##  2. Sur l'axe que le pilote commande, le manche fait tourner le vaisseau comme dans le vide. Si quelque chose
##     l'en empêche (le poids sur la roue avant, l'air), il ajoute la rotation qui manque. Dans le vide, rien ne
##     change : le vaisseau tourne déjà comme le manche le demande. Au sol, seulement pour lever le nez (pas
##     pour le lacet : c'est la roue avant qui dirige ; pas pour le roulis : c'est le train qui porte).
##  3. Quand les petits propulseurs ne suffisent pas, il demande plus (ordre plus grand que 1) : les gros
##     moteurs aident en poussant plus ou moins fort les uns que les autres (VaisseauPhysique._aide_moteurs).
##  4. Au décollage, si le pilote tire le manche et que le nez ne se lève pas (trop de poids sur la roue avant :
##     ailes repliées, les gros moteurs sont tous à la même hauteur et ne peuvent pas aider), il sort les moteurs
##     de levage (sans tourner la tuyère) : ils poussent l'avant vers le haut. En l'air, si les petits propulseurs
##     ne suffisent plus à tenir le nez (train sorti, vite : la traînée des roues le fait piquer), il les sort aussi.
##     Il les rentre quand ils ne servent plus depuis RENTRER_LEVAGE.
##     Ce sont de vrais moteurs, avec leur vrai temps de sortie (vérins) : rien n'est soulevé directement.
##  5. Vite dans l'air épais, l'air fait tourner le chasseur plus fort (il n'a que deux petites dérives :
##     face au vent, il ne revient pas seul, il s'en écarte). Comme les commandes de vol des vrais avions, il répond
##     d'autant plus fort que la pression de l'air (½ρv²) est grande, avec le même amortissement.
##
## En temps accéléré (une image dure plus de DUREE_MAX), c'est l'ancien stabilisateur seul (il freine, sans
## garder l'assiette) : un ordre qui dure longtemps doit rester doux.

const GAIN := 6.0              ## ordre par rad/s d'écart de rotation (le même que l'ancien stabilisateur)
const ECART_MAX := 0.35        ## rad/s : retard de rotation que l'aide au manche rattrape au plus (~20°/s)
const SEUIL_TENIR := 0.035     ## rad/s (2°/s) : rotation assez freinée, il garde l'assiette d'ici
const DUREE_FREINE := 0.8      ## s : freiné depuis ce temps sans passer sous SEUIL_TENIR (l'air le fait tourner) → il
                               ## garde l'assiette quand même (sinon le nez suivait la courbe de la trajectoire)
const AMORTI := 0.8            ## amortissement de la tenue d'assiette (1 = juste sans dépasser)
const TENUE_MAX := 0.26        ## rad (15°) : écart plus grand → il garde l'assiette d'ici (pas de retour en arrière)
const ORDRE_MAX := 8.0         ## au plus 8 fois la rotation des petits propulseurs (les gros moteurs aident)
const DUREE_MAX := 0.05        ## s : ordre plus long (temps accéléré) → ancien stabilisateur
const COMPRESSION_POSE := 0.002  ## m : amortisseur écrasé au moins de ça = roue posée
const DUREE_INTEGRALE := 2.0   ## s : une force qui dure (l'air, un moteur mal centré) est rattrapée en ~2 s
const INTEGRALE_MAX := 2.0     ## au plus 2 fois la rotation des petits propulseurs pour cette part
const AIDE_LEVAGE := 1.0       ## au sol : aide au tangage au-delà de laquelle le nez ne se lève pas tout seul…
const DUREE_LEVAGE := 0.1      ## s : … depuis ce temps → il sort les moteurs de levage
const DUREE_LEVAGE_VOL := 0.5  ## s : en l'air, il demande plus que les petits propulseurs pour lever le nez depuis ce temps → idem
const PEU_BESOIN := 0.8        ## ordre de tangage sous lequel les petits propulseurs suffisent largement
const RENTRER_LEVAGE := 4.0    ## s sans en avoir besoin (manche lâché, en l'air ou reposé) → il rentre ceux qu'il a sortis
const PRESSION_RENFORT := 40000.0  ## Pa : à cette pression de l'air (½ρv², ~920 km/h près du sol) il répond 2 fois plus fort
const LIMITE := 0.5            ## part de ORDRE_MAX au-delà de laquelle il est « à sa limite » (a_bout compte)
## Ordres arrondis à 1/512 (~110 N·m sur les 55 000 des petits propulseurs : rien ne se voit). Le calcul des
## poussées reprend son résultat quand les ordres ne changent pas (fil « 20 i/s ») : sans arrondi, ils changeaient
## d'un rien à chaque pas (posé, ou en vol tranquille) et tout était recalculé 120 fois par seconde (+0,7 ms par pas
## mesuré au sol ; avec l'arrondi, posé ou en roulant : plus aucun calcul refait).
const PAS_ORDRE := 1.0 / 512.0
const SEUIL_POSE := 0.02       ## posé sur ses roues : ordre plus petit que ça = rien (voir PAS_ORDRE)

enum { COMMANDE, FREINE, TIENT }

var _ref := Quaternion.IDENTITY          ## assiette gardée (repère monde, comme vaisseau.orientation)
var _etat: Array[int] = [FREINE, FREINE, FREINE]
var _w_voulu := Vector3.ZERO             ## rad/s : rotation qu'aurait le vaisseau dans le vide (axes commandés)
var _vaisseau: Object = null             ## le vaisseau suivi (un autre : on repart de zéro)
var _integrale := Vector3.ZERO           ## rad·s : écart d'assiette cumulé (axes gardés)
var _t_freine := Vector3.ZERO            ## s : depuis quand il freine (axes lâchés)
var a_bout := 0.0                        ## en lecture : s depuis lesquelles, en l'air, il lui faut plus de LIMITE × ORDRE_MAX
                                         ## pour garder l'assiette (l'air est presque plus fort que lui : le pilote doit agir)
var pose := false                        ## en lecture : posé sur toutes ses roues (il ne garde rien)
var aide := Vector3.ZERO                 ## en lecture : ce qu'il ajoute aux ordres du pilote (axes commandés)
var _v_levage: Object = null             ## vaisseau dont il a sorti les moteurs de levage (il les rentrera)
var _t_besoin := 0.0                     ## s : le nez ne se lève pas malgré son aide
var _t_lache := 0.0                      ## s : manche lâché (en l'air ou reposé) depuis
var levage := false                      ## en lecture : il a sorti les moteurs de levage pour lever le nez
var levage_en_vol := false               ## en lecture : … et c'était en l'air (train sorti trop vite, en général)


## À appeler quand il ne sert plus (stabilisateur coupé, pilote automatique) : il repartira de l'assiette du moment.
## Les moteurs de levage qu'il avait sortis pour décoller rentrent.
func oublier() -> void:
	_vaisseau = null
	a_bout = 0.0
	_rentrer_levage()


## Ordres de rotation (tangage, lacet, roulis ; au-delà de ±1 = les gros moteurs aident) pour cette image.
## pilote : ordres du manche (−1..1, 0 = axe lâché). duree_s : durée de l'image (s de jeu).
func ordres(v, pilote: Vector3, duree_s: float) -> Vector3:
	aide = Vector3.ZERO
	if duree_s > DUREE_MAX:
		# temps accéléré : l'ancien stabilisateur seul, sur les axes lâchés
		_vaisseau = null
		_rentrer_levage()
		var s: Vector3 = v.ordres_stabilisateur(duree_s)
		return Vector3(pilote.x if pilote.x != 0.0 else s.x, pilote.y if pilote.y != 0.0 else s.y,
			pilote.z if pilote.z != 0.0 else s.z)
	var q: Quaternion = v.orientation
	if _vaisseau != v:
		if _v_levage != null and _v_levage != v:
			_rentrer_levage()
		_vaisseau = v
		_ref = q
		_etat = [FREINE, FREINE, FREINE]
		_w_voulu = v.omega
		_integrale = Vector3.ZERO
		_t_freine = Vector3.ZERO
		a_bout = 0.0
	pose = posee(v)
	var w: Vector3 = v.omega
	# réponse plus forte dans l'air épais et rapide (5.) : ressort × renfort, amortisseur × √renfort
	var renfort := 1.0
	var air = v.get("aero")
	if air != null:
		renfort += maxf(0.0, float(air.pression_dyn)) / PRESSION_RENFORT
	var gain := GAIN * sqrt(renfort)
	# écart entre l'orientation et l'assiette gardée (repère du vaisseau, rad) : rotation qui ramènerait le
	# vaisseau sur l'assiette gardée
	var e := rotation_vers(q, _ref)
	var o := Vector3.ZERO
	for k in 3:
		var a: float = v.couple_max[k] / maxf(v.inertie[k], 1e-9)   # rad/s² pour un ordre de 1
		if pilote[k] != 0.0:
			if _etat[k] != COMMANDE:
				_etat[k] = COMMANDE
				_w_voulu[k] = w[k]
			# la rotation qu'il aurait dans le vide, avec ce manche
			_w_voulu[k] = clampf(_w_voulu[k] + pilote[k] * a * duree_s, w[k] - ECART_MAX, w[k] + ECART_MAX)
			var plus := gain * (_w_voulu[k] - w[k])
			if v.au_sol and (k != 0 or (pose and plus < 0.0)):
				# au sol : la roue avant dirige (lacet), le train porte (roulis) ; posé, il ne pousse pas le nez
				# vers le bas (il ne ferait qu'écraser la roue avant)
				plus = 0.0
				_w_voulu[k] = w[k]
			aide[k] = plus
			o[k] = pilote[k] + plus
			e[k] = 0.0
			continue
		if _etat[k] == COMMANDE:
			_etat[k] = FREINE
			_t_freine[k] = 0.0
		if pose:
			_etat[k] = FREINE
			_t_freine[k] = 0.0
		elif _etat[k] == FREINE and (absf(w[k]) < SEUIL_TENIR or _t_freine[k] >= DUREE_FREINE):
			_etat[k] = TIENT
			e[k] = 0.0   # il garde l'assiette d'ici
		elif _etat[k] == TIENT and absf(e[k]) > TENUE_MAX:
			_etat[k] = FREINE   # trop loin (choc, rafale) : il freine, puis garde la nouvelle assiette
			_t_freine[k] = 0.0
		if _etat[k] == FREINE:
			_t_freine[k] += duree_s
		if _etat[k] != TIENT:
			e[k] = 0.0
			_integrale[k] = 0.0
		o[k] = -gain * w[k]
		if _etat[k] == TIENT:
			# ressort + amortisseur : ω² = a·kp, amortissement gain·a / (2ω) = AMORTI
			var kp := a * pow(GAIN * 0.5 / AMORTI, 2.0) * renfort
			o[k] += kp * e[k]
			# une force qui dure (l'air qui arrive par le dessus en montant, un moteur un peu décentré) laisserait
			# un petit écart : la part « cumulée » le rattrape (sans dépasser INTEGRALE_MAX)
			var ki := kp / DUREE_INTEGRALE
			if ki > 0.0:
				var sature := absf(o[k] + ki * _integrale[k]) >= ORDRE_MAX and signf(e[k]) == signf(_integrale[k])
				if not sature:
					_integrale[k] = clampf(_integrale[k] + e[k] * duree_s, -INTEGRALE_MAX / ki, INTEGRALE_MAX / ki)
				o[k] += ki * _integrale[k]
		if pose:
			o[k] = clampf(o[k], -1.0, 1.0)   # posé : comme avant (les petits propulseurs seuls)
			if absf(o[k]) < SEUIL_POSE:
				o[k] = 0.0   # (le sol le tient : les tout petits balancements sur les amortisseurs ne comptent pas)
	# l'assiette gardée suit le vaisseau sur les axes qu'il ne garde pas
	_ref = (q * _exp(e)).normalized()
	var au_max := false
	for k in 3:
		o[k] = snappedf(clampf(o[k], -ORDRE_MAX, ORDRE_MAX), PAS_ORDRE)
		# (sur les axes qu'il garde seul : quand le pilote tire le manche, il voit bien si le vaisseau répond)
		au_max = au_max or (pilote[k] == 0.0 and absf(o[k]) >= ORDRE_MAX * LIMITE)
	a_bout = a_bout + duree_s if au_max and not v.au_sol else 0.0
	_gerer_levage(v, pilote, o.x, duree_s)
	return o


## Décollage : au sol, le pilote tire le manche, son aide au tangage dépasse AIDE_LEVAGE depuis DUREE_LEVAGE (le nez
## ne se lève pas) → il sort les moteurs de levage, tuyère droite (VaisseauPhysique.sortir_levage) ; les gros moteurs
## aident alors à lever le nez (VaisseauPhysique._aide_moteurs s'en sert). En l'air, même chose s'il demande plus que
## les petits propulseurs pour lever le nez depuis DUREE_LEVAGE_VOL. Il les rentre quand ils ne servent plus depuis
## RENTRER_LEVAGE (manche lâché, ordre de tangage sous PEU_BESOIN, en l'air ou reposé). Si le pilote passe en vol
## vertical, c'est lui qui décide.
func _gerer_levage(v, pilote: Vector3, ordre_tangage: float, duree_s: float) -> void:
	if not v.has_method("sortir_levage"):
		return
	var fin: float = v.phase_levage()
	if fin <= 0.0:
		return
	if _v_levage == v and not v.levage_seul():
		_v_levage = null   # le pilote a pris la main (vol vertical, ou rentrés)
	elif _v_levage == null and v.levage_seul():
		_v_levage = v      # sortis avant (vol repris depuis une sauvegarde) : il s'en occupe
	levage = _v_levage == v
	if not levage:
		levage_en_vol = false
	var besoin := false
	var attente := DUREE_LEVAGE
	if v.au_sol:
		besoin = pilote.x > 0.0 and aide.x > AIDE_LEVAGE
	else:
		besoin = ordre_tangage > 1.0
		attente = DUREE_LEVAGE_VOL
	if besoin and v.vertical_consigne < fin:
		_t_besoin += duree_s
		if _t_besoin >= attente and not levage:
			v.sortir_levage(true)
			_v_levage = v
			levage = true
			levage_en_vol = not v.au_sol
	else:
		_t_besoin = 0.0
	# plus besoin d'eux depuis RENTRER_LEVAGE (manche lâché, en l'air ou reposé sur toutes ses roues) : il les rentre
	if pilote.x <= 0.0 and (pose or not v.au_sol) and ordre_tangage < PEU_BESOIN:
		_t_lache += duree_s
	else:
		_t_lache = 0.0
	if _v_levage == v and _t_lache >= RENTRER_LEVAGE:
		_rentrer_levage()


func _rentrer_levage() -> void:
	if _v_levage != null and is_instance_valid(_v_levage) and _v_levage.levage_seul():
		_v_levage.sortir_levage(false)
	_v_levage = null
	levage = false
	levage_en_vol = false
	_t_besoin = 0.0
	_t_lache = 0.0


## Vrai si le vaisseau repose sur toutes ses roues (ou sur sa coque, sans train) : le sol tient son assiette.
static func posee(v) -> bool:
	if not v.au_sol:
		return false
	if v.roues.is_empty() or v.train < 1.0:
		return true
	var c: PackedFloat64Array = v.compression_roues
	if c.size() < v.roues.size():
		return true
	for i in v.roues.size():
		if c[i] < COMPRESSION_POSE:
			return false
	return true


## Rotation (vecteur, rad, repère de l'orientation « de ») qui amène l'orientation « de » sur « vers ».
static func rotation_vers(de: Quaternion, vers: Quaternion) -> Vector3:
	var d := de.inverse() * vers
	if d.w < 0.0:
		d = -d
	var s := sqrt(maxf(0.0, 1.0 - d.w * d.w))
	if s < 1e-9:
		return Vector3(d.x, d.y, d.z) * 2.0
	return Vector3(d.x, d.y, d.z) / s * (2.0 * acos(clampf(d.w, -1.0, 1.0)))


static func _exp(r: Vector3) -> Quaternion:
	var a := r.length()
	if a < 1e-12:
		return Quaternion.IDENTITY
	return Quaternion(r / a, a)
