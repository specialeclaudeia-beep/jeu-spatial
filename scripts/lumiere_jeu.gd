extends Node3D
## Branchement du système de lumière dans le jeu (étape 8 du programme du système de lumière).
## Le système lui-même est dans scripts/lumiere/ (copie exacte de labo-lumiere/scripts/lumiere/).
## Ce nœud fait, dans le jeu, ce que labo.gd fait dans le labo :
## - le vrai Soleil (1 UA), l'étoile compagne, les étoiles de Yale et la Voie lactée (ciel) ;
## - la planète en rayons (partie C++), au relief réel, placée autour de l'œil en 64 bits ;
## - l'œil du pilote (pupille, adaptation, vision de nuit, halo), avec un posemètre qui voit aussi
##   le cockpit (rayons lancés sur les formes du vaisseau) ;
## - le vaisseau et le cockpit éclairés par la même lumière (scripts/lumiere/objet.gdshader), avec
##   les ombres du vaisseau sur lui-même (la seule lumière de Godot : le Soleil) ;
## - la lumière renvoyée par la planète, les lampes du vaisseau, la visière du casque.
##
## Repère : celui de la physique (centre de la planète = 0, axes fixes : le Soleil et les étoiles ne
## bougent pas). La planète TOURNE sur elle-même (angle_planete, donné par la physique) : ses morceaux
## sont dessinés tournés, et tout ce qui touche au sol passe dans son repère. Une petite lune (comme
## celle du labo) tourne autour d'elle : vraie gravité, retard de la lumière, éclipses.
## L'affichage est centré sur l'œil : la caméra est à l'origine, tout est placé autour d'elle.
## Si la partie C++ manque, preparer() renvoie false et le jeu garde son ancien affichage.

const Soleil = preload("res://scripts/lumiere/soleil.gd")
const Oeil = preload("res://scripts/lumiere/oeil.gd")
const ShaderCiel = preload("res://scripts/lumiere/ciel.gdshader")
const Planete = preload("res://scripts/lumiere/planete.gd")
const Etoiles = preload("res://scripts/lumiere/etoiles.gd")
const EtoileProche = preload("res://scripts/lumiere/etoile_proche.gd")
const ShaderEtoiles = preload("res://scripts/lumiere/etoiles.gdshader")
const Objets = preload("res://scripts/lumiere/objets.gd")
const Piste = preload("res://scripts/piste.gd")
const ChronoBoucle = preload("res://scripts/lumiere/chrono_boucle.gd")
const Reflets = preload("res://scripts/lumiere/reflets.gd")
const Orbite = preload("res://scripts/lumiere/orbite.gd")
const Lentille = preload("res://scripts/physique/lentille.gd")
const AtmoLumiere = preload("res://scripts/lumiere/atmosphere_lumiere.gd")
const Planetes = preload("res://scripts/galaxie/planetes.gd")
const AnneauxDessin = preload("res://scripts/anneaux/anneaux_dessin.gd")
const Anneaux = preload("res://scripts/galaxie/anneaux.gd")
const ArbresDessin = preload("res://scripts/forets/arbres_dessin.gd")

const GRAINE := 7                         # la même planète que dans le labo
const VERS_SOLEIL := Vector3(1.0, 0.25, 0.2)
const VERS_COMPAGNE := Vector3(-0.55, 0.35, -0.75)
const DISTANCE_COMPAGNE := 5.0            # UA
const FOND_CIEL := 2.0e-4                 # cd/m², comme le labo
const PART_DISQUE_ADAPTATION := 0.03      # voir labo.gd
const ALBEDO_PLANETE := 0.12              # part moyenne de lumière renvoyée par le sol
## La Lune à sa vraie taille (06/12/2026, avant : la petite lune du labo, 150 km à 6 000 km) : 1 737,4 km
## de rayon, à 384 400 km du centre de la planète (distance moyenne), masse de la vraie Lune (G × masse =
## 4 902,8 km³/s², roche de 3 344 kg/m³). Vue du sol, à peine plus grande que le Soleil (0,52° contre
## 0,53° : ses éclipses sont tout juste totales, comme les vraies). Un tour en 27,4 jours.
## Son orbite contient la direction du Soleil : une éclipse de Soleil et une de lune à chaque tour.
const RAYON_LUNE := 1737400.0
const GRAINE_LUNE := 23
const PLACES_LUNE := 512
const ORBITE_LUNE := 3.844e8
const MASSE_VOLUMIQUE_LUNE := 3344.0
const PHASE_LUNE := 1.2
## Distance la plus proche dessinée (profondeur logarithmique) : le cockpit est à 20 cm de l'œil.
const PRES := 0.02
## Caméra de Godot : seulement pour le vaisseau (la planète et les étoiles ne sont jamais coupées).
const CAMERA_PRES := 0.05
const CAMERA_LOIN := 5000.0
## Visière du casque : part de la lumière transmise (rouge, vert, bleu). Visière claire : polycarbonate
## (≈ 90 %) ; visière solaire : couche d'or (≈ 20 % du visible, plus de rouge que de bleu).
const VISIERES := [Vector3(1.0, 1.0, 1.0), Vector3(0.9, 0.9, 0.9), Vector3(0.32, 0.22, 0.09)]
const NOMS_VISIERES := ["sans casque", "visière claire", "visière solaire (or)"]
## Lampes du vaisseau (vraies intensités) : projecteur d'atterrissage sous le nez, lampe du cockpit.
const PROJECTEUR_INTENSITE := 60000.0     # cd (un phare d'atterrissage d'avion : 50 000 à 200 000)
const PROJECTEUR_POSITION := Vector3(0.0, -0.55, -4.6)   # repère du vaisseau (m)
const PROJECTEUR_AXE := Vector3(0.0, -0.45, -1.0)
const PROJECTEUR_COS := Vector2(0.94, 0.87)               # pleine lumière jusqu'à 20°, noir à 30°
const LAMPE_COCKPIT_INTENSITE := 4.0      # cd (petite lampe de lecture)
const LAMPE_COCKPIT_SEUIL := 30.0         # lux : en dessous, la lampe du cockpit s'allume toute seule
const LAMPE_LUMINANCE := 3000.0           # cd/m² de la petite surface de la lampe allumée
const TUYERE_LUMINANCE := 2.0e5           # cd/m² d'une tuyère à pleine poussée (gaz très chauds)

var rayon := 600000.0
var camera: Camera3D
var planete: MultiMeshInstance3D
var avec_planete := false
var soleil = Soleil.new()
var compagne = EtoileProche.new()
var oeil = Oeil.new()
var etoiles = Etoiles.new()
## La galaxie vue d'où l'on est (galaxie/ciel_jeu.gd) : pôle, centre, et lueur (fond, bande, bulbe en cd/m², largeur).
var pole_galaxie := Etoiles.pole_galaxie()
var centre_galaxie := Etoiles.centre_galaxie()
var fond_galaxie := Vector4(7.0e-5, 3.6e-4, 7.0e-4, 0.14)
var noeud_etoiles: MultiMeshInstance3D
## Einstein B : lumière courbée par un trou noir. Le 2e nœud d'étoiles dessine les images « de l'autre
## côté » (mêmes étoiles, même MultiMesh) ; il n'est visible que près d'un trou noir.
var noeud_etoiles_2: MultiMeshInstance3D
var lentille = Lentille.new()
var lentille_active := false
var lentille_autorisee := true       # faux : la lumière va tout droit (pour comparer)
var lentille_ms := 0.0
var mat_ciel: ShaderMaterial
var lumiere_soleil: DirectionalLight3D
var objets = Objets.new()
var chrono = ChronoBoucle.new()
var reflets = Reflets.new()
var temps := 0.0

