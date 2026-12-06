extends RefCounted
## La piste d'atterrissage devant le hangar (fil « hangar et piste », 06/12/2026).
##
## Avant, le vaisseau partait sur le sol naturel : des bosses et des cailloux de 1 à 2 m tous les quelques
## mètres (« les petites collines ») le faisaient taper et casser, et il ne pouvait pas décoller.
## Maintenant, la partie C++ de la planète (ArbreLumiere.definir_piste) aplanit le sol sur une piste de
## 2 km et une aire en béton devant le hangar. Le relief, le dessin, les ombres et la physique des roues lisent
## tous le même sol : la piste n'est pas un décor posé dessus, c'est le vrai terrain qui a été terrassé.
##
## Endroit : planète de vraie taille (Terre, 06/12/2026), cherché parmi 8 000 essais (côté jour, le matin,
## Soleil dans le dos à ± 40°, talus de côté doux) pour avoir peu de terre à déplacer : environ 12 m de
## remblai ou de déblai au plus, pente de la piste 0,5 %, 1 030 m d'altitude, 17° de latitude nord. Le
## Soleil est à 47° au-dessus de l'horizon au départ, dans le dos du pilote.
##
## Repère : s = distance le long de la piste (m) depuis le point de départ du vaisseau, t = sur le côté.
##   s de −100 à +20 : l'aire en béton (le hangar est juste derrière, s < −100) ;
##   s de +20 à +2 020 : la piste, 50 m de large, lignes blanches comme sur un aérodrome.

## Direction (depuis le centre de la planète, repère de la planète) du point de départ (s = 0).
const CENTRE := Vector3(0.535065293, 0.299496979, 0.789941013)
## Direction de la piste (le nez du vaisseau au départ), dans le plan du sol.
const AXE := Vector3(-0.8224798, 0.3982415, 0.4061168)
const PISTE_DEBUT := 20.0          # m
const PISTE_FIN := 2020.0          # m
const PISTE_DEMI_LARGEUR := 25.0   # m
const AIRE_DEBUT := -100.0         # m (la porte du hangar)
const AIRE_FIN := 20.0             # m
const AIRE_DEMI_LARGEUR := 60.0    # m
const MARGE := 150.0               # m : talus où le sol naturel rejoint la piste
const PENTE_MAX := 0.015           # 1,5 % au plus


## Aplanit le sol de cette planète (ArbreLumiere) autour de la piste. À appeler juste après configurer().
static func tracer(arbre: Object) -> void:
	if arbre == null or not arbre.has_method("definir_piste"):
		return
	arbre.definir_piste(PackedFloat64Array([CENTRE.x, CENTRE.y, CENTRE.z]), PackedFloat64Array([AXE.x, AXE.y, AXE.z]),
		PISTE_DEBUT, PISTE_FIN, PISTE_DEMI_LARGEUR, AIRE_DEBUT, AIRE_FIN, AIRE_DEMI_LARGEUR, MARGE, PENTE_MAX)


## Direction (repère de la planète) du point (s, t) de la piste.
static func direction(s: float, t: float, rayon: float) -> Vector3:
	var c := CENTRE.normalized()
	var a := (AXE - c * AXE.dot(c)).normalized()
	var cote := a.cross(c).normalized()
	return (c + (a * s + cote * t) / rayon).normalized()