## État visible (instruments, tests).
var pos_oeil := PackedFloat64Array([0.0, 0.0, 0.0])   # m, repère de la physique, 64 bits
var altitude_oeil := 0.0
var luminance_vue := 1.0
var part_visible := 1.0              # disque du Soleil visible depuis le vaisseau (planète + relief)
var ombre_relief := 1.0
var eclairement_vaisseau := 0.0      # lux du Soleil reçus par le vaisseau, face à lui
var visiere := 1                     # 0 sans casque, 1 claire, 2 solaire
var vue_interieure := true           # vue extérieure : la caméra n'est pas dans le casque (pas de visière)
## Allègement selon la caméra (04/12/2026, idée de Gwenaël) : on ne calcule que ce que la caméra peut voir.
## Vue pilote : les effets de l'œil (halo, couronne, image fantôme, vision de nuit) et les reflets qui
## arrivent dans les yeux (verrière, visière, cockpit) ; la coque, dehors, ne calcule pas les reflets de ce
## qui l'entoure. Vue extérieure : c'est une caméra, pas un œil (ni halo, ni vision de nuit, ni visière),
## et seulement les reflets sur la coque (pas de sonde du cockpit). false = tout, partout (ancien calcul).
var alleger := true
var projecteur := false
var lampe_cockpit := false
var _premier := true
## Atmosphère (programme de départ) : l'air de la planète dans la lumière (ciel bleu, couchers de
## soleil, brume, Soleil rougi sur le vaisseau). atmosphere = faux : comme avant (pour comparer).
var atmosphere := true
var atmo = AtmoLumiere.new()
var soleil_filtre := Vector3.ONE      # part de la lumière du Soleil qui arrive au vaisseau à travers l'air
var lux_ciel := Vector3.ZERO          # lux du ciel sur une surface tournée vers le haut, au vaisseau
var _part_eclipse := 1.0
const ATMO_POINTS_CIEL := 10          # points de calcul sur chaque chemin de lumière du ciel
const ATMO_POINTS_POSE := 4           # même chose pour le posemètre (processeur)
var _e_autre := 0.0                  # lux venus d'ailleurs que du Soleil sur le cockpit (dernier posemètre)
var _soleil_cache := false           # Soleil caché par la coque, vu de l'œil
var reflet_visiere := Vector3.ZERO   # étape 9 : voile renvoyé par la visière (cd/m²)
## Temps de chaque partie du calcul (ms, dernière image) : pour trouver ce qui ralentit.
var ms_parties := {}
const COUCHE_PLANETE := 1 << 18
const COUCHE_LUNE := 1 << 19
const ALTITUDE_OMBRE_SOL := 400.0    # m : plus haut, l'ombre du vaisseau (200 m au plus) n'atteint pas le sol
var _ombre_sol := true
## Étape 6 (sol) : même chose sur la lune. Près de son sol, la lune entre dans la lumière de Godot et
## reçoit l'ombre du vaisseau ; ses montagnes peuvent aussi cacher le Soleil au vaisseau.
var altitude_lune := INF             # m, de l'œil au sol de la lune
var _ombre_lune := false
var ombre_relief_lune := 1.0
const ALTITUDE_RELIEF_LUNE := 50000.0   # m : plus haut, les montagnes de la lune ne cachent rien d'utile
const POSE_CHAQUE := 8             # posemètre réparti sur 8 images (~0,13 s à 60 i/s)
var _pose_compte := 0
var _pose_echantillons := PackedFloat32Array()
var _pose_cases := PackedFloat32Array()
var _pose_directions := PackedVector3Array()
var _pose_poids := PackedFloat32Array()
var _t_us := 0
var ms_reflets := 0.0                # temps de calcul des reflets (ms, dernière image)
# rotation de la planète et lune (donnés par la physique à chaque image)
var angle_planete := 0.0             # rad : de combien la planète a tourné autour de Y
var temps_astres := 0.0              # s : horloge de l'univers (orbite de la lune)
var lune: MultiMeshInstance3D
var orbite = Orbite.new()
var chrono_lune = ChronoBoucle.new()
var pos_lune := PackedFloat64Array([ORBITE_LUNE, 0.0, 0.0])   # où l'œil VOIT la lune (repère de la physique)
var rot_lune := Basis.IDENTITY
var retard_lune := 0.0
var oeil_lune := PackedFloat64Array([0.0, 0.0, 0.0])          # l'œil dans le repère de la lune
var oeil_planete := PackedFloat64Array([0.0, 0.0, 0.0])       # l'œil dans le repère de la planète (qui tourne)


## Prépare tout. Faux si la partie C++ manque (le jeu garde alors son ancien affichage).
## gm_planete : G × masse de la planète (m³/s²), pour l'orbite de la lune.
# =====================================================================
# ÉTAPE 3 DES PLANÈTES : LE MONDE OÙ L'ON EST
# =====================================================================
## Sur une planète d'une autre étoile, elle remplace la Terre dans tout le système de lumière : même dessin
## en rayons (partie C++, avec sa taille, son relief et ses couleurs), mêmes ombres, même posemètre, son air
## à elle pour le ciel. La Terre et la Lune, restées chez nous à des années-lumière, sont cachées.
## Le dessin reste centré sur la planète où l'on est ; base_monde = ses axes (Y = son axe de rotation) vus
## dans les axes du dessin ; oeil_monde = l'œil dans ses axes (64 bits, donné par la physique).
var visite := {}                        # la planète visitée (planetes.gd), vide = chez nous
var base_monde := Basis.IDENTITY
## Les anneaux de la géante visitée (scripts/anneaux/anneaux_dessin.gd), ou null.
var anneaux: Node3D = null
## Les arbres de la planète visitée (étape 6 : scripts/forets/arbres_dessin.gd), ou null.
var arbres: Node3D = null
var arbres_actifs := true               # paramètres du jeu (11/12/2026) : faux = pas de forêts dessinées
var _an_q0 := Vector3.ZERO
var _an_n := Vector3.UP
var _an_s := Vector3.UP
var _an_e := 0.0
var oeil_monde := PackedFloat64Array()
var air_monde := true                   # faux : la planète où l'on est n'a pas d'air
var _planete_maison: MultiMeshInstance3D
var _lune_maison: MultiMeshInstance3D
var _rayon_maison := 0.0
var _optique := {}
var _rayon_cache := 600000.0            # m : la boule qui cache les étoiles (voir mettre_a_jour)
## Étape 4 des planètes : niveau de la mer de la planète visitée (m, comme le relief ; -1e30 = pas de mer) et
## mer liquide (false = banquise, que la physique voit comme un sol).
var niveau_mer := -1.0e30
var mer_liquide := false
var _h_relief := 12000.0                # m : les plus hautes montagnes (pour la profondeur du dessin)


func visiter(p: Dictionary) -> void:
	if p.is_empty():
		revenir_maison()
		return
	if not visite.is_empty() and String(visite.get("nom", "")) == String(p.get("nom", "")):
		return
	if not avec_planete:
		return
	if visite.is_empty():
		_planete_maison = planete
		_lune_maison = lune
		_rayon_maison = rayon
	elif planete != _planete_maison:
		planete.queue_free()
	var pv = Planete.new()
	pv.name = "PlaneteVisitee"
	if not pv.preparer(Planetes.rayon_m(p), Planetes.graine_relief(p)):
		pv.free()
		return
	var asp := Planetes.aspect(p)
	if p.has("forme_cpp") and pv.arbre.has_method("regler_forme"):
		pv.arbre.regler_forme(p["forme_cpp"])   # astéroïde : patate, toupie ou double (asteroides.gd)
	pv.arbre.regler_aspect(asp[0], asp[1])
	_h_relief = 12000.0 * maxf(float(asp[0]), 0.1)
	if p.has("couleurs"):
		_h_relief = pv.arbre.get_relief_max() + 1.0   # un astéroïde : ses bosses suivent sa taille (voir asteroides.gd)
	# étape 4 des planètes : plaques (continents, fonds, chaînes, îles) et mer (niveau selon l'eau)
	niveau_mer = -1.0e30
	mer_liquide = false
	var mr := Planetes.mers(p)
	if not mr.is_empty():
		var res: PackedFloat64Array = pv.arbre.regler_mers(int(mr["plaques"]), float(mr["continents"]),
			float(mr["volume"]), int(mr["genre"]))
		niveau_mer = res[0]
		mer_liquide = int(mr["genre"]) == 1
		p["niveau_mer"] = res[0]
		p["mer_liquide"] = mer_liquide
		p["part_mer"] = res[1]
		_h_relief += 12000.0 * float(asp[0])
		# étape 5 : climat, rivières creusées dans le sol, lacs, couleurs (neige, forêts, prairies, déserts)
		var cl := Planetes.climat(p)
		if not cl.is_empty() and pv.arbre.has_method("regler_climat"):
			var rc: PackedFloat64Array = pv.arbre.regler_climat(cl)
			if rc.size() >= 7:
				p["climat"] = {"rivieres": int(rc[0]), "lacs": int(rc[1]), "foret": rc[2], "desert": rc[3],
					"glace": rc[4], "debit_max": rc[5], "ms": rc[6]}
	add_child(pv)
	pv.layers = COUCHE_PLANETE
	_planete_maison.visible = false
	if _lune_maison:
		_lune_maison.visible = false
	lune = null
	planete = pv
	rayon = Planetes.rayon_m(p)
	_optique = Planetes.optique(p)
	air_monde = not _optique.is_empty()
	atmo.regler(_optique)
	visite = p
	_retirer_anneaux()
	if arbres_actifs and p.has("climat") and float(p["climat"]["foret"]) > 0.0 and pv.arbre.has_method("arbres_autour"):
		arbres = ArbresDessin.new()
		arbres.name = "Arbres"
		arbres.regler(pv.arbre)
		add_child(arbres)
	var an: Dictionary = p.get("anneaux", {})
	if not an.is_empty():
		anneaux = AnneauxDessin.new()
		anneaux.name = "Anneaux"
		anneaux.regler(an, Planetes.graine_relief(p), Planetes.gm(p), rayon)
		add_child(anneaux)
		pv.materiau.set_shader_parameter("anneau_profil", anneaux.texture_profil)
		pv.materiau.set_shader_parameter("anneau_bords", Vector2(float(an["r_int"]), float(an["r_ext"])))
	planete.materiau.set_shader_parameter("sans_lumiere_godot", not _ombre_sol)
	_pose_echantillons.clear()
	_premier = true


func _retirer_anneaux() -> void:
	if anneaux:
		anneaux.queue_free()
		anneaux = null
	if arbres:
		arbres.queue_free()
		arbres = null


func revenir_maison() -> void:
	if visite.is_empty():
		return
	if planete != _planete_maison:
		planete.queue_free()
	planete = _planete_maison
	lune = _lune_maison
	planete.visible = true
	if lune:
		lune.visible = true
	rayon = _rayon_maison
	_h_relief = 12000.0
	niveau_mer = -1.0e30
	mer_liquide = false
	_optique = {}
	air_monde = true
	atmo.regler({})
	visite = {}
	_retirer_anneaux()
	base_monde = Basis.IDENTITY
	oeil_monde = PackedFloat64Array()
	planete.materiau.set_shader_parameter("sans_lumiere_godot", not _ombre_sol)
	_pose_echantillons.clear()
	_premier = true


func preparer(p_camera: Camera3D, p_rayon: float, gm_planete := 0.0) -> bool:
	camera = p_camera
	rayon = p_rayon
	var s0 := VERS_SOLEIL.normalized()
	orbite.configurer(gm_planete if gm_planete > 0.0 else Orbite.gm_boule(p_rayon, 3000.0), ORBITE_LUNE, s0,
		Vector3.UP.cross(s0))
	orbite.phase = PHASE_LUNE
	if not Planete.cpp_disponible():
		return false
	soleil.position = _loin(VERS_SOLEIL, Soleil.UA)
	compagne.position = _loin(VERS_COMPAGNE, DISTANCE_COMPAGNE * Soleil.UA)

	var ciel := Sky.new()
	var table := Etoiles.table_corps_noir()
	mat_ciel = ShaderMaterial.new()
	mat_ciel.shader = ShaderCiel
	mat_ciel.set_shader_parameter("corps_noir", table)
	ciel.sky_material = mat_ciel
	ciel.radiance_size = Sky.RADIANCE_SIZE_32
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = ciel
	env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR   # l'œil fait lui-même ce travail
	var monde := WorldEnvironment.new()
	monde.name = "Monde"
	monde.environment = env
	add_child(monde)

	planete = Planete.new()
	planete.name = "Planete"
	avec_planete = planete.preparer(rayon, GRAINE)
	if not avec_planete:
		planete.free()
		planete = null
		return false
	# la piste d'atterrissage devant le hangar : le sol y est aplani (dessin, ombres et physique, scripts/piste.gd)
	Piste.tracer(planete.arbre)
	add_child(planete)

	lune = Planete.new()
	lune.name = "Lune"
	if lune.preparer(RAYON_LUNE, GRAINE_LUNE, PLACES_LUNE):
		lune.max_par_image = 48
		lune.budget_eclairer_ms = 1.5
		add_child(lune)
	else:
		lune.free()
		lune = null

	if etoiles.charger():
		noeud_etoiles = etoiles.creer_noeud(ShaderEtoiles, table)
		add_child(noeud_etoiles)
		noeud_etoiles_2 = MultiMeshInstance3D.new()
		noeud_etoiles_2.name = "Etoiles_images_secondaires"
		noeud_etoiles_2.multimesh = noeud_etoiles.multimesh
		noeud_etoiles_2.custom_aabb = noeud_etoiles.custom_aabb
		noeud_etoiles_2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m2 := (noeud_etoiles.material_override as ShaderMaterial).duplicate() as ShaderMaterial
		m2.set_shader_parameter("image_secondaire", true)
		noeud_etoiles_2.material_override = m2
		noeud_etoiles_2.visible = false
		add_child(noeud_etoiles_2)

	# La seule lumière de Godot : le Soleil, pour les ombres du vaisseau sur lui-même ET sur le sol
	# (planete.gdshader). Son intensité ne sert pas (objet.gdshader et planete.gdshader calculent la vraie
	# lumière) ; seules sa direction et son ombre comptent. Deux zones : 0-20 m, fine, pour le cockpit ;
	# 20-200 m pour l'ombre sur le sol. Au-delà de ~170 m, l'ombre d'un fuselage de 1,6 m de large n'a
	# plus de cœur noir (le disque du Soleil, 0,53°, déborde de chaque côté) : elle s'efface doucement de
	# 160 à 200 m, à peu près comme la vraie.
	lumiere_soleil = DirectionalLight3D.new()
	lumiere_soleil.name = "OmbresSoleil"
	lumiere_soleil.light_energy = 1.0
	lumiere_soleil.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	lumiere_soleil.shadow_enabled = true
	# Carte d'ombre 2048 × 2048 (au lieu de 4096 par défaut) : mesuré sur le PC de Gwenaël (Intel UHD),
	# 47 → 78 images/s en vue extérieure, presque autant que sans ombres (87). Loin du sol (une seule
	# zone de 12 m en cockpit, 40 m dehors), ça fait encore un point de carte tous les 0,6 à 2 cm.
	RenderingServer.directional_shadow_atlas_set_size(CARTE_OMBRE, true)
	lumiere_soleil.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	lumiere_soleil.directional_shadow_max_distance = 200.0
	lumiere_soleil.directional_shadow_split_1 = 0.1
	lumiere_soleil.directional_shadow_fade_start = 0.8
	lumiere_soleil.shadow_bias = 0.03
	lumiere_soleil.shadow_normal_bias = 1.0
	add_child(lumiere_soleil)
	# Les astres ont leur propre couche : la planète n'entre dans la lumière de Godot (une passe de dessin
	# de plus, ~9 ms sur un PC modeste) que près du sol, là où l'ombre du vaisseau peut tomber dessus ;
	# la lune n'y entre jamais.
	if planete:
		planete.layers = COUCHE_PLANETE
	if lune:
		lune.layers = COUCHE_LUNE
		lune.materiau.set_shader_parameter("sans_lumiere_godot", true)
	lumiere_soleil.light_cull_mask = 0xFFFFF & ~COUCHE_LUNE
	_regler_ombre_sol(true)

	reflets.preparer()

	camera.near = CAMERA_PRES
	camera.far = CAMERA_LOIN
	_g("planete_rayon", rayon)
	_g("atmo_points_ciel", ATMO_POINTS_CIEL)
	_g("planete_albedo", ALBEDO_PLANETE)
	_g("affichage_pres", PRES)
	return true


static func _loin(d: Vector3, distance: float) -> PackedFloat64Array:
	var n := d.normalized()
	return PackedFloat64Array([float(n.x) * distance, float(n.y) * distance, float(n.z) * distance])


## Les matières du vaisseau (ou du cockpit) passent au système de lumière.
func ajouter_objets(racine: Node3D, reference: Node3D, exterieur := false) -> void:
	var avant: int = objets.materiaux.size()
	objets.convertir(racine, reference)
	if exterieur:
		for k in range(avant, objets.materiaux.size()):
			(objets.materiaux[k] as ShaderMaterial).set_shader_parameter("exterieur", true)


## Atmosphère, échauffement : la coque brille selon la température de son nez (corps noir : σT⁴ × la
## part que l'œil voit). vent = direction d'où vient l'air (repère de la physique).
const EMISSIVITE_COQUE := 0.85
var luminance_chaleur := 0.0          # cd/m² du nez (affichage, tests)


func regler_chaleur(t_nez: float, vent: Vector3) -> void:
	var lum_rgb := Vector3.ZERO
	luminance_chaleur = 0.0
	if t_nez > 600.0 and vent != Vector3.ZERO:
		var cn: Color = Etoiles.corps_noir(t_nez)
		luminance_chaleur = EMISSIVITE_COQUE * 5.670374e-8 * pow(t_nez, 4.0) / PI * 93.0 * cn.a
		lum_rgb = Vector3(cn.r, cn.g, cn.b) * luminance_chaleur
	_g("objets_chaleur", lum_rgb)
	_g("objets_vent", vent.normalized() if vent != Vector3.ZERO else Vector3.FORWARD)


## Hauteur du sol (m au-dessus du rayon) dans la direction (x, y, z) depuis le centre (64 bits),
## repère de la physique (la planète a tourné de angle_planete).
func hauteur_sol(x: float, y: float, z: float) -> float:
	if not avec_planete:
		return 0.0
	if not visite.is_empty():
		return planete.hauteur_sol(_dans_repere(base_monde * Basis(Vector3.UP, angle_planete), x, y, z))
	var c := cos(angle_planete)
	var s := sin(angle_planete)
	return planete.hauteur_sol(PackedFloat64Array([c * x - s * z, y, s * x + c * z]))


## Étape 5 des planètes : surface de l'eau liquide sous la direction (x, y, z) (repère de la planète) : la mer,
## un lac, une rivière, un étang ; -1e30 s'il n'y en a pas (la physique s'en sert pour flotter).
func niveau_eau_planete(x: float, y: float, z: float) -> float:
	if not avec_planete or visite.is_empty() or not planete.arbre.has_method("niveau_eau"):
		return niveau_mer if mer_liquide else -1.0e30
	return float(planete.arbre.niveau_eau(PackedFloat64Array([x, y, z])))


## Étape 6 : les arbres autour du point « autour » (repère de la planète), voir ArbreLumiere.arbres_autour.
func arbres_planete(autour: PackedFloat64Array, r: float, n: int) -> PackedFloat64Array:
	if not avec_planete or visite.is_empty() or not planete.arbre.has_method("arbres_autour"):
		return PackedFloat64Array()
	return planete.arbre.arbres_autour(autour, r, n)


## Même chose, (x, y, z) donné dans le repère de la planète (pour la physique, qui fait elle-même la rotation).
func hauteur_sol_planete(x: float, y: float, z: float) -> float:
	if not avec_planete:
		return 0.0
	return planete.hauteur_sol(PackedFloat64Array([x, y, z]))


## G × masse de la lune (m³/s²), pour la gravité du vaisseau.
func gm_lune() -> float:
	return Orbite.gm_boule(RAYON_LUNE, MASSE_VOLUMIQUE_LUNE) if lune else 0.0


## Vraie position de la lune au temps t (repère de la physique), pour la gravité du vaisseau.
func position_lune(t: float) -> PackedFloat64Array:
	return orbite.position(t)


## Position et orientation de la lune telles que l'œil les VOIT (retard de la lumière compris).
func _placer_lune() -> void:
	# Étape 6 (sol) : on compte le retard depuis le sol le plus proche, pas depuis le centre. Le centre
	# est 1 737 km plus loin (5,8 ms de lumière, pendant lesquels la lune avance de 6 m) : posé, le sol
	# dessiné serait décalé de 6 m par rapport au sol où roulent les roues. De loin, ça ne se voit pas.
	retard_lune = maxf(orbite.retard(temps_astres, pos_oeil) - RAYON_LUNE / Etoiles.C, 0.0)
	var t_vu := temps_astres - retard_lune
	pos_lune = orbite.position(t_vu)
	# Elle montre toujours la même face à la planète : elle tourne sur elle-même une fois par tour.
	var normale: Vector3 = orbite.u.cross(orbite.v).normalized()
	rot_lune = Basis(normale, orbite.angle(t_vu))
	oeil_lune = _dans_repere(rot_lune, pos_oeil[0] - pos_lune[0], pos_oeil[1] - pos_lune[1], pos_oeil[2] - pos_lune[2])


## Vecteur du repère de la physique → repère d'un astre tourné de b (en 64 bits : transposée).
static func _dans_repere(b: Basis, dx: float, dy: float, dz: float) -> PackedFloat64Array:
	return PackedFloat64Array([b.x.x * dx + b.x.y * dy + b.x.z * dz, b.y.x * dx + b.y.y * dy + b.y.z * dz,
		b.z.x * dx + b.z.y * dy + b.z.z * dz])


## Une image. oeil64 = position de l'œil (repère de la physique, m, 64 bits) ; vitesse = du vaisseau
## (m/s) ; base = orientation du vaisseau ; oeil_local = œil dans le repère du vaisseau ; gaz = part
## de la poussée des moteurs (0 à 1, pour la lueur des tuyères) ; delta = temps réel (s).
func mettre_a_jour(delta: float, oeil64: PackedFloat64Array, vitesse: Vector3, base: Basis,
		oeil_local: Vector3, gaz := 0.0) -> void:
	temps += delta
	pos_oeil = oeil64
	_t_us = Time.get_ticks_usec()
	var rel64 := PackedFloat64Array([-oeil64[0], -oeil64[1], -oeil64[2]])
	var d := sqrt(oeil64[0] * oeil64[0] + oeil64[1] * oeil64[1] + oeil64[2] * oeil64[2])
	var rel := Vector3(rel64[0], rel64[1], rel64[2])

	# Profondeur logarithmique jusqu'aux montagnes derrière l'horizon (comme le labo).
	var h := _h_relief
	var bas := rayon - h
	var loin := sqrt(maxf(d * d - bas * bas, 0.0)) + sqrt((rayon + h) ** 2 - bas * bas) + 1000.0
	var rot_planete := Basis(Vector3.UP, angle_planete)
	if visite.is_empty():
		oeil_planete = _dans_repere(rot_planete, oeil64[0], oeil64[1], oeil64[2])
		altitude_oeil = d - rayon - hauteur_sol(oeil64[0], oeil64[1], oeil64[2])
	else:
		rot_planete = base_monde * rot_planete
		if oeil_monde.size() == 3:
			# l'œil dans le repère tournant de la planète, en 64 bits (comme la physique)
			var c := cos(angle_planete)
			var sn := sin(angle_planete)
			oeil_planete = PackedFloat64Array([c * oeil_monde[0] - sn * oeil_monde[2], oeil_monde[1], sn * oeil_monde[0] + c * oeil_monde[2]])
		else:
			oeil_planete = _dans_repere(rot_planete, oeil64[0], oeil64[1], oeil64[2])
		altitude_oeil = d - rayon - planete.hauteur_sol(oeil_planete)
		if arbres:
			arbres.mettre_a_jour(rot_planete, oeil_planete, altitude_oeil)
	if lune:
		_placer_lune()
		loin = maxf(loin, sqrt((pos_lune[0] - oeil64[0]) ** 2 + (pos_lune[1] - oeil64[1]) ** 2
			+ (pos_lune[2] - oeil64[2]) ** 2) + RAYON_LUNE * 1.1)
	var rel_lune := Vector3(pos_lune[0] - oeil64[0], pos_lune[1] - oeil64[1], pos_lune[2] - oeil64[2])
	# Vitesse de l'œil : aberration et Doppler (invisibles aux vitesses du jeu, < 1/10 de pixel).
	var beta := vitesse / Etoiles.C
	if beta.length() < 0.1 * deg_to_rad(camera.fov) / maxf(get_viewport().get_visible_rect().size.y, 1.0):
		beta = Vector3.ZERO
	# Einstein A2 : la planète est vue là où sa lumière est partie, jusqu'à γ(1 + β) fois plus loin.
	planete.vitesse_oeil = beta
	if beta != Vector3.ZERO:
		var b := minf(beta.length(), 0.999999)
		loin *= (1.0 + b) / sqrt(1.0 - b * b)
	if anneaux:
		loin = maxf(loin, d + float(anneaux.an["r_ext"]))   # les anneaux, jusqu'à leur bord le plus loin
	planete.profondeur_pres = PRES
	planete.profondeur_loin = loin
	var rs := RenderingServer
	_g("affichage_loin", loin)
	_g("planete_centre", rel)
	planete.rotation_astre = rot_planete
	# les nuages (07/12/2026) : du repère d'affichage vers celui de la planète (qui tourne avec elle)
	_g("nuages_rot_x", rot_planete.x)
	_g("nuages_rot_y", rot_planete.y)
	_g("nuages_rot_z", rot_planete.z)
	if lune:
		var o := _dans_repere(rot_planete, pos_lune[0], pos_lune[1], pos_lune[2])
		planete.occulteur = PackedFloat64Array([o[0], o[1], o[2], RAYON_LUNE])
	_regler_ombre_sol(altitude_oeil < ALTITUDE_OMBRE_SOL)
	if lune:
		altitude_lune = sqrt(rel_lune.x * rel_lune.x + rel_lune.y * rel_lune.y + rel_lune.z * rel_lune.z) \
			- RAYON_LUNE - lune.hauteur_sol(oeil_lune)
		_regler_ombre_lune(altitude_lune < ALTITUDE_OMBRE_SOL)
	_regler_zones_ombre()
	_partie("préparation")
	planete.mettre_a_jour(camera, oeil_planete, rel64, temps, chrono,
		Vector4(rel_lune.x, rel_lune.y, rel_lune.z, RAYON_LUNE if lune else 0.0))
	_partie("planète")
	if lune:
		lune.profondeur_pres = PRES
		lune.profondeur_loin = loin
		lune.rotation_astre = rot_lune
		lune.vitesse_oeil = beta
		var c := _dans_repere(rot_lune, -pos_lune[0], -pos_lune[1], -pos_lune[2])
		lune.occulteur = PackedFloat64Array([c[0], c[1], c[2], rayon])
		lune.mettre_a_jour(camera, oeil_lune, PackedFloat64Array([rel_lune.x, rel_lune.y, rel_lune.z]), temps,
			chrono_lune, Vector4(rel.x, rel.y, rel.z, rayon))

	_partie("lune")
	# Le Soleil vu du vaisseau : direction, éclairement, part visible (planète + relief proche).
	var s: Vector3 = soleil.direction(oeil64)
	var e: float = soleil.eclairement(oeil64)
	var alpha: float = soleil.rayon_angle(oeil64)
	# la boule qui cache le Soleil : la planète, mais jamais plus haute que le sol sous l'œil (dans une vallée
	# sous le « niveau de la mer », l'œil serait sinon « dans » la planète ; le relief proche est compté à part)
	_rayon_cache = minf(rayon, d - altitude_oeil - 1.0)
	part_visible = soleil.part_visible(oeil64, PackedFloat64Array([0.0, 0.0, 0.0]), _rayon_cache)
	_part_eclipse = 1.0
	if lune:
		# Deux astres peuvent cacher le Soleil : on retire la part cachée par chacun (éclipse par la lune).
		_part_eclipse = soleil.part_visible(oeil64, pos_lune, RAYON_LUNE)
		part_visible = clampf(part_visible + _part_eclipse - 1.0, 0.0, 1.0)
	ombre_relief = _ombre_relief(oeil64, s, alpha) if part_visible > 0.0 else 0.0
	ombre_relief_lune = 1.0
	if lune and part_visible > 0.0 and altitude_lune < ALTITUDE_RELIEF_LUNE:
		ombre_relief_lune = _ombre_relief_lune(oeil64, s, alpha)
		ombre_relief = minf(ombre_relief, ombre_relief_lune)
	_partie("ombre du relief")
	var vis := part_visible * ombre_relief
	_regler_atmosphere(rel, s, e)
	eclairement_vaisseau = e * vis * AtmoLumiere.lum(soleil_filtre)
	var sc: Vector3 = compagne.direction(oeil64)
	var ec: float = compagne.eclairement(oeil64)
	var vis_c := _part_sphere(oeil64, sc, compagne.rayon_angle(oeil64))
	_g("soleil_direction", s)
	_g("soleil_eclairement", e)
	_g("soleil_luminance", Soleil.luminance_centre() * soleil.facteur_eclat)
	_g("soleil_rayon_angle", alpha)
	var c: Color = soleil.couleur_vue
	_g("soleil_couleur", Vector3(c.r, c.g, c.b))
	_g("objets_soleil_visible", vis)
	_g("objets_compagnon_visible", vis_c)
	_g("compagnon_direction", sc)
	_g("compagnon_eclairement", ec)
	_g("compagnon_luminance", compagne.luminance_moyenne() if compagne.allumee else 0.0)
	_g("compagnon_rayon_angle", compagne.rayon_angle(oeil64))
	_g("compagnon_temperature", compagne.temperature)
	var cc: Color = compagne.couleur()
	_g("compagnon_couleur", Vector3(cc.r, cc.g, cc.b))
	_g("ciel_pole_galaxie", pole_galaxie)
	_g("ciel_centre_galaxie", centre_galaxie)
	_g("ciel_galaxie_fond", fond_galaxie)
	_g("oeil_vitesse", beta)
	var vu: Array = Etoiles.aberration(s, beta)
	_g("soleil_direction_vue", vu[0])
	if anneaux:
		_an_q0 = -rel
		_an_n = base_monde.y.normalized()
		_an_s = s
		_an_e = e
		planete.materiau.set_shader_parameter("anneau_normale", _an_n)
		var oe := oeil_monde if oeil_monde.size() == 3 else _dans_repere(base_monde, oeil64[0], oeil64[1], oeil64[2])
		anneaux.mettre_a_jour(rel, base_monde, oe, temps_astres, e, s)
	if noeud_etoiles:
		for nd in [noeud_etoiles, noeud_etoiles_2]:
			var m := nd.material_override as ShaderMaterial
			m.set_shader_parameter("halo", 1.0 if oeil.halo else 0.0)
			m.set_shader_parameter("distance_dessin", sqrt(camera.near * camera.far))

	# La lumière de Godot suit le Soleil (seulement pour l'ombre).
	lumiere_soleil.basis = Basis.looking_at(-s, Vector3.UP if absf(s.y) < 0.99 else Vector3.RIGHT)
	# (toujours allumée : sans elle, Godot ne calcule plus la lumière des objets, même celle des lampes)

	_partie("Soleil et ciel")
	_regler_lampes(base, oeil_local, gaz)
	_partie("lampes")
	var filtre: Vector3 = VISIERES[visiere_portee()]
	_g("oeil_filtre", filtre)

	# L'œil : posemètre (planète, ciel, cockpit), puis adaptation.
	luminance_vue = _poser(rel, s, e, alpha, vis, ec * vis_c, sc, base, oeil_local)
	_partie("posemètre")
	_mettre_a_jour_reflets(s, e, alpha, vis, base, oeil_local, filtre)
	_partie("reflets")
	if _premier:
		oeil.equilibrer(luminance_vue)
		_premier = false
	oeil.avancer(luminance_vue, delta)
	_g("oeil_gain", oeil.gain())
	_g("oeil_nuit", oeil.nuit() if effets_oeil() else 0.0)
	var b := camera.global_transform.basis
	_g("oeil_droite", b.x)
	_g("oeil_haut", b.y)
	_g("oeil_pixel_angle", deg_to_rad(camera.fov) / maxf(get_viewport().get_visible_rect().size.y, 1.0))
	_placer_points_lointains(oeil64)
	_partie("œil")


## Grandes distances : de loin, la planète et la lune font moins d'un pixel ; leurs triangles de lumière
## disparaissent. Comme les vraies planètes vues de la Terre, on les voit alors comme un point brillant :
## lumière du Soleil renvoyée par une boule mate (albédo de la planète, phase selon l'angle Soleil-astre-œil,
## loi de Lambert), en 1/distance². Le point s'allume doucement quand le disque passe sous 3 pixels.
var lux_points := PackedFloat64Array([0.0, 0.0])   # éclairement reçu de chaque point (tests, affichage)


static func phase_lambert(alpha: float) -> float:
	return (sin(alpha) + (PI - alpha) * cos(alpha)) / PI


## Éclairement (lux) reçu à l'œil d'une boule mate de rayon r, au centre c, éclairée par le Soleil.
func lux_astre(oeil: PackedFloat64Array, c: PackedFloat64Array, r: float, albedo: float) -> float:
	var vo := Vector3(oeil[0] - c[0], oeil[1] - c[1], oeil[2] - c[2])
	var d := vo.length()
	if d <= r:
		return 0.0
	var vs: Vector3 = soleil.direction(c)
	var alpha := vs.angle_to(vo)
	# albédo géométrique d'une boule de Lambert : 2/3 de son albédo
	return soleil.eclairement(c) * (2.0 / 3.0) * albedo * phase_lambert(alpha) * (r / d) * (r / d)


var points_lointains := true          # faux : pas de point (pour comparer)


func _placer_points_lointains(oeil64: PackedFloat64Array) -> void:
	if noeud_etoiles == null:
		return
	var mm: MultiMesh = noeud_etoiles.multimesh
	var i0: int = etoiles.nombre
	var pixel := deg_to_rad(camera.fov) / maxf(get_viewport().get_visible_rect().size.y, 1.0)
	var astres := [[PackedFloat64Array([0.0, 0.0, 0.0]), rayon, ALBEDO_PLANETE]] if visite.is_empty() else []
	if lune:
		astres.append([pos_lune, RAYON_LUNE, ALBEDO_PLANETE])
	for k in 2:   # les places suivantes : planètes d'une autre étoile (reperes.gd)
		var lg := -40.0
		var dir := Vector3.BACK
		lux_points[k] = 0.0
		if k < astres.size():
			var c: PackedFloat64Array = astres[k][0]
			var dv := Vector3(c[0] - oeil64[0], c[1] - oeil64[1], c[2] - oeil64[2])
			var d := dv.length()
			var taille := asin(minf(float(astres[k][1]) / maxf(d, 1.0), 1.0)) / pixel   # rayon du disque, en pixels
			var part := clampf((3.0 - taille) / 1.5, 0.0, 1.0)
			if part > 0.0 and points_lointains:
				var e := lux_astre(oeil64, c, astres[k][1], astres[k][2]) * part
				lux_points[k] = e
				if e > 0.0:
					lg = log(e) / log(10.0)
					dir = dv / d
		mm.set_instance_transform(i0 + k, Transform3D(Basis.IDENTITY, dir))
		mm.set_instance_custom_data(i0 + k, Color(lg, 0.5772, 0.0, 0.0))


func _regler_ombre_sol(oui: bool) -> void:
	if oui == _ombre_sol or not planete or not lumiere_soleil:
		return
	_ombre_sol = oui
	if oui:
		lumiere_soleil.light_cull_mask |= COUCHE_PLANETE
	else:
		lumiere_soleil.light_cull_mask &= ~COUCHE_PLANETE
	planete.materiau.set_shader_parameter("sans_lumiere_godot", not oui)


## Étape 6 : près du sol de la lune, elle reçoit l'ombre du vaisseau (la lumière de Godot la prend en
## compte, une passe de dessin de plus, seulement là). Plus haut, elle reste hors de cette lumière.
func _regler_ombre_lune(oui: bool) -> void:
	if oui == _ombre_lune or not lune or not lumiere_soleil:
		return
	_ombre_lune = oui
	if oui:
		lumiere_soleil.light_cull_mask |= COUCHE_LUNE
	else:
		lumiere_soleil.light_cull_mask &= ~COUCHE_LUNE
	lune.materiau.set_shader_parameter("sans_lumiere_godot", not oui)


## Loin du sol, l'ombre n'a plus qu'à couvrir le vaisseau : une seule zone (une carte d'ombre dessinée
## au lieu de deux, moitié moins de travail pour la carte graphique), et plus fine. Cockpit : 12 m autour
## de l'œil (le pilote, l'habitacle, le nez, les ailes proches) ; vue extérieure : 40 m (caméra à 24 m
## du centre + longueur du vaisseau).
## Près du sol (fil « 20 i/s », idée 3 acceptée par Gwenaël le 05/12 « teste, on verra ») : une seule zone
## aussi, plus grande (50 m en cockpit, 80 m dehors), pour l'ombre du vaisseau sur le sol. Avant : deux zones
## (0-20 m, 20-200 m), donc le vaisseau dessiné deux fois de plus à chaque image. Ce qui change : au-delà
## de 50 / 80 m (bout des longues ombres du soir), l'ombre s'efface doucement. `--ombre-2-zones` : l'ancien réglage.
const CARTE_OMBRE := 2048
const OMBRE_PROCHE_COCKPIT := 12.0
const OMBRE_PROCHE_EXTERIEUR := 40.0
const OMBRE_SOL_COCKPIT := 50.0
const OMBRE_SOL_EXTERIEUR := 80.0
var ombre_2_zones := "--ombre-2-zones" in OS.get_cmdline_user_args()
var _zones_ombre := -1.0


func _regler_zones_ombre() -> void:
	if not lumiere_soleil:
		return
	var d := OMBRE_PROCHE_COCKPIT if vue_interieure else OMBRE_PROCHE_EXTERIEUR
	if _ombre_sol or _ombre_lune:
		d = 0.0 if ombre_2_zones else (OMBRE_SOL_COCKPIT if vue_interieure else OMBRE_SOL_EXTERIEUR)
	if d == _zones_ombre:
		return
	_zones_ombre = d
	if d == 0.0:
		lumiere_soleil.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		lumiere_soleil.directional_shadow_max_distance = 200.0
	else:
		lumiere_soleil.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		lumiere_soleil.directional_shadow_max_distance = d


## Paramètre global des shaders, envoyé seulement s'il a changé (une quarantaine par image sinon).
var _globaux := {}


func _g(nom: StringName, valeur: Variant) -> void:
	if _globaux.has(nom) and typeof(_globaux[nom]) == typeof(valeur) and _globaux[nom] == valeur:
		return
	_globaux[nom] = valeur
	RenderingServer.global_shader_parameter_set(nom, valeur)


func _partie(nom: String) -> void:
	var t := Time.get_ticks_usec()
	ms_parties[nom] = (t - _t_us) / 1000.0
	_t_us = t


## Part visible d'une étoile (direction s, rayon apparent a) derrière la planète, vue de p.
func _part_sphere(p: PackedFloat64Array, s: Vector3, a: float) -> float:
	var d := sqrt(p[0] * p[0] + p[1] * p[1] + p[2] * p[2])
	var vers_centre := Vector3(-p[0] / d, -p[1] / d, -p[2] / d)
	var b := asin(minf(_rayon_cache / d, 1.0))
	var ecart := atan2(vers_centre.cross(s).length(), vers_centre.dot(s))
	if ecart >= a + b:
		return 1.0
	return 1.0 - Soleil.recouvrement(a, b, ecart)


## Les montagnes et les cailloux entre le vaisseau et le Soleil : on avance vers le Soleil par pas de
## plus en plus grands (2 m à 120 km) et on regarde de combien le sol passe au-dessus de la ligne de
## visée (en angle). Même bord adouci que l'horizon des coins dans planete.gdshader.
func _ombre_relief(p: PackedFloat64Array, s: Vector3, alpha: float) -> float:
	var marge := PI
	var t := 2.0
	while t < 120000.0:
		var qx := p[0] + float(s.x) * t
		var qy := p[1] + float(s.y) * t
		var qz := p[2] + float(s.z) * t
		var dq := sqrt(qx * qx + qy * qy + qz * qz)
		var dessus := dq - rayon - hauteur_sol(qx, qy, qz)
		marge = minf(marge, atan2(dessus, t))
		if marge < -0.1:
			return 0.0
		t *= 1.6
	return clampf(marge / (2.0 * (alpha + 0.005)) + 0.5, 0.0, 1.0)


## Même chose pour les montagnes de la lune (repère de la lune : elle tourne sur elle-même).
func _ombre_relief_lune(p: PackedFloat64Array, s: Vector3, alpha: float) -> float:
	var marge := PI
	var t := 2.0
	var ox := p[0] - pos_lune[0]
	var oy := p[1] - pos_lune[1]
	var oz := p[2] - pos_lune[2]
	while t < 60000.0:
		var qx := ox + float(s.x) * t
		var qy := oy + float(s.y) * t
		var qz := oz + float(s.z) * t
		var dq := sqrt(qx * qx + qy * qy + qz * qz)
		var dessus: float = dq - RAYON_LUNE - lune.hauteur_sol(_dans_repere(rot_lune, qx, qy, qz))
		marge = minf(marge, atan2(dessus, t))
		if marge < -0.1:
			return 0.0
		t *= 1.6
	return clampf(marge / (2.0 * (alpha + 0.005)) + 0.5, 0.0, 1.0)


## Lampes du vaisseau : le projecteur (touche J), la lampe du cockpit (seule, quand il fait sombre),
## et la lueur des tuyères (selon la poussée).
func _regler_lampes(base: Basis, oeil_local: Vector3, gaz: float) -> void:
	var rs := RenderingServer
	# Le vaisseau est dessiné autour de l'œil : son centre est à -base × oeil_local.
	var centre := -(base * oeil_local)
	_g("lampe_a_position", centre + base * PROJECTEUR_POSITION)
	_g("lampe_a_direction", (base * PROJECTEUR_AXE).normalized())
	_g("lampe_a_intensite", PROJECTEUR_INTENSITE if projecteur else 0.0)
	_g("lampe_a_cos_bord", PROJECTEUR_COS)
	_g("lampe_a_couleur", Vector3(1.0, 0.97, 0.92))
	lampe_cockpit = eclairement_vaisseau < LAMPE_COCKPIT_SEUIL
	var pos_lampe := oeil_local + Vector3(0.0, 0.3, -0.6)
	_g("lampe_b_position", centre + base * pos_lampe)
	_g("lampe_b_direction", base * Vector3.DOWN)
	_g("lampe_b_intensite", LAMPE_COCKPIT_INTENSITE if lampe_cockpit else 0.0)
	_g("lampe_b_cos_bord", Vector2(-0.2, -0.6))
	_g("lampe_b_couleur", Vector3(1.0, 0.8, 0.55))
	objets.regler_emission("Lampe", LAMPE_LUMINANCE if lampe_cockpit else 0.0)
	objets.regler_emission("Tuyere", TUYERE_LUMINANCE * clampf(gaz, 0.0, 1.0))


## Le posemètre : 16 × 9 directions dans le champ de vision. Chaque case prend la lumière du cockpit
## si son rayon le touche, sinon celle de la planète et du ciel (rayons de la partie C++).
func _poser(rel: Vector3, s: Vector3, e: float, alpha: float, vis: float, ec_vis: float, sc: Vector3,
		base: Basis, oeil_local: Vector3) -> float:
	var taille := get_viewport().get_visible_rect().size
	var inv := base.inverse()
	var s_local := inv * s
	# Lumière moyenne venue d'ailleurs que du Soleil sur une surface du cockpit (lux).
	var dp := rel.length()
	var sb := minf(rayon / dp, 1.0)
	var cos_phase := clampf(-rel.normalized().dot(s), -1.0, 1.0)
	var a := acos(cos_phase)
	var e_planete := ALBEDO_PLANETE * e * vis * (2.0 / 3.0) * (sin(a) + (PI - a) * cos_phase) / PI * sb * sb
	var e_autre := 0.5 * (e_planete + ec_vis) + (0.5 * LAMPE_COCKPIT_INTENSITE / 0.36 if lampe_cockpit else 0.0) \
		+ 0.5 * AtmoLumiere.lum(lux_ciel)
	_e_autre = e_autre
	# Le Soleil est-il caché par la coque (vu de l'œil) ? Alors pas de halo ni de disque dans l'œil.
	var soleil_cache: bool = objets.nb_faces > 0 and not objets.toucher(oeil_local, s_local).is_empty()
	_soleil_cache = soleil_cache
	var e_oeil := 0.0
	if oeil.halo and not soleil_cache and effets_oeil():
		var devant := -camera.global_transform.basis.z
		e_oeil = e * AtmoLumiere.lum(soleil_filtre) * vis * Oeil.part_dans_le_champ(devant.dot(s))
	_g("soleil_eclairement_oeil", e_oeil)
	# Les 16 × 9 cases du posemètre coûtent cher (rayons sur la planète, la lune et le cockpit) : l'œil
	# s'adapte en plusieurs dixièmes de seconde, on les refait donc seulement une image sur POSE_CHAQUE.
	# Le travail est réparti : planète et lune à la 1re image, puis 1/8 des rangées du cockpit par image.
	var premiere := _pose_echantillons.is_empty()
	if premiere or _pose_compte == 0:
		_pose_cases = _cases_astres(rel, s, e, alpha, ec_vis, sc)
	if premiere:
		_pose_echantillons.resize(144)
		_pose_directions.resize(144)
		_pose_poids.resize(144)
	for j in 9:
		if premiere or j % POSE_CHAQUE == _pose_compte:
			_rangee_posemetre(j, vis, e * AtmoLumiere.lum(soleil_filtre), inv, oeil_local, s_local, e_autre, taille)
	_pose_compte = (_pose_compte + 1) % POSE_CHAQUE
	# Le halo de l'œil (voile), lui, suit le regard à chaque image.
	var echantillons := _pose_echantillons.duplicate()
	if e_oeil > 0.0:
		for k in echantillons.size():
			echantillons[k] += Oeil.voile(e_oeil, rad_to_deg(_pose_directions[k].angle_to(s)))
	var en_plus_disque := 0.0
	var devant := -camera.global_transform.basis.z
	if devant.dot(s) > 0.0 and not soleil_cache:
		var ecran := camera.unproject_position(s * 1000.0)
		if Rect2(Vector2.ZERO, taille).has_point(ecran):
			var demi_v := deg_to_rad(camera.fov) * 0.5
			var demi_h := atan(tan(demi_v) * taille.x / taille.y)
			var champ := 4.0 * asin(sin(demi_h) * sin(demi_v))
			en_plus_disque = Soleil.luminance_moyenne() * soleil.facteur_eclat * PI * alpha * alpha / champ * vis * PART_DISQUE_ADAPTATION \
				* AtmoLumiere.lum(soleil_filtre)
	# La visière filtre toute la lumière qui arrive à l'œil : il s'y habitue.
	var f: Vector3 = VISIERES[visiere_portee()]
	var t := 0.2126 * f.x + 0.7152 * f.y + 0.0722 * f.z
	return Oeil.luminance_scene(echantillons, _pose_poids, en_plus_disque) * t


## Les 16 × 9 cases du posemètre tirées de la planète et de la lune (sans le cockpit ni le halo).
func _cases_astres(rel: Vector3, s: Vector3, e: float, alpha: float, ec_vis: float, sc: Vector3) -> PackedFloat32Array:
	var cases := _posemetre_astre(planete, oeil_planete, s, e, alpha, ec_vis, sc)
	_pose_couv = planete.couverture()
	if lune:
		# Deux astres : celui de devant cache celui de derrière, case par case (comme le labo).
		var cov_p: PackedFloat32Array = planete.couverture()
		var cases_l := _posemetre_astre(lune, oeil_lune, s, e, alpha, ec_vis, sc)
		var cov_l: PackedFloat32Array = lune.couverture()
		var d_lune := Vector3(pos_lune[0] - pos_oeil[0], pos_lune[1] - pos_oeil[1], pos_lune[2] - pos_oeil[2]).length()
		var lune_devant := d_lune < rel.length()
		for k in cases.size():
			if lune_devant:
				cases[k] = cases_l[k] - FOND_CIEL * (1.0 - cov_l[k]) + (1.0 - cov_l[k]) * cases[k]
			else:
				cases[k] = cases[k] - FOND_CIEL * (1.0 - cov_p[k]) + (1.0 - cov_p[k]) * cases_l[k]
	return cases


## Atmosphère : Soleil filtré et lumière du ciel au vaisseau (une fois par image : le vaisseau est petit),
## et réglages globaux des programmes de dessin. rel = centre de la planète vu de l'œil.
var _pose_couv := PackedFloat32Array()
var _atmo_q := Vector3.ZERO
var _atmo_s := Vector3.UP
var _atmo_e := 0.0


func _regler_atmosphere(rel: Vector3, s: Vector3, e: float) -> void:
	atmo.rayon = rayon if atmosphere and air_monde else 0.0
	_g("atmo_rayleigh", atmo.rayleigh)
	_g("atmo_h_rayleigh", atmo.h_rayleigh)
	_g("atmo_mie", atmo.mie)
	_g("atmo_mie_ext", atmo.mie_ext)
	_g("atmo_h_mie", atmo.h_mie)
	_g("atmo_g_mie", atmo.g_mie)
	_g("atmo_ozone", atmo.ozone)
	_g("atmo_haut", atmo.haut)
	var q := -rel
	_atmo_q = q
	_atmo_s = s
	_atmo_e = e * _part_eclipse
	soleil_filtre = atmo.transmission_soleil(q, s)
	var c: Color = soleil.couleur_vue
	lux_ciel = atmo.eclairement_ciel(q, s) * Vector3(c.r, c.g, c.b) * _atmo_e
	_g("atmo_rayon", atmo.rayon)
	_g("atmo_centre", rel)
	_g("atmo_soleil_part", _part_eclipse)
	_g("objets_soleil_filtre", soleil_filtre)
	_g("objets_ciel", lux_ciel)


## Une case du posemètre vue à travers l'air : le sol (ou la lune) est atténué et voilé, et le ciel
## remplace le noir là où rien ne cache l'espace. Luminance (cd/m²).
func _case_atmosphere(l: float, k: int, dir: Vector3) -> float:
	var res: Array = atmo.chemin(_atmo_q, dir, 1.0e12, _atmo_s, ATMO_POINTS_POSE)
	var ajout := AtmoLumiere.lum(res[0]) * _atmo_e
	var tr := AtmoLumiere.lum(res[1])
	var couvre := float(_pose_couv[k]) if k < _pose_couv.size() else 0.0
	if couvre > 0.0:
		# le sol au bout du regard reçoit un Soleil filtré par l'air (rouge et faible au couchant)
		var b := _atmo_q.dot(dir)
		var dc := b * b - (_atmo_q.length_squared() - rayon * rayon)
		if dc > 0.0:
			var t := -b - sqrt(dc)
			if t > 0.0:
				var sol := l - FOND_CIEL * (1.0 - couvre)
				l = sol * AtmoLumiere.lum(atmo.transmission_soleil(_atmo_q + dir * t, _atmo_s)) + FOND_CIEL * (1.0 - couvre)
	return l * tr + ajout


## Une rangée (16 cases) du posemètre : l'astre, ou le cockpit s'il est devant.
func _rangee_posemetre(j: int, vis: float, e: float, inv: Basis, oeil_local: Vector3, s_local: Vector3,
		e_autre: float, taille: Vector2) -> void:
	for i in 16:
		var u := (i + 0.5) / 16.0 * 2.0 - 1.0
		var v := (j + 0.5) / 9.0 * 2.0 - 1.0
		var dir := camera.project_ray_normal(Vector2((u + 1.0) * 0.5 * taille.x, (v + 1.0) * 0.5 * taille.y))
		var l: float = _pose_cases[j * 16 + i]
		if atmosphere and atmo.rayon > 0.0:
			l = _case_atmosphere(l, j * 16 + i, dir)
		if anneaux:
			# les anneaux : devant le fond, et devant la planète s'ils sont plus près que son centre
			var vr: Array = Anneaux.vu(anneaux.an, _an_q0, dir, _an_n, _an_s, _an_e)
			var couvre := float(_pose_couv[j * 16 + i]) if j * 16 + i < _pose_couv.size() else 0.0
			if float(vr[1]) > 0.0 and (float(vr[2]) < _an_q0.length() or couvre < 0.5):
				l = float(vr[0]) + (1.0 - float(vr[1])) * l
		if objets.nb_faces > 0:
			var lv: float = objets.luminance_vue(oeil_local, inv * dir, s_local, e * vis, e_autre)
			if lv >= 0.0:
				l = lv
		_pose_echantillons[j * 16 + i] = l
		_pose_directions[j * 16 + i] = dir
		_pose_poids[j * 16 + i] = 0.05 + exp(-(u * u + v * v) / (2.0 * 0.2 * 0.2))   # le regard compte le plus


## Posemètre d'un astre éclairé par les deux étoiles (la partie C++ n'en connaît qu'une à la fois).
func _posemetre_astre(a: MultiMeshInstance3D, oeil_astre: PackedFloat64Array, s: Vector3, e: float, alpha: float,
		ec_vis: float, sc: Vector3) -> PackedFloat32Array:
	var cases: PackedFloat32Array = a.posemetre(camera, oeil_astre, s, e, FOND_CIEL, alpha)
	if ec_vis > 0.0:
		var en_plus: PackedFloat32Array = a.posemetre(camera, oeil_astre, sc, ec_vis, 0.0, compagne.rayon_angle(pos_oeil))
		for k in cases.size():
			cases[k] += en_plus[k]
	return cases


## Étape 9 : les reflets. Carte du ciel (la planète vue de l'œil, tirée des rayons), sonde du cockpit
## (rayons lancés sur les formes du vaisseau, quelques cases par image) et voile de la visière.
func _mettre_a_jour_reflets(s: Vector3, e: float, alpha: float, vis: float, base: Basis, oeil_local: Vector3,
		filtre: Vector3) -> void:
	var t0 := Time.get_ticks_usec()
	Reflets.regler_base(base)
	var astres := [{"planete": planete, "oeil": oeil_planete, "soleil": s, "eclairement": e, "angle": alpha}]
	if lune:
		var a_lune := {"planete": lune, "oeil": oeil_lune, "soleil": s, "eclairement": e, "angle": alpha}
		var d_lune := Vector3(pos_lune[0] - pos_oeil[0], pos_lune[1] - pos_oeil[1], pos_lune[2] - pos_oeil[2]).length()
		var d_planete := sqrt(pos_oeil[0] ** 2 + pos_oeil[1] ** 2 + pos_oeil[2] ** 2)
		if d_lune < d_planete:
			astres.push_front(a_lune)
		else:
			astres.append(a_lune)
	reflets.mettre_a_jour_ciel(astres)
	_g("reflets_mode", mode_reflets())
	if not effets_oeil():
		# Vue extérieure allégée : ni sonde du cockpit (il est caché), ni visage, ni visière.
		reflet_visiere = Vector3.ZERO
		_g("oeil_reflet_visiere", reflet_visiere)
		_g("oeil_fantome", Vector4.ZERO)
		ms_reflets = (Time.get_ticks_usec() - t0) / 1000.0
		return
	var s_local := base.inverse() * s
	reflets.mettre_a_jour_cockpit(objets, oeil_local, s_local, e * vis * AtmoLumiere.lum(soleil_filtre), _e_autre)
	# Le visage du pilote : Soleil (s'il n'est pas caché par la coque), lumière venue d'ailleurs et
	# lumière renvoyée par le cockpit, sur une demi-boule tournée vers l'avant.
	var devant := -camera.global_transform.basis.z
	var e_visage := 0.5 * _e_autre + 0.5 * PI * reflets.luminance_cockpit()
	if not _soleil_cache:
		e_visage += Reflets.eclairement_visage(devant, s, e * vis * AtmoLumiere.lum(soleil_filtre))
	reflet_visiere = Reflets.reflet_visiere(visiere_portee(), filtre, e_visage)
	_g("oeil_reflet_visiere", reflet_visiere)
	# Image fantôme du Soleil (deux réflexions dans la visière), floue selon la pupille.
	_g("oeil_fantome",
		Reflets.fantome_visiere(visiere_portee(), oeil.pupille_mm, alpha))
	# L'œil voit aussi ce voile : il s'y habitue.
	luminance_vue += 0.2126 * reflet_visiere.x + 0.7152 * reflet_visiere.y + 0.0722 * reflet_visiere.z
	ms_reflets = (Time.get_ticks_usec() - t0) / 1000.0


## Allègement : les effets de l'œil ne sont calculés que si la caméra est l'œil du pilote.
func effets_oeil() -> bool:
	return vue_interieure or not alleger


## Allègement : 0 = tous les reflets, 1 = vue pilote (pas de reflets d'entourage sur la coque),
## 2 = vue extérieure (pas de sonde du cockpit). Voir reflets_mode dans reflets.gdshaderinc.
func mode_reflets() -> int:
	if not alleger:
		return 0
	return 1 if vue_interieure else 2


## Visière suivante : claire → solaire → sans casque → claire.
## La visière devant l'œil : aucune en vue extérieure (la caméra n'est pas dans le casque).
func visiere_portee() -> int:
	return visiere if vue_interieure else 0


func changer_visiere() -> void:
	visiere = [1, 2, 0][visiere]


## Einstein B : trou noir dans la direction dir (repère du monde, longueur 1), d'horizon rs (m), vu
## depuis la distance r_o (rayon de Schwarzschild, m). rs = 0 : pas de trou noir, la lumière va droit.
func regler_lentille(dir: Vector3, rs: float, r_o: float) -> void:
	lentille_active = lentille_autorisee and rs > 0.0 and r_o > rs
	var mats := [mat_ciel]
	if noeud_etoiles:
		mats.append(noeud_etoiles.material_override)
		mats.append(noeud_etoiles_2.material_override)
		noeud_etoiles_2.visible = lentille_active
	if not lentille_active:
		for m in mats:
			(m as ShaderMaterial).set_shader_parameter("lentille", Vector4(0.0, 0.0, -1.0, 0.0))
		return
	var t0 := Time.get_ticks_usec()
	if lentille.calculer(r_o, rs):
		lentille_ms = (Time.get_ticks_usec() - t0) / 1000.0
	for m in mats:
		var sm := m as ShaderMaterial
		sm.set_shader_parameter("lentille", Vector4(dir.x, dir.y, dir.z, 1.0))
		sm.set_shader_parameter("lentille_ombre", lentille.ombre)
		sm.set_shader_parameter("lentille_table", lentille.table)


## Einstein C : trou de ver dans la direction dir (centre de la gorge), gorge vue sous l'angle tc,
## table de la partie C++ (TrouDeVer), axe des bouches, et l'étoile principale du ciel d'en face
## (direction vue de l'autre bouche, rayon apparent, couleur, luminance au centre, température).
## À appeler après regler_lentille (une seule lentille à la fois : le trou de ver prend la place).
func regler_trou_de_ver(dir: Vector3, tc: float, table: Texture2D, axe: Vector3, soleil_dir: Vector3,
		soleil_rayon: float, couleur: Vector3, luminance: float, temperature: float) -> void:
	if not lentille_autorisee or noeud_etoiles == null:
		return
	lentille_active = true
	noeud_etoiles_2.visible = true
	for m in [mat_ciel, noeud_etoiles.material_override, noeud_etoiles_2.material_override]:
		var sm := m as ShaderMaterial
		sm.set_shader_parameter("lentille", Vector4(dir.x, dir.y, dir.z, 2.0))
		sm.set_shader_parameter("lentille_ombre", tc)
		sm.set_shader_parameter("lentille_table", table)
		sm.set_shader_parameter("trou_axe", axe)
		sm.set_shader_parameter("trou_soleil", Vector4(soleil_dir.x, soleil_dir.y, soleil_dir.z, soleil_rayon))
		sm.set_shader_parameter("trou_soleil_lum", Vector4(couleur.x, couleur.y, couleur.z, luminance))
		sm.set_shader_parameter("trou_soleil_t", temperature)


func infos() -> String:
	var lune_txt := ""
	if lune:
		var d_lune := Vector3(pos_lune[0] - pos_oeil[0], pos_lune[1] - pos_oeil[1], pos_lune[2] - pos_oeil[2]).length()
		lune_txt = "\n              jour %d %% (23 h 56)   lune à %d km (sa lumière met %.0f ms)" % [
			roundi(angle_planete / TAU * 100.0), roundi(d_lune / 1000.0), retard_lune * 1000.0]
	var air_txt := ""
	if atmosphere and atmo.rayon > 0.0 and lux_ciel != Vector3.ZERO:
		air_txt = "\n              ciel %s lux   Soleil filtré par l'air : %d %%" % [_nombre(AtmoLumiere.lum(lux_ciel)), roundi(AtmoLumiere.lum(soleil_filtre) * 100.0)]
	return _infos_base() + lune_txt + air_txt


func _infos_base() -> String:
	return "LUMIÈRE       Soleil %s lux sur le vaisseau (%d %% visible)   œil : pupille %.1f mm, nuit %d %%\n              %s (reflet %s cd/m²)   projecteur %s   lampe cockpit %s   reflets %.1f ms" % [
		_nombre(eclairement_vaisseau), roundi(part_visible * ombre_relief * 100.0), oeil.pupille_mm,
		roundi(oeil.nuit() * 100.0), NOMS_VISIERES[visiere], _nombre(reflet_visiere.y),
		"allumé" if projecteur else "éteint", "allumée" if lampe_cockpit else "éteinte", ms_reflets]


static func _nombre(x: float) -> String:
	if x >= 1000.0:
		return "%d %03d" % [floori(x / 1000.0), roundi(fmod(x, 1000.0)) % 1000]
	if x >= 1.0:
		return "%d" % roundi(x)
	return "moins de 1" if x > 0.0 else "0"


func _exit_tree() -> void:
	objets.liberer()
